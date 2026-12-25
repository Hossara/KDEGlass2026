/*
    SPDX-FileCopyrightText: 2026 Moshajar contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include <KConfigGroup>
#include <KSharedConfig>

#include "sidebar.h"

#include <QEvent>
#include <QLayout>
#include <QPainter>
#include <QPainterPath>
#include <QProxyStyle>
#include <QStyleFactory>
#include <QStyleOptionButton>
#include <QStylePlugin>

#include <algorithm>
#include <memory>

namespace
{
/// Room between the round ends of a control and what is in it, on top of Breeze's.
constexpr int FieldPadding = 5;
constexpr int ButtonPadding = 6;
constexpr int ToolPadding = 4;

/// The path in Dolphin and the file dialogs starts right at the outline of its field.
class PathPadding : public QObject
{
public:
    explicit PathPadding(QWidget *navigator)
        : QObject(navigator)
        , m_navigator(navigator)
    {
        // The text field for typing a path has its own outline and fills all of it.
        const auto children = navigator->findChildren<QWidget *>(Qt::FindDirectChildrenOnly);
        for (QWidget *child : children) {
            if (child->inherits("KUrlComboBox")) {
                child->installEventFilter(this);
                m_editable = !child->isHidden();
            }
        }
        update();
    }

    bool eventFilter(QObject *, QEvent *event) override
    {
        if (event->type() == QEvent::ShowToParent || event->type() == QEvent::HideToParent) {
            m_editable = event->type() == QEvent::ShowToParent;
            update();
        }
        return false;
    }

private:
    void update()
    {
        if (QLayout *layout = m_navigator->layout()) {
            const int padding = m_editable ? 0 : 8;
            layout->setContentsMargins(padding, 0, padding / 2, 0);
        }
    }

    QWidget *const m_navigator;
    bool m_editable = false;
};

/// Text fields in Qt Quick, such as the password prompt, set their own padding.
/// This keeps text away from the round ends. A side with buttons has more already.
class QuickFieldPadding : public QObject
{
    Q_OBJECT

public:
    static void add(QObject *styleItem)
    {
        QObject *field = styleItem->property("control").value<QObject *>();
        if (field && field->inherits("QQuickTextField") && !field->findChild<QuickFieldPadding *>(Qt::FindDirectChildrenOnly)) {
            new QuickFieldPadding(field);
        }
    }

private Q_SLOTS:
    void update()
    {
        const qreal width = m_field->property("width").toReal();
        if (m_updating || (width > 0 && width <= 60)) {
            return;
        }
        m_updating = true;
        for (const char *name : {"leftPadding", "rightPadding"}) {
            if (m_field->property(name).toReal() < MinimumPadding) {
                write(name, MinimumPadding);
            }
        }
        m_updating = false;
    }

private:
    static constexpr qreal MinimumPadding = 11;

    explicit QuickFieldPadding(QObject *field)
        : QObject(field)
        , m_field(field)
    {
        connect(field, SIGNAL(leftPaddingChanged()), this, SLOT(update()));
        connect(field, SIGNAL(rightPaddingChanged()), this, SLOT(update()));
        connect(field, SIGNAL(widthChanged()), this, SLOT(update()));
        update();
    }

    /// Past the animation that some fields have on their padding, which would run each time.
    void write(const char *name, qreal value)
    {
        const QMetaObject *meta = m_field->metaObject();
        const int index = meta->indexOfProperty(name);
        while (meta && meta->propertyOffset() > index) {
            meta = meta->superClass();
        }
        if (index < 0 || !meta || !meta->d.static_metacall) {
            return;
        }
        int status = -1, flags = 0;
        void *arguments[] = {&value, nullptr, &status, &flags};
        meta->d.static_metacall(m_field, QMetaObject::WriteProperty, index - meta->propertyOffset(), arguments);
    }

    QObject *const m_field;
    bool m_updating = false;
};
}

/**
 * KDE's Breeze style with glass buttons and fields.
 *
 * Only what has a visible frame is drawn here, with a little more room at its
 * round ends. Heights, text, arrows and all other controls are Breeze's own. Qt Quick
 * apps such as System Settings draw their controls with this style as well.
 */
class GlassStyle : public QProxyStyle
{
    Q_OBJECT

public:
    GlassStyle()
        : QProxyStyle(QStringLiteral("breeze"))
        , m_radius(KSharedConfig::openConfig(QStringLiteral("moshajarrc"))->group(QStringLiteral("Controls")).readEntry("Radius", 9.0))
    {
        setObjectName(QStringLiteral("moshajar"));
    }

    using QProxyStyle::polish;

    void polish(QApplication *app) override
    {
        QProxyStyle::polish(app);
        if (GlassSidebar::isWanted()) {
            m_sidebar.reset(new GlassSidebar);
        }
    }

    void polish(QWidget *widget) override
    {
        QProxyStyle::polish(widget);
        if (widget->inherits("KUrlNavigator") && !widget->property("moshajarPadding").toBool()) {
            widget->setProperty("moshajarPadding", true);
            new PathPadding(widget);
        }
    }

    int pixelMetric(PixelMetric metric, const QStyleOption *option, const QWidget *widget) const override
    {
        const int value = QProxyStyle::pixelMetric(metric, option, widget);
        return metric == PM_LineEditIconMargin ? std::max(value, 9) : value;
    }

    QSize sizeFromContents(ContentsType type, const QStyleOption *option, const QSize &contents, const QWidget *widget) const override
    {
        QSize size = QProxyStyle::sizeFromContents(type, option, contents, widget);
        if (type == CT_PushButton) {
            const auto button = qstyleoption_cast<const QStyleOptionButton *>(option);
            if (button && !button->text.isEmpty()) {
                size.rwidth() += 2 * ButtonPadding;
            }
        } else if (type == CT_ToolButton) {
            const auto tool = qstyleoption_cast<const QStyleOptionToolButton *>(option);
            if (tool && !tool->text.isEmpty() && (tool->toolButtonStyle == Qt::ToolButtonTextBesideIcon || tool->toolButtonStyle == Qt::ToolButtonTextOnly)) {
                size.rwidth() += 2 * ToolPadding;
            }
        } else if (hasField(option)) {
            size.rwidth() += 2 * FieldPadding;
            if (type == CT_LineEdit && !widget) {
                const QObject *item = option->styleObject;
                if (item && item->metaObject()->indexOfSignal("controlChanged()") >= 0) {
                    // The field is only known after its first size was asked for.
                    connect(item, SIGNAL(controlChanged()), this, SLOT(addFieldPadding()), Qt::UniqueConnection);
                }
            }
        }
        return size;
    }

    QRect subElementRect(SubElement element, const QStyleOption *option, const QWidget *widget) const override
    {
        const QRect rect = QProxyStyle::subElementRect(element, option, widget);
        return element == SE_LineEditContents && hasField(option) ? padded(rect) : rect;
    }

    QRect subControlRect(ComplexControl control, const QStyleOptionComplex *option, SubControl part, const QWidget *widget) const override
    {
        const bool inside = control == CC_ComboBox ? part == SC_ComboBoxArrow || part == SC_ComboBoxEditField
            : control == CC_SpinBox && (part == SC_SpinBoxUp || part == SC_SpinBoxDown || part == SC_SpinBoxEditField);
        if (inside && hasField(option)) {
            if (const auto combo = qstyleoption_cast<const QStyleOptionComboBox *>(option)) {
                QStyleOptionComboBox inner(*combo);
                inner.rect = padded(combo->rect);
                return QProxyStyle::subControlRect(control, &inner, part, widget);
            }
            if (const auto spin = qstyleoption_cast<const QStyleOptionSpinBox *>(option)) {
                QStyleOptionSpinBox inner(*spin);
                inner.rect = padded(spin->rect);
                return QProxyStyle::subControlRect(control, &inner, part, widget);
            }
        }
        return QProxyStyle::subControlRect(control, option, part, widget);
    }

    void drawControl(ControlElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget) const override
    {
        // Breeze paints these in one go, so its frame has to be left out here.
        if (const auto button = qstyleoption_cast<const QStyleOptionButton *>(option)) {
            if (element == CE_PushButtonBevel) {
                proxy()->drawPrimitive(PE_PanelButtonCommand, button, painter, widget);
                return;
            }
            if (element == CE_PushButton) {
                proxy()->drawControl(CE_PushButtonBevel, button, painter, widget);
                QStyleOptionButton label(*button);
                label.rect = proxy()->subElementRect(SE_PushButtonContents, button, widget);
                proxy()->drawControl(CE_PushButtonLabel, &label, painter, widget);
                return;
            }
        }
        QProxyStyle::drawControl(element, option, painter, widget);
    }

    void drawPrimitive(PrimitiveElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget) const override
    {
        switch (element) {
        case PE_PanelButtonCommand: {
            const auto button = qstyleoption_cast<const QStyleOptionButton *>(option);
            const bool flat = button && (button->features & QStyleOptionButton::Flat);
            const bool primary = button && (button->features & QStyleOptionButton::DefaultButton);
            drawButton(painter, option, flat, primary);
            return;
        }
        case PE_PanelButtonTool:
            drawButton(painter, option, option->state & State_AutoRaise, false);
            return;
        case PE_PanelLineEdit:
        case PE_FrameLineEdit:
            if (const auto frame = qstyleoption_cast<const QStyleOptionFrame *>(option); frame && frame->lineWidth <= 0) {
                break; // inside a combo box or a spin box, which has its own frame
            }
            drawField(painter, option);
            return;
        case PE_IndicatorDockWidgetResizeHandle:
            if (m_sidebar) {
                return; // the panels have an outline of their own
            }
            break;
        default:
            break;
        }
        QProxyStyle::drawPrimitive(element, option, painter, widget);
    }

    void drawComplexControl(ComplexControl control, const QStyleOptionComplex *option, QPainter *painter, const QWidget *widget) const override
    {
        if (control == CC_ComboBox) {
            const auto combo = qstyleoption_cast<const QStyleOptionComboBox *>(option);
            if (combo && combo->frame && (combo->subControls & SC_ComboBoxFrame)) {
                if (combo->editable) {
                    drawField(painter, combo);
                } else {
                    drawButton(painter, combo, false, false);
                }
                QStyleOptionComboBox rest(*combo);
                rest.subControls &= ~SC_ComboBoxFrame;
                rest.rect = padded(rest.rect); // Breeze places the arrow by itself
                QProxyStyle::drawComplexControl(control, &rest, painter, widget);
                return;
            }
        } else if (control == CC_ToolButton && (option->subControls & SC_ToolButton)) {
            if (const auto tool = qstyleoption_cast<const QStyleOptionToolButton *>(option)) {
                proxy()->drawPrimitive(PE_PanelButtonTool, tool, painter, widget);
                // An idle flat button is only an icon and a label in Breeze.
                QStyleOptionToolButton rest(*tool);
                const State states = State_MouseOver | State_Sunken | State_On | State_Raised | State_HasFocus;
                rest.state = (tool->state & ~states) | State_AutoRaise;
                rest.activeSubControls = SC_None;
                QProxyStyle::drawComplexControl(control, &rest, painter, widget);
                return;
            }
        } else if (control == CC_ScrollBar) {
            // Leave out the line that Breeze draws between a scroll bar and the page.
            const QRect line = option->state & State_Horizontal
                ? QRect(0, 0, option->rect.width(), 1)
                : alignedRect(option->direction, Qt::AlignLeft, QSize(1, option->rect.height()), option->rect);
            painter->save();
            painter->setClipRegion(QRegion(option->rect).subtracted(line), Qt::IntersectClip);
            QProxyStyle::drawComplexControl(control, option, painter, widget);
            painter->restore();
            return;
        } else if (control == CC_SpinBox) {
            const auto spin = qstyleoption_cast<const QStyleOptionSpinBox *>(option);
            if (spin && spin->frame && (spin->subControls & SC_SpinBoxFrame)) {
                drawField(painter, spin);
                QStyleOptionSpinBox rest(*spin);
                rest.subControls &= ~SC_SpinBoxFrame;
                rest.rect = padded(rest.rect);
                QProxyStyle::drawComplexControl(control, &rest, painter, widget);
                return;
            }
        }
        QProxyStyle::drawComplexControl(control, option, painter, widget);
    }

private Q_SLOTS:
    void addFieldPadding()
    {
        QuickFieldPadding::add(sender());
    }

private:
    /// A field, combo box or spin box with an outline of its own
    static bool hasField(const QStyleOption *option)
    {
        if (const auto line = qstyleoption_cast<const QStyleOptionFrame *>(option)) {
            return line->lineWidth > 0;
        }
        if (const auto combo = qstyleoption_cast<const QStyleOptionComboBox *>(option)) {
            return combo->frame;
        }
        const auto spin = qstyleoption_cast<const QStyleOptionSpinBox *>(option);
        return spin && spin->frame;
    }

    static QRect padded(const QRect &rect)
    {
        return rect.width() > 60 ? rect.adjusted(FieldPadding, 0, -FieldPadding, 0) : rect;
    }

    static QColor alpha(QColor color, qreal value)
    {
        color.setAlphaF(value);
        return color;
    }

    void drawPanel(QPainter *painter, const QRect &rect, const QBrush &fill, const QColor &outline, const QColor &rim) const
    {
        // Half a pixel in, so that the one pixel outline is sharp.
        const QRectF shape = QRectF(rect).adjusted(1.5, 1.5, -1.5, -1.5);
        if (shape.width() <= 0 || shape.height() <= 0) {
            return;
        }
        const qreal radius = std::min({m_radius, shape.width() / 2, shape.height() / 2});
        painter->save();
        painter->setRenderHint(QPainter::Antialiasing);
        painter->setPen(outline.alpha() > 0 ? QPen(outline, 1) : QPen(Qt::NoPen));
        painter->setBrush(fill);
        painter->drawRoundedRect(shape, radius, radius);
        if (rim.alpha() > 0) { // light along the upper edge, fading out downwards
            QLinearGradient light(shape.topLeft(), shape.bottomLeft());
            light.setColorAt(0, rim);
            light.setColorAt(std::clamp(radius / shape.height(), 0.1, 0.5), alpha(rim, 0));
            painter->setPen(QPen(light, 1));
            painter->setBrush(Qt::NoBrush);
            const qreal inner = std::max(radius - 1, 0.0);
            painter->drawRoundedRect(shape.adjusted(1, 1, -1, -1), inner, inner);
        }
        painter->restore();
    }

    void drawButton(QPainter *painter, const QStyleOption *option, bool flat, bool primary) const
    {
        const bool enabled = option->state & State_Enabled;
        const bool down = enabled && (option->state & State_Sunken);
        const bool checked = option->state & State_On;
        const bool hover = enabled && (option->state & State_MouseOver);
        // Flat buttons only show the focus when it was moved with the keyboard.
        const bool focus = enabled && (option->state & State_HasFocus) && (!flat || (option->state & State_KeyboardFocusChange));
        if (flat && !down && !checked && !hover && !focus) {
            return;
        }
        const QPalette &palette = option->palette;
        const QColor accent = palette.color(QPalette::Highlight);
        const QColor ink = palette.color(QPalette::ButtonText);
        const bool dark = palette.color(QPalette::Window).lightnessF() < 0.5;

        // Flat pills, a little darker or lighter than what they are on.
        QColor fill = flat ? alpha(ink, 0) : alpha(ink, !enabled ? 0.05 : dark ? 0.12 : 0.08);
        if (primary && enabled && !flat) {
            fill = alpha(accent, dark ? 0.55 : 0.35);
        }
        if (down || checked) {
            fill = flat ? alpha(ink, 0.16) : primary || down ? alpha(accent, 0.7) : alpha(ink, 0.24);
        } else if (hover) {
            fill = flat ? alpha(ink, 0.09) : alpha(primary ? accent : ink, fill.alphaF() + (primary ? 0.12 : 0.06));
        }
        drawPanel(painter, option->rect, fill, focus ? accent : QColor(Qt::transparent), alpha(Qt::white, flat || !enabled || !dark ? 0 : 0.1));
    }

    void drawField(QPainter *painter, const QStyleOption *option) const
    {
        const bool enabled = option->state & State_Enabled;
        const bool active = enabled && (option->state & (State_HasFocus | State_MouseOver));
        const QPalette &palette = option->palette;
        const QColor outline = active ? palette.color(QPalette::Highlight) : alpha(palette.color(QPalette::Text), enabled ? 0.2 : 0.1);
        drawPanel(painter, option->rect, palette.color(QPalette::Base), outline, Qt::transparent);
    }

    const qreal m_radius;
    std::unique_ptr<GlassSidebar> m_sidebar;
};

class GlassStylePlugin : public QStylePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "glassstyle.json")

public:
    QStyle *create(const QString &key) override
    {
        return key.compare(QLatin1String("moshajar"), Qt::CaseInsensitive) == 0 ? new GlassStyle : nullptr;
    }
};

#include "glassstyle.moc"
