// OpenDock – Linux-Oberfläche (Qt 6 + Kirigami). GPL-3.0-or-later.
#include <QApplication>
#include <QCommandLineParser>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include "core.h"

int main(int argc, char *argv[]) {
    // Nutzt unter KDE den Plasma-Stil (Breeze) und folgt sonst dem Systemthema,
    // auch unter Omarchy/Hyprland (Farben über qt6ct/Kvantum).
    // Im AppImage fehlt der Plasma-Stil; dort Qt-eigener Stil und mitgelieferte Breeze-Symbole.
    const bool appImage = !qEnvironmentVariableIsEmpty("APPDIR");
    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) QQuickStyle::setStyle(appImage ? "Fusion" : "org.kde.desktop");
    QApplication app(argc, argv);
    if (appImage) {
        QIcon::setThemeSearchPaths(QStringList{qEnvironmentVariable("APPDIR") + "/usr/share/icons"} + QIcon::themeSearchPaths());
        QIcon::setThemeName("breeze");
    }
    app.setApplicationName("OpenDock");
    app.setOrganizationDomain("opendock.org");
    app.setDesktopFileName("org.opendock.OpenDock");

    QCommandLineParser parser;
    parser.addHelpOption();
    QCommandLineOption shot("screenshot", "Fenster zeichnen, Bild speichern und beenden.", "datei.png");
    parser.addOption(shot);
    parser.process(app);

    Core core;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("core", &core);
    engine.rootContext()->setContextProperty("startPage", qEnvironmentVariable("OPENDOCK_PAGE"));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, []() { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("OpenDock", "Main");
    if (engine.rootObjects().isEmpty()) return 1;

    if (parser.isSet(shot)) {
        const QString path = parser.value(shot);
        auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        if (win) win->setFlag(Qt::WindowDoesNotAcceptFocus, true);   // anderen Programmen nicht den Fokus nehmen
        // ≈120 Bilder abwarten, dann das Fenster als Bild speichern.
        QTimer::singleShot(2500, &app, [win, path]() {
            if (win) win->grabWindow().save(path);
            QCoreApplication::exit(0);
        });
    }
    return app.exec();
}
