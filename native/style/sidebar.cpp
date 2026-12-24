/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "sidebar.h"

#include <KColorScheme>
#include <KConfigGroup>
#include <KSharedConfig>

#include <QApplication>
#include <QBoxLayout>
#include <QDockWidget>
#include <QEvent>
#include <QLibrary>
#include <QMainWindow>
#include <QPainter>
#include <QStandardPaths>

namespace
{
constexpr int Gap = 6; // between the pane and the window
constexpr int Inset = 5; // between the pane and the list on it

/// The user's own settings, and those of the global theme
QStringList globalsPaths()
{
    const QString folder = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return {folder + QStringLiteral("/kdeglobals"), folder + QStringLiteral("/kdedefaults/kdeglobals")};
}

/// False while the user has another colour scheme, which has no glass variant
bool hasGlassScheme()
{
    return !qApp->property("KDE_COLOR_SCHEME_PATH").toString().isEmpty();
}

/// QQuickWidget::setClearColor, without loading Qt Quick into every app
void setClearColor(QWidget *quickWidget, const QColor &color)
{
    using Setter = void (*)(QWidget *, const QColor &);
    static const auto set = reinterpret_cast<Setter>(QLibrary::resolve(QStringLiteral("Qt6QuickWidgets"), 6, "_ZN12QQuickWidget13setClearColorERK6QColor"));
    if (set) {
        set(quickWidget, color);
    }
}

/// QQuickWidget::rootObject. The pointer is a QQuickItem, whose first base is QObject.
QObject *rootItem(QWidget *quickWidget)
{
    using Getter = QObject *(*)(const QWidget *);
    static const auto get = reinterpret_cast<Getter>(QLibrary::resolve(QStringLiteral("Qt6QuickWidgets"), 6, "_ZNK12QQuickWidget10rootObjectEv"));
    return get ? get(quickWidget) : nullptr;
}

/// Hides the backgrounds of the app, its pages and their headers
void hideBackgrounds(QObject *app)
{
    const auto children = app->children();
    for (QObject *child : children) {
        if (child->inherits("QQuickRectangle")) {
            child->setProperty("visible", false);
        }
        for (QObject *control : {child, child->property("header").value<QObject *>()}) {
            if (auto background = control ? control->property("background").value<QObject *>() : nullptr) {
                background->setProperty("visible", false);
            }
        }
    }
}

class Pane : public QWidget
{
public:
    using QWidget::QWidget;

protected:
    void paintEvent(QPaintEvent *) override
    {
        // Same background as the window, so only the outline is drawn.
        QColor line = palette().color(QPalette::WindowText);
        line.setAlphaF(0.16);
        QPainter painter(this);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setPen(QPen(line, 1));
        painter.drawRoundedRect(QRectF(rect()).adjusted(Gap + 0.5, Gap + 0.5, -Gap - 0.5, -Gap - 0.5), 12, 12);
    }
};
}

bool GlassSidebar::isWanted()
{
    const QString app = QCoreApplication::applicationName();
    const QString file = QCoreApplication::applicationFilePath().section(u'/', -1);
    return (app == QLatin1String("systemsettings") || file == QLatin1String("systemsettings") || isFileManager())
        && KSharedConfig::openConfig(QStringLiteral("glass2026rc"))->group(QStringLiteral("Controls")).readEntry("Sidebar", true);
}

bool GlassSidebar::isFileManager()
{
    return QCoreApplication::applicationFilePath().section(u'/', -1) == QLatin1String("dolphin");
}

GlassSidebar::GlassSidebar()
{
    useScheme();
    qApp->installEventFilter(this); // until the main window appears
    m_globals.addPaths(globalsPaths());
    m_changed.setSingleShot(true);
    m_changed.setInterval(300);
    connect(&m_globals, &QFileSystemWatcher::fileChanged, &m_changed, qOverload<>(&QTimer::start));
    connect(&m_changed, &QTimer::timeout, this, [this]() {
        m_globals.addPaths(globalsPaths()); // files are replaced when they are saved
        useScheme();
    });
}

GlassSidebar::~GlassSidebar()
{
    if (qApp) {
        qApp->setProperty("KDE_COLOR_SCHEME_PATH", QVariant());
    }
}

void GlassSidebar::useScheme()
{
    const KConfig globals(QStringLiteral("kdeglobals"));
    const QString name = globals.group(QStringLiteral("General")).readEntry("ColorScheme", QString());
    const QString path = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("glass2026/") + name + (isFileManager() ? QStringLiteral("Files.colors") : QStringLiteral("Window.colors")));
    if (qApp->property("KDE_COLOR_SCHEME_PATH").toString() != path) {
        qApp->setProperty("KDE_COLOR_SCHEME_PATH", path.isEmpty() ? QVariant() : QVariant(path));
        if (m_window) {
            // KDE leaves the colours of an app alone while the property is set.
            const auto scheme = path.isEmpty() ? KSharedConfig::openConfig() : KSharedConfig::openConfig(path);
            const QPalette palette = KColorScheme::createApplicationPalette(scheme);
            QApplication::setPalette(palette);
            Q_EMIT qApp->paletteChanged(palette);
            QEvent change(QEvent::ApplicationPaletteChange);
            QCoreApplication::sendEvent(qApp, &change);
        }
    }
}

void GlassSidebar::wrapSidebar()
{
    if (m_pane || !m_window || !hasGlassScheme()) {
        return;
    }
    const auto widgets = m_window->findChildren<QWidget *>();
    for (QWidget *list : widgets) {
        if (!list->inherits("QQuickWidget")) {
            continue;
        }
        // The list of pages is the first widget in a row, with a fixed width.
        const auto row = list->parentWidget() ? qobject_cast<QHBoxLayout *>(list->parentWidget()->layout()) : nullptr;
        if (!row || row->indexOf(list) != 0 || list->minimumWidth() != list->maximumWidth()) {
            continue;
        }
        m_pane = new Pane(list->parentWidget());
        delete row->replaceWidget(list, m_pane);
        auto layout = new QVBoxLayout(m_pane);
        layout->setContentsMargins(Gap + Inset, Gap + Inset, Gap + Inset, Gap + Inset);
        layout->addWidget(list);
        m_pane->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Expanding);
        m_pane->show();
        list->setFocus();
        m_list = list;
        setClearColor(list, m_window->palette().color(QPalette::Window));
        if (QObject *root = rootItem(list)) {
            const auto items = root->children();
            for (QObject *item : items) {
                if (item->metaObject()->indexOfProperty("pageStack") >= 0) {
                    hideBackgrounds(item);
                } else if (item->metaObject()->indexOfProperty("visible") >= 0) {
                    item->setProperty("visible", false); // lines that separate the list from the page
                }
            }
        }
        return;
    }
}

void GlassSidebar::wrapPanels()
{
    if (!hasGlassScheme()) {
        return;
    }
    const auto docks = m_window->findChildren<QDockWidget *>(Qt::FindDirectChildrenOnly);
    for (QDockWidget *dock : docks) {
        QWidget *panel = dock->widget();
        if (!panel || dock->objectName() == QLatin1String("terminalDock") || dynamic_cast<Pane *>(panel)) {
            continue;
        }
        auto pane = new Pane;
        auto layout = new QVBoxLayout(pane);
        layout->setContentsMargins(Gap + Inset, Gap + Inset, Gap + Inset, Gap + Inset);
        dock->setWidget(pane);
        layout->addWidget(panel);
        panel->show();
    }
}

bool GlassSidebar::eventFilter(QObject *watched, QEvent *event)
{
    if (!m_window && watched->isWidgetType()) {
        const auto window = qobject_cast<QMainWindow *>(watched);
        if (window && window->isWindow()) {
            m_window = window;
            window->installEventFilter(this);
            qApp->removeEventFilter(this);
        }
    } else if (watched == m_window && event->type() == QEvent::Show) {
        isFileManager() ? wrapPanels() : wrapSidebar();
    } else if (watched == m_window && event->type() == QEvent::PaletteChange && m_list) {
        setClearColor(m_list, m_window->palette().color(QPalette::Window));
        m_list->update();
    }
    return QObject::eventFilter(watched, event);
}
