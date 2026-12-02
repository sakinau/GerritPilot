#pragma once

#include <QObject>
#include <QProcess>
#include <QVariantMap>
#include <QTimer>

// Calls the separately installed company tool; no credentials or company script are bundled.
class MeegleRequirementService final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool dependenciesReady READ dependenciesReady NOTIFY connectionChanged)
    Q_PROPERTY(bool authenticated READ authenticated NOTIFY connectionChanged)
    Q_PROPERTY(QString authorizationUrl READ authorizationUrl NOTIFY connectionChanged)
    Q_PROPERTY(QString authorizationCode READ authorizationCode NOTIFY connectionChanged)
    Q_PROPERTY(QString connectionMessage READ connectionMessage NOTIFY connectionChanged)
public:
    explicit MeegleRequirementService(QObject *parent = nullptr);
    bool busy() const { return m_process.state() != QProcess::NotRunning || m_auth.state() != QProcess::NotRunning; }
    bool dependenciesReady() const;
    bool authenticated() const { return m_authenticated; }
    QString authorizationUrl() const { return m_authorizationUrl; }
    QString authorizationCode() const { return m_authorizationCode; }
    QString connectionMessage() const { return m_connectionMessage; }
    Q_INVOKABLE void checkConnection();
    Q_INVOKABLE void login();
    Q_INVOKABLE void cancelLogin();
    Q_INVOKABLE void create(const QVariantMap &fields);

signals:
    void busyChanged();
    void connectionChanged();
    void authorizationRequired();
    void created(const QString &requirementId, const QString &url);
    void failed(const QString &message);

private:
    void startAuth(bool login);
    void startCreate(const QVariantMap &fields);
    QProcess m_process;
    QProcess m_auth;
    QTimer m_authTimer;
    bool m_login = false;
    bool m_polling = false;
    bool m_cancelled = false;
    QString m_authorizationUrl;
    QString m_authorizationCode;
    bool m_authenticated = false;
    QVariantMap m_pendingFields;
    QString m_connectionMessage = QStringLiteral("请检查飞书项目连接。");
};
