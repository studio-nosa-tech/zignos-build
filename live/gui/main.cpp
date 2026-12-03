#include "backend.h"

#include <QCommandLineOption>
#include <QCommandLineParser>
#include <QDir>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QTimer>

int main(int argc, char *argv[])
{
    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("ZIGNOS GUI installer"));
    parser.addHelpOption();
    parser.addOption(QCommandLineOption(QStringLiteral("windowed"),
                                        QStringLiteral("Run in a window instead of fullscreen.")));
    parser.addOption(QCommandLineOption(QStringLiteral("geometry"),
                                        QStringLiteral("Window size, e.g. 1000x660."),
                                        QStringLiteral("WxH")));
    parser.addOption(QCommandLineOption(QStringLiteral("step"),
                                        QStringLiteral("Initial step (0-7)."),
                                        QStringLiteral("n")));
    parser.addOption(QCommandLineOption(QStringLiteral("mode"),
                                        QStringLiteral("Initial mode: offline or online."),
                                        QStringLiteral("mode"), QStringLiteral("offline")));
    parser.addOption(QCommandLineOption(QStringLiteral("demo"),
                                        QStringLiteral("Demo data and a simulated install.")));
    parser.addOption(QCommandLineOption(QStringLiteral("screenshot"),
                                        QStringLiteral("Render one frame to a PNG and exit."),
                                        QStringLiteral("path")));
    parser.addOption(QCommandLineOption(QStringLiteral("delay"),
                                        QStringLiteral("Milliseconds before the screenshot."),
                                        QStringLiteral("ms"), QStringLiteral("2200")));
    parser.addOption(QCommandLineOption(QStringLiteral("smoke-test"),
                                        QStringLiteral("Load QML, then exit.")));

    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationName(QStringLiteral("zignos-installer-gui"));
    QGuiApplication::setApplicationDisplayName(QStringLiteral("ZIGNOS Installer"));
    QGuiApplication::setOrganizationName(QStringLiteral("Studio NOSA"));
    QGuiApplication::setWindowIcon(QIcon(QStringLiteral(":/assets/logo.png")));

    parser.process(app);

    const bool screenshot = parser.isSet(QStringLiteral("screenshot"));
    const bool smoke = parser.isSet(QStringLiteral("smoke-test"));
    const bool windowed = parser.isSet(QStringLiteral("windowed")) || screenshot || smoke;
    const bool demo = parser.isSet(QStringLiteral("demo"))
                      || screenshot || smoke;

    // Render with the software backend in test modes so the GUI also works
    // under QT_QPA_PLATFORM=offscreen on a build host without a GPU.
    if (screenshot || smoke)
        qputenv("QT_QUICK_BACKEND", "software");

    int width = 1100;
    int height = 760;
    const QString geometry = parser.value(QStringLiteral("geometry"));
    if (!geometry.isEmpty()) {
        const QRegularExpression re(QStringLiteral("^(\\d+)x(\\d+)$"));
        const auto m = re.match(geometry);
        if (m.hasMatch()) {
            width = m.captured(1).toInt();
            height = m.captured(2).toInt();
        }
    } else if (screenshot || smoke) {
        width = 1000;
        height = 660;
    }

    int step = 0;
    if (parser.isSet(QStringLiteral("step"))) {
        bool ok = false;
        const int value = parser.value(QStringLiteral("step")).toInt(&ok);
        if (ok)
            step = value;
    }

    QString mode = parser.value(QStringLiteral("mode")).toLower();
    if (mode != QLatin1String("online"))
        mode = QStringLiteral("offline");

    // Use a predictable style: the Live image also ships Plasma's
    // org.kde.desktop style, which would otherwise restyle the controls.
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    Backend backend(windowed, width, height, step, demo, mode);

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("backend"), &backend);
    engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (screenshot) {
        const QString path = parser.value(QStringLiteral("screenshot"));
        int delay = 2200;
        if (parser.isSet(QStringLiteral("delay")))
            delay = parser.value(QStringLiteral("delay")).toInt();
        QTimer::singleShot(qMax(100, delay), &app, [&engine, path]() {
            auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
            if (!window) {
                qWarning("zignos-installer-gui: no window for the screenshot");
                QCoreApplication::exit(1);
                return;
            }
            const QImage image = window->grabWindow();
            if (image.isNull() || !image.save(path)) {
                qWarning("zignos-installer-gui: could not save %s", qPrintable(path));
                QCoreApplication::exit(1);
                return;
            }
            QCoreApplication::quit();
        });
    } else if (smoke) {
        QTimer::singleShot(1200, &app, []() {
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
