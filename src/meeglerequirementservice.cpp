#include "meeglerequirementservice.h"

#include <QDir>
#include <QFileInfo>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

namespace {
// Desktop launchers do not inherit shell initialization (including Node PATH).
// Use the same environment for auth and the Python script's nested CLI calls.
QProcessEnvironment toolEnvironment()
{
    auto env = QProcessEnvironment::systemEnvironment();
    QString path = env.value(QStringLiteral("PATH"));
    const QString localBin = QDir::home().filePath(QStringLiteral(".local/bin"));
    if (!path.split(QDir::listSeparator()).contains(localBin))
        path += QDir::listSeparator() + localBin;
    const QString configured = qEnvironmentVariable("GERRITPILOT_NODE_PATH");
    if (!configured.isEmpty() || QStandardPaths::findExecutable(QStringLiteral("node"), path.split(QDir::listSeparator())).isEmpty()) {
        const QString node = configured.isEmpty()
            ? QDir::home().filePath(QStringLiteral(".side/sysroot/bin/node")) : configured;
        const QFileInfo info(node);
        if (info.isFile() && info.isExecutable())
            path.prepend(info.absolutePath() + QDir::listSeparator());
    }
    env.insert(QStringLiteral("PATH"), path);
    env.insert(QStringLiteral("MEEGLE_NO_UPDATE_CHECK"), QStringLiteral("1"));
    return env;
}

QString cliExecutable(const QProcessEnvironment &env)
{
    return QStandardPaths::findExecutable(QStringLiteral("meegle"),
                                          env.value(QStringLiteral("PATH")).split(QDir::listSeparator()));
}

bool missingNode(const QString &cli, const QProcessEnvironment &env)
{
    QFile file(cli);
    if (!file.open(QIODevice::ReadOnly)) return false;
    const QByteArray header = file.readLine(256).trimmed();
    return header.startsWith("#!") && header.contains("/env node")
        && QStandardPaths::findExecutable(QStringLiteral("node"),
            env.value(QStringLiteral("PATH")).split(QDir::listSeparator())).isEmpty();
}

QString requirementScript()
{
    const QString configured = qEnvironmentVariable("GERRITPILOT_MEEGLE_SCRIPT");
    if (!configured.isEmpty()) return configured;
    for (const QString &directory : {QStringLiteral(".codex/skills"), QStringLiteral(".agents/skills")}) {
        const QString path = QDir::home().filePath(directory + QStringLiteral("/creating-meegle-workitem/scripts/meegle_workitem.py"));
        if (QFileInfo(path).isFile()) return path;
    }
    return {};
}
}

bool MeegleRequirementService::dependenciesReady() const
{
    return !QStandardPaths::findExecutable(QStringLiteral("python3")).isEmpty()
        && QFileInfo(requirementScript()).isFile()
        && QFileInfo(QFileInfo(requirementScript()).dir().filePath(QStringLiteral("meegle_config.py"))).isFile();
}

MeegleRequirementService::MeegleRequirementService(QObject *parent) : QObject(parent)
{
    m_authTimer.setSingleShot(true);
    connect(&m_authTimer, &QTimer::timeout, this, &MeegleRequirementService::cancelLogin);
    connect(&m_auth, &QProcess::stateChanged, this, [this] { emit busyChanged(); });
    connect(&m_auth, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart) return;
        m_authTimer.stop();
        m_pendingFields.clear();
        m_authenticated = false;
        m_connectionMessage = QStringLiteral("无法启动 meegle，请检查 CLI 安装后重新检查连接。");
        emit connectionChanged();
    });
    connect(&m_auth, qOverload<int, QProcess::ExitStatus>(&QProcess::finished), this,
            [this](int code, QProcess::ExitStatus status) {
        m_authTimer.stop();
        const QByteArray output = m_auth.readAllStandardOutput();
        m_auth.readAllStandardError(); // Authorization output must never enter model prompts or logs.
        if (code != 0 || status != QProcess::NormalExit || m_cancelled) {
            m_authorizationUrl.clear();
            m_authorizationCode.clear();
            m_authenticated = false;
            const bool creating = !m_pendingFields.isEmpty();
            m_pendingFields.clear();
            m_connectionMessage = m_cancelled
                ? QStringLiteral("连接已取消或超时；已有草稿会保留。")
                : QStringLiteral("飞书 CLI %1失败（退出码 %2）。请检查 CLI 及 Node.js 是否可用，再重新连接；已有草稿会保留。")
                    .arg(m_login ? (m_polling ? QStringLiteral("授权确认") : QStringLiteral("获取授权链接"))
                                 : QStringLiteral("检查授权")).arg(code);
            emit connectionChanged();
            if (creating) emit failed(m_connectionMessage);
            return;
        }
        if (m_login && !m_polling) {
            const QJsonObject challenge = QJsonDocument::fromJson(output).object();
            const QString deviceCode = challenge.value(QStringLiteral("device_code")).toString();
            const QString clientId = challenge.value(QStringLiteral("client_id")).toString();
            m_authorizationUrl = challenge.value(QStringLiteral("verification_uri_complete")).toString();
            if (m_authorizationUrl.isEmpty())
                m_authorizationUrl = challenge.value(QStringLiteral("verification_uri")).toString();
            const QUrl url(m_authorizationUrl);
            if (deviceCode.isEmpty() || clientId.isEmpty() || url.scheme() != QStringLiteral("https")
                || url.host().isEmpty()) {
                m_authorizationUrl.clear();
                m_connectionMessage = QStringLiteral("无法取得飞书授权链接，请检查 CLI 版本并重新连接。");
                emit connectionChanged();
                return;
            }
            m_authorizationCode = challenge.value(QStringLiteral("user_code")).toString();
            const int expires = qBound(1, challenge.value(QStringLiteral("expires_in")).toInt(180), 600);
            const int interval = qBound(1, challenge.value(QStringLiteral("interval")).toInt(5), 30);
            m_polling = true;
            m_connectionMessage = QStringLiteral("正在等待飞书授权。若浏览器未打开，请使用下方授权链接；完成后会自动更新连接状态。");
            m_auth.start(m_auth.program(), {QStringLiteral("auth"), QStringLiteral("login"),
                QStringLiteral("--device-code"), QStringLiteral("--phase"), QStringLiteral("poll"),
                QStringLiteral("--host"), QStringLiteral("project.feishu.cn"),
                QStringLiteral("--device-code-value"), deviceCode,
                QStringLiteral("--client-id"), clientId,
                QStringLiteral("--expires-in"), QString::number(expires),
                QStringLiteral("--interval"), QString::number(interval)});
            m_authTimer.start((expires + 5) * 1000);
            emit connectionChanged();
            emit authorizationRequired();
            return;
        }
        if (m_login) { startAuth(false); return; }
        const QJsonObject result = QJsonDocument::fromJson(output).object();
        QString host = result.value(QStringLiteral("host")).toString().toLower();
        while (host.endsWith(QLatin1Char('.'))) host.chop(1);
        m_authenticated = result.value(QStringLiteral("authenticated")).toBool()
            && host == QStringLiteral("project.feishu.cn")
            && result.value(QStringLiteral("expires_in_minutes")).toDouble() >= 5;
        m_connectionMessage = m_authenticated
            ? QStringLiteral("飞书项目已连接。创建时仍需检查目标项目、人员和模板权限。")
            : (!host.isEmpty() && host != QStringLiteral("project.feishu.cn")
                ? QStringLiteral("当前 CLI 登录的是其他站点，请连接飞书项目后重试。")
                : QStringLiteral("尚未连接或授权已过期，请连接飞书项目。"));
        if (!dependenciesReady())
            m_connectionMessage += QStringLiteral("\n建单组件未就绪：需安装 Python 3 和完整 creating-meegle-workitem skill（含 meegle_config.py）。支持 ~/.codex/skills、~/.agents/skills 或 GERRITPILOT_MEEGLE_SCRIPT 指定脚本路径。");
        emit connectionChanged();
        const QVariantMap fields = m_pendingFields;
        m_pendingFields.clear();
        if (!fields.isEmpty()) {
            if (m_authenticated) startCreate(fields);
            else emit failed(m_connectionMessage);
        }
    });
    connect(&m_process, &QProcess::stateChanged, this, [this] { emit busyChanged(); });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            emit failed(QStringLiteral("无法启动创建脚本：%1").arg(m_process.errorString()));
    });
    connect(&m_process, qOverload<int, QProcess::ExitStatus>(&QProcess::finished), this,
            [this](int code, QProcess::ExitStatus status) {
        const QByteArray output = m_process.readAllStandardOutput();
        const QString errors = QString::fromUtf8(m_process.readAllStandardError()).trimmed();
        if (status != QProcess::NormalExit || code != 0) {
            emit failed(QStringLiteral("创建未确认成功，请先到飞书检查是否已建单，再决定是否重试。\n%1")
                            .arg(errors.right(4000)));
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(output);
        const QJsonObject result = doc.object();
        const QString id = result.value(QStringLiteral("requirement_id")).toString();
        const QString url = result.value(QStringLiteral("url")).toString();
        static const QRegularExpression validId(QStringLiteral("^r-(?!0000000000)[0-9]{10}$"));
        if (!doc.isObject() || !validId.match(id).hasMatch()) {
            emit failed(QStringLiteral("创建结果无法识别，请先到飞书检查是否已建单，再决定是否重试。"));
            return;
        }
        emit created(id, url);
    });
}

void MeegleRequirementService::create(const QVariantMap &fields)
{
    if (busy()) return;
    m_pendingFields = fields;
    startAuth(false); // Recheck expiry/host immediately before every write.
}

void MeegleRequirementService::checkConnection()
{
    if (!busy()) startAuth(false);
}

void MeegleRequirementService::login()
{
    if (!busy()) startAuth(true);
}

void MeegleRequirementService::cancelLogin()
{
    m_pendingFields.clear();
    m_cancelled = true;
    if (m_auth.state() != QProcess::NotRunning) m_auth.kill();
}

void MeegleRequirementService::startAuth(bool login)
{
    m_authenticated = false;
    m_login = login;
    m_polling = false;
    m_cancelled = false;
    m_authorizationUrl.clear();
    m_authorizationCode.clear();
    const auto env = toolEnvironment();
    const QString cli = cliExecutable(env);
    if (cli.isEmpty()) {
        m_pendingFields.clear();
        m_connectionMessage = QStringLiteral("未安装飞书项目 CLI（meegle）。请联系工具维护者安装 CLI 和 creating-meegle-workitem skill，再重新检查连接。");
        emit connectionChanged();
        return;
    }
    if (missingNode(cli, env)) {
        m_pendingFields.clear();
        m_connectionMessage = QStringLiteral("meegle 启动失败：桌面程序找不到 Node.js。请安装 Node.js，或将 GERRITPILOT_NODE_PATH 设置为 node 可执行文件的完整路径后重启程序。");
        emit connectionChanged();
        return;
    }
    m_auth.setProcessEnvironment(env);
    m_connectionMessage = login ? QStringLiteral("正在获取飞书项目授权链接…")
                                : QStringLiteral("正在检查飞书项目授权…");
    emit connectionChanged();
    m_auth.start(cli, login
        ? QStringList{QStringLiteral("auth"), QStringLiteral("login"), QStringLiteral("--device-code"), QStringLiteral("--phase"), QStringLiteral("init"), QStringLiteral("--host"), QStringLiteral("project.feishu.cn")}
        : QStringList{QStringLiteral("auth"), QStringLiteral("status"), QStringLiteral("--format"), QStringLiteral("json")});
    m_authTimer.start(login ? 180000 : 15000);
}

void MeegleRequirementService::startCreate(const QVariantMap &fields)
{
    const QString python = QStandardPaths::findExecutable(QStringLiteral("python3"));
    const QString script = requirementScript();
    if (!dependenciesReady()) {
        emit failed(QStringLiteral("未找到 Python 3 或完整需求创建组件。请安装 creating-meegle-workitem skill（含 meegle_config.py）。"));
        return;
    }
    const QMap<QString, QString> labels{
        {QStringLiteral("space"), QStringLiteral("飞书空间")}, {QStringLiteral("project"), QStringLiteral("关联项目")},
        {QStringLiteral("name"), QStringLiteral("需求名称")}, {QStringLiteral("description"), QStringLiteral("需求描述")},
        {QStringLiteral("template"), QStringLiteral("需求模板")}, {QStringLiteral("kind"), QStringLiteral("项目类型")},
        {QStringLiteral("priority"), QStringLiteral("MagicWheel 优先级")}, {QStringLiteral("abcPriority"), QStringLiteral("ABC 优先级")},
        {QStringLiteral("problemType"), QStringLiteral("问题类型")}, {QStringLiteral("source"), QStringLiteral("需求来源")},
        {QStringLiteral("category"), QStringLiteral("需求分类")}};
    const QStringList required{QStringLiteral("space"), QStringLiteral("project"), QStringLiteral("name"),
                               QStringLiteral("description"), QStringLiteral("template"),
                               QStringLiteral("kind"), QStringLiteral("priority"), QStringLiteral("abcPriority"),
                               QStringLiteral("problemType"), QStringLiteral("source"), QStringLiteral("category")};
    for (const QString &key : required) {
        if (fields.value(key).toString().trimmed().isEmpty()) {
            emit failed(QStringLiteral("请填写或选择“%1”。").arg(labels.value(key, key)));
            return;
        }
    }
    const auto value = [&fields](const char *key) { return fields.value(QLatin1String(key)).toString().trimmed(); };
    // The skill resolves this CLI selector after authorization, so it always
    // refers to the account used for this request, even after a login change.
    const auto person = [&value](const char *key) {
        const QString selected = value(key);
        return selected.isEmpty() ? QStringLiteral("current_login_user()") : selected;
    };
    QStringList args{script, QStringLiteral("create-requirement"),
                     QStringLiteral("--space"), value("space"),
                     QStringLiteral("--related-project"), value("project"),
                     QStringLiteral("--name"), value("name"),
                     QStringLiteral("--description"), value("description"),
                     QStringLiteral("--proposer"), person("proposer"),
                     QStringLiteral("--assignee"), person("assignee"),
                     QStringLiteral("--template"), value("template"),
                     QStringLiteral("--project-kind"), value("kind"),
                     QStringLiteral("--mw-priority"), value("priority"),
                     QStringLiteral("--abc-priority"), value("abcPriority"),
                     QStringLiteral("--problem-type"), value("problemType"),
                     QStringLiteral("--source"), value("source"),
                     QStringLiteral("--category"), value("category")};
    if (!value("story").isEmpty()) args << QStringLiteral("--user-story") << value("story");
    const QString related = value("issues");
    if (!related.isEmpty()) {
        const QStringList ids = related.split(QRegularExpression(QStringLiteral("[,，;；\\s]+")), Qt::SkipEmptyParts);
        static const QRegularExpression validIssue(QStringLiteral("^(?:m-)?(?!0000000000)([0-9]{10})$"));
        args << QStringLiteral("--related-issues");
        for (const QString &id : ids) {
            const auto match = validIssue.match(id);
            if (!match.hasMatch()) {
                emit failed(QStringLiteral("关联问题单必须是有效的 10 位单号。"));
                return;
            }
            args << match.captured(1);
        }
    }
    m_process.setProcessEnvironment(toolEnvironment());
    m_process.start(python, args);
    m_process.closeWriteChannel();
}
