#include "core.h"
#include <QClipboard>
#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>
#include <memory>

Core::Core(QObject *parent) : QObject(parent) {
    const QString env = qEnvironmentVariable("OPENDOCK_CORE");
    const QString dir = QCoreApplication::applicationDirPath();
    const QStringList candidates = {env, dir + "/opendock", dir + "/../lib/opendock/opendock", dir + "/../../target/release/opendock",
                                    dir + "/../../target/debug/opendock"};
    for (const QString &c : candidates) {
        if (!c.isEmpty() && QFileInfo(c).isExecutable()) { m_core = QFileInfo(c).absoluteFilePath(); return; }
    }
    m_core = QStandardPaths::findExecutable("opendock");
    if (m_core.isEmpty()) m_core = "opendock";
}

QVariant Core::api(const QStringList &args, const QString &stdinText) {
    QProcess p;
    p.start(m_core, QStringList{"api"} + args);
    if (!p.waitForStarted(5000)) return QVariantMap{{"error", tr("OpenDock-Kern nicht gefunden: %1").arg(m_core)}};
    if (!stdinText.isEmpty()) p.write(stdinText.toUtf8());
    p.closeWriteChannel();
    p.waitForFinished(120000);
    if (p.exitCode() != 0) return QVariantMap{{"error", QString::fromUtf8(p.readAllStandardError()).trimmed()}};
    return QJsonDocument::fromJson(p.readAllStandardOutput()).toVariant();
}

void Core::job(const QString &title, const QStringList &args) {
    auto *p = new QProcess(this);
    auto buffer = std::make_shared<QByteArray>();
    auto finished = std::make_shared<bool>(false);
    emit jobStarted(title);
    connect(p, &QProcess::readyReadStandardOutput, this, [=]() {
        buffer->append(p->readAllStandardOutput());
        int nl;
        while ((nl = buffer->indexOf('\n')) >= 0) {
            const QByteArray line = buffer->left(nl);
            buffer->remove(0, nl + 1);
            const QJsonObject o = QJsonDocument::fromJson(line).object();
            if (o.value("type").toString() == "done") {
                *finished = true;
                emit jobDone(title, o.value("ok").toBool(), o.value("message").toString());
            } else {
                emit jobProgress(title, o.value("progress").isNull() ? -1.0 : o.value("progress").toDouble(), o.value("line").toString());
            }
        }
    });
    connect(p, &QProcess::finished, this, [=](int code) {
        if (!*finished) emit jobDone(title, code == 0, code == 0 ? tr("fertig") : QString::fromUtf8(p->readAllStandardError()));
        p->deleteLater();
    });
    p->start(m_core, QStringList{"job"} + args);
}

QString Core::chooseFolder(const QString &title) {
    return QFileDialog::getExistingDirectory(nullptr, title, QDir::homePath());
}

QString Core::chooseFile(const QString &title, const QString &filter) {
    return QFileDialog::getOpenFileName(nullptr, title, QDir::homePath(), filter);
}

void Core::openPath(const QString &path) { QDesktopServices::openUrl(QUrl::fromLocalFile(path)); }

void Core::copyText(const QString &text) { QGuiApplication::clipboard()->setText(text); }
