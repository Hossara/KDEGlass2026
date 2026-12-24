/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include <KConfigGroup>
#include <KSharedConfig>

#include <QPainter>
#include <QPainterPath>
#include <QProxyStyle>
#include <QStyleFactory>
#include <QStyleOptionButton>
#include <QStylePlugin>

#include <algorithm>

/**
 * KDE's Breeze style with glass buttons and fields.
 *
 * Only what has a visible frame is drawn here. Sizes, text, arrows and all
 * other controls are Breeze's own, so apps are laid out as usual. Qt Quick
 * apps such as System Settings draw their controls with this style as well.
 */
class GlassStyle : public QProxyStyle
{
    Q_OBJECT

public:
    GlassStyle()
        : QProxyStyle(QStringLiteral("breeze"))
        , m_radius(KSharedConfig::openConfig(QStringLiteral("glass2026rc"))->group(QStringLiteral("Controls")).readEntry("Radius", 9.0))
    {
        setObjectName(QStringLiteral("glass2026"));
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
        } else if (control == CC_SpinBox) {
            const auto spin = qstyleoption_cast<const QStyleOptionSpinBox *>(option);
            if (spin && spin->frame && (spin->subControls & SC_SpinBoxFrame)) {
                drawField(painter, spin);
                QStyleOptionSpinBox rest(*spin);
                rest.subControls &= ~SC_SpinBoxFrame;
                QProxyStyle::drawComplexControl(control, &rest, painter, widget);
                return;
            }
        }
        QProxyStyle::drawComplexControl(control, option, painter, widget);
    }

private:
    static QColor mix(const QColor &a, const QColor &b, qreal amount)
    {
        const auto part = [amount](float from, float to) {
            return float(from + (to - from) * amount);
        };
        return QColor::fromRgbF(part(a.redF(), b.redF()), part(a.greenF(), b.greenF()), part(a.blueF(), b.blueF()), part(a.alphaF(), b.alphaF()));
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
        const QColor base = palette.color(QPalette::Button);
        const bool dark = base.lightnessF() < 0.5;

        QColor fill = flat ? alpha(ink, 0) : base;
        if (primary && enabled && !flat) {
            fill = mix(fill, accent, 0.35);
        }
        if (down || checked) {
            fill = flat ? alpha(ink, 0.16) : mix(fill, down ? accent : ink, down ? 0.4 : 0.18);
        } else if (hover) {
            fill = flat ? alpha(ink, 0.09) : mix(fill, dark ? QColor(Qt::white) : accent, dark ? 0.08 : 0.1);
        }
        QLinearGradient glass(option->rect.topLeft(), option->rect.bottomLeft());
        glass.setColorAt(0, flat ? fill : mix(fill, alpha(Qt::white, fill.alphaF()), dark ? 0.07 : 0.4));
        glass.setColorAt(1, fill);

        const QColor outline = focus || (hover && !flat) ? accent : flat ? alpha(ink, 0) : alpha(ink, enabled ? 0.2 : 0.1);
        drawPanel(painter, option->rect, glass, outline, alpha(Qt::white, flat || !enabled ? 0 : dark ? 0.16 : 0.8));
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
};

class GlassStylePlugin : public QStylePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "glassstyle.json")

public:
    QStyle *create(const QString &key) override
    {
        return key.compare(QLatin1String("glass2026"), Qt::CaseInsensitive) == 0 ? new GlassStyle : nullptr;
    }
};

#include "glassstyle.moc"
