// Brücke zwischen QML und dem OpenDock-Kern (`opendock api …`, `opendock job …`).
#pragma once
#include <QObject>
#include <QVariant>
#include <QStringList>

class Core : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString corePath READ corePath CONSTANT)
public:
    explicit Core(QObject *parent = nullptr);
    QString corePath() const { return m_core; }

    /// Synchrone Abfrage, gibt das JSON als QML-Objekt zurück (oder {error: …}).
    Q_INVOKABLE QVariant api(const QStringList &args, const QString &stdinText = QString());
    /// Lange Aufgabe; meldet jobProgress und am Ende jobDone.
    Q_INVOKABLE void job(const QString &title, const QStringList &args);
    Q_INVOKABLE QString chooseFolder(const QString &title);
    Q_INVOKABLE QString chooseFile(const QString &title, const QString &filter);
    Q_INVOKABLE void openPath(const QString &path);
    Q_INVOKABLE void copyText(const QString &text);

signals:
    void jobStarted(const QString &title);
    void jobProgress(const QString &title, double progress, const QString &line);
    void jobDone(const QString &title, bool ok, const QString &message);

private:
    QString m_core;
};
