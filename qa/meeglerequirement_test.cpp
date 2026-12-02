#include "meeglerequirementservice.h"

#include <QCoreApplication>
#include <QEventLoop>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QStandardPaths>
#include <QTimer>
#include <QVariantMap>
#include <cstdio>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir dir;
    if (!dir.isValid()) return 1;
    QFile script(dir.filePath(QStringLiteral("fake_meegle.py")));
    if (!script.open(QIODevice::WriteOnly)) return 2;
    script.write("import json,sys,subprocess\n"
                 "assert json.loads(subprocess.check_output(['meegle','auth','status']))['authenticated']\n"
                 "args=sys.argv[1:]\n"
                 "assert args[0]=='create-requirement'\n"
                 "assert '--priority' not in args and '--user-story' not in args\n"
                 "assert args[args.index('--mw-priority')+1]=='P1'\n"
                 "assert args[args.index('--proposer')+1]=='current_login_user()'\n"
                 "assert args[args.index('--assignee')+1]=='explicit-user'\n"
                 "assert args[args.index('--related-issues')+1]=='1234567890'\n"
                 "assert args[args.index('--name')+1]=='test;not a shell command'\n"
                 "print(json.dumps({'requirement_id':'r-1234567891','url':'https://example.invalid/1'}))\n");
    script.close();
    qputenv("GERRITPILOT_MEEGLE_SCRIPT", script.fileName().toUtf8());

    QFile cli(dir.filePath(QStringLiteral("cli.py")));
    if (!cli.open(QIODevice::WriteOnly)) return 5;
    cli.write("#!/usr/bin/env python3\n"
              "import json,os,sys\n"
              "args=sys.argv[2:]\n"
              "if args[:2] == ['auth','login']:\n"
              " assert '--device-code' in args\n"
              " if args[args.index('--phase')+1] == 'init':\n"
              "  print(json.dumps({'device_code':'private-test-code','client_id':'test-client','expires_in':30,'interval':1,'user_code':'TEST','verification_uri_complete':'https://example.invalid/authorize'}))\n"
              " else:\n"
              "  assert args[args.index('--device-code-value')+1]=='private-test-code'\n"
              "  print('{}')\n"
              " sys.exit(0)\n"
              "assert args[:2] == ['auth','status']\n"
              "print(json.dumps({'authenticated':os.getenv('TEST_AUTH') != 'expired',"
              "'expires_in_minutes':120,'host':os.getenv('TEST_HOST','project.feishu.cn')}))\n");
    cli.close();
    cli.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    const QString python = QStandardPaths::findExecutable(QStringLiteral("python3"));
    if (python.isEmpty() || !QFile::link(python, dir.filePath(QStringLiteral("python3")))) return 12;
    qunsetenv("TEST_AUTH");
    qunsetenv("TEST_HOST");
    // Model an npm launcher in a GUI environment without Node on PATH.
    QFile launcher(dir.filePath(QStringLiteral("meegle")));
    if (!launcher.open(QIODevice::WriteOnly)) return 10;
    launcher.write("#!/usr/bin/env node\n");
    launcher.close();
    launcher.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    QDir().mkpath(dir.filePath(QStringLiteral("node-runtime")));
    QFile node(dir.filePath(QStringLiteral("node-runtime/node")));
    if (!node.open(QIODevice::WriteOnly)) return 11;
    node.write((QStringLiteral("#!/bin/sh\nexec python3 '") + cli.fileName()
                + QStringLiteral("' \"$@\"\n")).toUtf8());
    node.close();
    node.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    qputenv("GERRITPILOT_NODE_PATH", node.fileName().toUtf8());
    qputenv("PATH", dir.path().toUtf8());

    QFile config(dir.filePath(QStringLiteral("meegle_config.py")));
    if (!config.open(QIODevice::WriteOnly)) return 8;
    config.close();
    MeegleRequirementService service;
    QString created;
    QString error;
    QEventLoop loop;
    QObject::connect(&service, &MeegleRequirementService::created, &loop,
                     [&](const QString &id, const QString &) { created = id; loop.quit(); });
    QObject::connect(&service, &MeegleRequirementService::failed, &loop,
                     [&](const QString &message) { error = message; loop.quit(); });
    QVariantMap fields{{"space", "研发中心"}, {"project", "test"}, {"name", "test;not a shell command"},
                       {"description", "description"}, {"proposer", "   "},
                       {"assignee", "explicit-user"}, {"issues", "m-1234567890"}, {"template", "停车"},
                       {"kind", "泊车3.0"}, {"priority", "P1"}, {"abcPriority", "B"},
                       {"problemType", "Functional"}, {"source", "内部优化"}, {"category", "技术"}};
    service.create(fields);
    QTimer::singleShot(5000, &loop, &QEventLoop::quit);
    loop.exec();
    if (created != QStringLiteral("r-1234567891") || !error.isEmpty()) {
        std::fprintf(stderr, "creation failed: %s\n", qPrintable(error));
        return 3;
    }
    created.clear();
    fields["issues"] = "m-0000000000";
    service.create(fields);
    QTimer::singleShot(5000, &loop, &QEventLoop::quit);
    loop.exec();
    if (error.isEmpty() || !created.isEmpty() || service.busy()) return 4;

    fields["issues"] = "m-1234567890";
    qputenv("TEST_AUTH", "expired");
    service.create(fields);
    QTimer::singleShot(5000, &loop, &QEventLoop::quit);
    loop.exec();
    if (service.authenticated() || !created.isEmpty()) return 6;
    qunsetenv("TEST_AUTH");
    qputenv("TEST_HOST", "meegle.com");
    service.create(fields);
    QTimer::singleShot(5000, &loop, &QEventLoop::quit);
    loop.exec();
    if (service.authenticated() || !created.isEmpty()) return 7;
    qunsetenv("TEST_HOST");
    bool challengeSeen = false;
    QObject::connect(&service, &MeegleRequirementService::authorizationRequired, &loop, [&] {
        challengeSeen = service.authorizationUrl() == QStringLiteral("https://example.invalid/authorize")
            && service.authorizationCode() == QStringLiteral("TEST");
    });
    // The poll callback starts a fresh status subprocess. A connection change
    // during that transition is not the final authenticated result.
    QEventLoop loginLoop;
    QObject::connect(&service, &MeegleRequirementService::connectionChanged, &loginLoop, [&] {
        if (!service.busy()) loginLoop.quit();
    }, Qt::QueuedConnection);
    service.login();
    QTimer::singleShot(5000, &loginLoop, &QEventLoop::quit);
    loginLoop.exec();
    if (!challengeSeen || !service.authenticated() || !service.authorizationUrl().isEmpty()) return 9;
    return 0;
}
