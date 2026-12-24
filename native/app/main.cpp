/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include <QApplication>
#include <QIcon>
#include <QJsonDocument>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QVariantMap>

/**
 * Connects the window to the theme's own scripts: tools/build.py knows all
 * settings and install.sh saves and applies them, exactly as on a terminal.
 */
class Theme : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString json READ json NOTIFY loaded) // what "build.py --describe" prints
    Q_PROPERTY(QString mode READ mode NOTIFY loaded)
    Q_PROPERTY(QString error READ error NOTIFY loaded)
    Q_PROPERTY(QString wallpaper READ wallpaper CONSTANT)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    Theme()
        : m_config(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation))
        , m_data(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation))
        , m_source(m_data + QStringLiteral("/glass2026/source"))
    {
        load();
    }

    QString json() const
    {
        return m_json;
    }

    QString mode() const
    {
        return m_mode;
    }

    QString error() const
    {
        return m_error;
    }

    QString wallpaper() const
    {
        return QStringLiteral("file://") + m_data + QStringLiteral("/wallpapers/Glass2026/contents/");
    }

    bool busy() const
    {
        return m_process != nullptr;
    }

    Q_INVOKABLE void apply(const QVariantMap &values, const QString &mode, bool layout)
    {
        if (m_process) {
            return;
        }
        QStringList args{m_source + QStringLiteral("/install.sh"), QStringLiteral("--settings-only"), QStringLiteral("--") + mode,
                         layout ? QStringLiteral("--layout") : QStringLiteral("--keep-layout")};
        for (auto it = values.cbegin(); it != values.cend(); ++it) {
            args << QStringLiteral("--set") << it.key() + u'=' + it.value().toString();
        }
        m_process = new QProcess(this);
        m_process->setProcessChannelMode(QProcess::MergedChannels);
        connect(m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart) {
                finish(false);
            }
        });
        connect(m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
            finish(code == 0 && status == QProcess::NormalExit);
        });
        m_process->start(QStringLiteral("bash"), args);
        Q_EMIT busyChanged();
    }

Q_SIGNALS:
    void loaded();
    void busyChanged();
    void applied(bool ok, const QString &output);

private:
    void load()
    {
        QProcess python;
        python.start(QStringLiteral("python3"),
                     {m_source + QStringLiteral("/tools/build.py"), QStringLiteral("--user"), m_config + QStringLiteral("/glass2026.conf"),
                      QStringLiteral("--describe")});
        python.waitForFinished(10000);
        const QByteArray output = python.readAllStandardOutput();
        const bool valid = QJsonDocument::fromJson(output).isArray();
        m_json = valid ? QString::fromUtf8(output) : QStringLiteral("[]");
        m_error = !valid ? QStringLiteral("The theme's files were not found. Run install.sh again.\n")
                + QString::fromUtf8(python.readAllStandardError()).trimmed()
                                       : QString();

        const QSettings globals(m_config + QStringLiteral("/kdeglobals"), QSettings::IniFormat);
        if (globals.value(QStringLiteral("KDE/AutomaticLookAndFeel")).toBool()) {
            m_mode = QStringLiteral("auto");
        } else {
            m_mode = globals.value(QStringLiteral("KDE/LookAndFeelPackage")).toString().contains(QLatin1String("light")) ? QStringLiteral("light")
                                                                                                                        : QStringLiteral("dark");
        }
        Q_EMIT loaded();
    }

    void finish(bool ok)
    {
        static const QRegularExpression colours(QStringLiteral("\x1b\\[[0-9;]*m(==>)?\\s*"));
        const QString output = QString::fromUtf8(m_process->readAll()).remove(colours).trimmed();
        m_process->deleteLater();
        m_process = nullptr;
        if (ok) {
            load();
        }
        Q_EMIT busyChanged();
        Q_EMIT applied(ok, output);
    }

    const QString m_config;
    const QString m_data;
    const QString m_source;
    QString m_json;
    QString m_mode;
    QString m_error;
    QProcess *m_process = nullptr;
};

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QApplication::setApplicationName(QStringLiteral("glass2026-settings"));
    QApplication::setApplicationDisplayName(QStringLiteral("Glass 2026 Settings"));
    QApplication::setDesktopFileName(QStringLiteral("org.glass2026.settings"));
    QApplication::setWindowIcon(QIcon::fromTheme(QStringLiteral("preferences-desktop-theme-global")));
    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }

    Theme theme;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("theme"), &theme);
    engine.load(QUrl(QStringLiteral("qrc:/Main.qml")));
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}

#include "main.moc"
