#pragma once

#include "repositoryworkflow.h"
#include <QMap>
#include <QVariantMap>

struct RepoSyncOptions {
    enum Mode {
        Normal = 0,
        Detach = 1,
        NetworkOnly = 2,
        LocalOnly = 3
    };

    bool skipSelfUpdate = true;
    bool noRepoVerify = true;
    bool noManifestUpdate = true;
    bool currentBranch = true;
    bool noTags = true;
    bool noCloneBundle = true;
    bool failFast = false;
    bool forceSync = false;
    int jobs = 1;
    Mode mode = Normal;

    static RepoSyncOptions fromVariantMap(const QVariantMap &map);
    QVariantMap toVariantMap(bool includeTransient = false) const;
};

// Daily pull follows the local branch's actual upstream. Repo synchronization
// and configuring that upstream are handled here, separately from review targets.
class SynchronizationWorkflow final : public RepositoryWorkflow {
    Q_OBJECT
public:
    using RepositoryWorkflow::RepositoryWorkflow;
    static QStringList repoSyncArguments(const RepoSyncOptions &options, const QStringList &paths = {});
    static QMap<QString, QString> repoSyncEnvironment(const RepoSyncOptions &options);
    static QString formatRepoSyncPreview(const RepoSyncOptions &options, int scope, const QStringList &paths);

    void syncSelection(const QStringList &paths, bool rebase, quint64 operationId);
    void syncRepoSelection(int scope, const QStringList &paths, quint64 operationId);
    void syncRepoSelection(int scope, const QStringList &paths, const RepoSyncOptions &options, quint64 operationId);
    void configurePullUpstream(const QString &remote, const QString &branch, quint64 operationId);
    bool handleResult(const GitCommandResult &result);
signals:
    void rescanRequested();
private:
    void enqueue(GitCommand command) { command.operationId = m_operation; emit commandRequested(command); }
    quint64 m_operation = 0;
};
