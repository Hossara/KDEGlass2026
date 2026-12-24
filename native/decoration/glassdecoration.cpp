/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "glassdecoration.h"

#include <KDecoration3/DecoratedWindow>
#include <KDecoration3/DecorationSettings>
#include <KDecoration3/DecorationShadow>

#include <KConfigGroup>
#include <KPluginFactory>
#include <KSharedConfig>

#include <QFontMetricsF>
#include <QIcon>
#include <QPainter>
#include <QPainterPath>

#include <algorithm>
#include <cmath>

K_PLUGIN_FACTORY_WITH_JSON(GlassDecorationFactory, "glassdecoration.json", registerPlugin<Glass::Decoration>();)

using KDecoration3::ColorGroup;
using KDecoration3::ColorRole;
using KDecoration3::DecorationButtonType;

namespace Glass
{

constexpr qreal DotSize = 13;
constexpr qreal ButtonSize = 21; // the dot plus a comfortable click area
constexpr qreal SideMargin = 9;

Settings Settings::load()
{
    const auto config = KSharedConfig::openConfig(QStringLiteral("glass2026rc"));
    config->reparseConfiguration();
    const KConfigGroup group = config->group(QStringLiteral("Window"));
    Settings s;
    const QString style = group.readEntry("ButtonStyle", QStringLiteral("lights"));
    if (style == QLatin1String("squares")) {
        s.buttons = ButtonStyle::Squares;
    } else if (style == QLatin1String("glyphs")) {
        s.buttons = ButtonStyle::Glyphs;
    }
    s.opacity = std::clamp(group.readEntry("TitlebarOpacity", 72), 10, 100) / 100.0;
    s.radius = std::clamp(group.readEntry("Radius", 14), 0, 30);
    s.rim = std::clamp(group.readEntry("Rim", 100), 0, 200) / 100.0;
    s.shadowSize = std::clamp(group.readEntry("ShadowSize", 28), 0, 64);
    s.shadowStrength = std::clamp(group.readEntry("ShadowStrength", 34), 0, 100) / 100.0;
    return s;
}

static QColor withAlpha(QColor color, qreal alpha)
{
    color.setAlphaF(std::clamp(alpha, 0.0, 1.0));
    return color;
}

static bool isDark(const QColor &color)
{
    return qGray(color.rgb()) < 128;
}

Decoration::Decoration(QObject *parent, const QVariantList &args)
    : KDecoration3::Decoration(parent, args)
{
}

bool Decoration::init()
{
    m_settings = Settings::load();

    const auto create = [this](DecorationButtonType type, KDecoration3::Decoration *, QObject *parent) -> KDecoration3::DecorationButton * {
        return new Button(type, this, parent);
    };
    using Group = KDecoration3::DecorationButtonGroup;
    m_left = std::make_unique<Group>(Group::Position::Left, this, create);
    m_right = std::make_unique<Group>(Group::Position::Right, this, create);

    const auto w = window();
    using KDecoration3::DecoratedWindow;
    connect(w, &DecoratedWindow::activeChanged, this, &Decoration::updateFrame);
    connect(w, &DecoratedWindow::paletteChanged, this, &Decoration::updateFrame);
    connect(w, &DecoratedWindow::maximizedChanged, this, &Decoration::updateGeometry);
    connect(w, &DecoratedWindow::adjacentScreenEdgesChanged, this, &Decoration::updateGeometry);
    connect(w, &DecoratedWindow::widthChanged, this, &Decoration::updateGeometry);
    connect(w, &DecoratedWindow::shadedChanged, this, &Decoration::updateGeometry);
    connect(w, &DecoratedWindow::captionChanged, this, [this]() {
        update(titleBar());
    });
    connect(w, &DecoratedWindow::iconChanged, this, [this]() {
        update(titleBar());
    });

    const auto s = settings();
    using KDecoration3::DecorationSettings;
    connect(s.get(), &DecorationSettings::reconfigured, this, &Decoration::reconfigure);
    connect(s.get(), &DecorationSettings::fontChanged, this, &Decoration::updateGeometry);
    connect(s.get(), &DecorationSettings::decorationButtonsLeftChanged, this, &Decoration::placeButtons, Qt::QueuedConnection);
    connect(s.get(), &DecorationSettings::decorationButtonsRightChanged, this, &Decoration::placeButtons, Qt::QueuedConnection);

    updateGeometry();
    return true;
}

void Decoration::reconfigure()
{
    m_settings = Settings::load();
    updateGeometry();
}

void Decoration::updateGeometry()
{
    const qreal text = std::ceil(QFontMetricsF(settings()->font()).height());
    m_height = std::max(ButtonSize, text) + 11;
    setBorders(QMarginsF(0, m_height, 0, 0));
    setTitleBar(QRectF(0, 0, size().width(), m_height));

    const qreal grip = settings()->largeSpacing();
    const qreal side = window()->isMaximizedHorizontally() ? 0 : grip;
    setResizeOnlyBorders(QMarginsF(side, 0, side, window()->isMaximizedVertically() ? 0 : grip));

    placeButtons();
    updateFrame();
}

void Decoration::placeButtons()
{
    const qreal y = (m_height - ButtonSize) / 2;
    m_left->setSpacing(0);
    m_right->setSpacing(0);
    m_left->setPos(QPointF(SideMargin, y));
    m_right->setPos(QPointF(size().width() - SideMargin - m_right->geometry().width(), y));
    update();
}

void Decoration::updateFrame()
{
    const auto w = window();
    const bool active = w->isActive();

    // Square off the corners that touch a screen edge.
    const Qt::Edges edges = w->adjacentScreenEdges();
    const auto corner = [&](Qt::Edges sides) {
        return w->isMaximized() || (edges & sides) == sides ? 0.0 : m_settings.radius;
    };
    m_topLeft = corner(Qt::TopEdge | Qt::LeftEdge);
    m_topRight = corner(Qt::TopEdge | Qt::RightEdge);
    const KDecoration3::BorderRadius radius(m_topLeft, m_topRight,
                                            corner(Qt::BottomEdge | Qt::RightEdge), corner(Qt::BottomEdge | Qt::LeftEdge));
    setBorderRadius(radius);

    const QColor bar = w->color(active ? ColorGroup::Active : ColorGroup::Inactive, ColorRole::TitleBar);
    if (w->isMaximized()) {
        setBorderOutline(KDecoration3::BorderOutline());
        setShadow(nullptr);
    } else {
        // KWin blends this as a premultiplied colour, so white at 20% is written as 20% grey.
        const qreal strength = std::min(m_settings.rim, 1.5);
        const QColor line = isDark(bar) ? withAlpha(QColor::fromRgbF(0.22 * strength, 0.22 * strength, 0.24 * strength), 0.22 * strength)
                                        : withAlpha(Qt::black, 0.16);
        setBorderOutline(KDecoration3::BorderOutline(1, line, radius));
        setShadow(shadowFor(active));
    }

    const bool translucent = m_settings.opacity < 1;
    setOpaque(!translucent && w->isMaximized());
    setBlurRegion(translucent ? QRegion(QRectF(0, 0, size().width(), m_height).toAlignedRect()) : QRegion());
    update();
}

std::shared_ptr<KDecoration3::DecorationShadow> Decoration::shadowFor(bool active) const
{
    // Every window with the same settings shares these two images.
    static Settings cachedFor;
    static std::shared_ptr<KDecoration3::DecorationShadow> cache[2];
    if (!(cachedFor == m_settings)) {
        cachedFor = m_settings;
        cache[0].reset();
        cache[1].reset();
    }
    if (m_settings.shadowSize <= 0 || m_settings.shadowStrength <= 0) {
        return nullptr;
    }
    auto &shadow = cache[active ? 1 : 0];
    if (shadow) {
        return shadow;
    }

    const int size = m_settings.shadowSize;
    const int radius = std::ceil(m_settings.radius);
    const int drop = size / 4;
    const int box = 2 * radius + 9;
    const int extent = box + 2 * size;
    const qreal strength = m_settings.shadowStrength * (active ? 1.15 : 0.6);

    QImage image(extent, extent, QImage::Format_ARGB32_Premultiplied);
    const qreal centre = extent / 2.0;
    const qreal flat = box / 2.0 - radius;
    for (int y = 0; y < extent; ++y) {
        auto line = reinterpret_cast<QRgb *>(image.scanLine(y));
        for (int x = 0; x < extent; ++x) {
            const qreal dx = std::max(std::abs(x + 0.5 - centre) - flat, 0.0);
            const qreal dy = std::max(std::abs(y + 0.5 - centre) - flat, 0.0);
            const qreal distance = std::max(std::hypot(dx, dy) - radius, qreal(-drop));
            // Fades from under the window, so there is no solid band below it.
            const qreal fade = std::max(1 - (distance + drop) / (size + drop), 0.0);
            line[x] = qRgba(0, 0, 0, qRound(255 * std::min(strength, 1.0) * std::pow(fade, 2.4)));
        }
    }
    // Nothing below the window itself: the title bar is translucent.
    QPainter painter(&image);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setCompositionMode(QPainter::CompositionMode_DestinationOut);
    painter.setPen(Qt::NoPen);
    painter.setBrush(Qt::black);
    painter.drawRoundedRect(QRectF(size, size - drop, box, box), radius, radius);
    painter.end();

    shadow = std::make_shared<KDecoration3::DecorationShadow>();
    shadow->setPadding(QMarginsF(size, size - drop, size, size + drop));
    shadow->setInnerShadowRect(QRectF(extent / 2, extent / 2, 1, 1));
    shadow->setShadow(image);
    return shadow;
}

void Decoration::paint(QPainter *painter, const QRectF &repaintArea)
{
    const QRectF bar(0, 0, size().width(), m_height);
    if (!bar.intersects(repaintArea)) {
        return;
    }
    const auto w = window();
    const auto group = w->isActive() ? ColorGroup::Active : ColorGroup::Inactive;
    const QColor base = w->color(group, ColorRole::TitleBar);

    // KWin rounds the app's own corners, but not the title bar's.
    QPainterPath shape;
    shape.moveTo(0, m_height);
    shape.lineTo(0, m_topLeft);
    shape.arcTo(0, 0, 2 * m_topLeft, 2 * m_topLeft, 180, -90);
    shape.lineTo(bar.width() - m_topRight, 0);
    shape.arcTo(bar.width() - 2 * m_topRight, 0, 2 * m_topRight, 2 * m_topRight, 90, -90);
    shape.lineTo(bar.width(), m_height);
    shape.closeSubpath();

    painter->save();
    painter->setCompositionMode(QPainter::CompositionMode_Source);
    painter->fillRect(bar, Qt::transparent);
    painter->setCompositionMode(QPainter::CompositionMode_SourceOver);
    painter->setRenderHint(QPainter::Antialiasing);
    painter->fillPath(shape, withAlpha(base, m_settings.opacity));
    if (m_settings.rim > 0 && !w->isMaximized()) {
        painter->fillRect(QRectF(m_topLeft, 0, bar.width() - m_topLeft - m_topRight, 1), withAlpha(Qt::white, (isDark(base) ? 0.16 : 0.70) * m_settings.rim));
    }
    painter->restore();

    const qreal left = m_left->geometry().right() + SideMargin;
    const qreal right = (m_right->geometry().width() > 0 ? m_right->geometry().left() : bar.width()) - SideMargin;
    if (right > left) {
        const QFont font = settings()->font();
        const QFontMetricsF metrics(font);
        const QString caption = metrics.elidedText(w->caption(), Qt::ElideMiddle, right - left);
        // Centre on the window, but slide aside when the buttons are in the way.
        const qreal width = std::min(std::ceil(metrics.horizontalAdvance(caption)) + 2, right - left);
        const qreal x = std::clamp((bar.width() - width) / 2, left, right - width);
        painter->setFont(font);
        painter->setPen(w->color(group, ColorRole::Foreground));
        painter->drawText(QRectF(x, 0, width, bar.height()), Qt::AlignCenter | Qt::TextSingleLine, caption);
    }

    m_left->paint(painter, repaintArea);
    m_right->paint(painter, repaintArea);
}

ButtonStyle Decoration::buttonStyle() const
{
    return m_settings.buttons;
}

bool Decoration::buttonsHovered() const
{
    return m_buttonsHovered;
}

void Decoration::updateButtonHover()
{
    const auto any = [](const auto &group) {
        return std::ranges::any_of(group->buttons(), [](const auto *button) {
            return button->isHovered();
        });
    };
    const bool hovered = any(m_left) || any(m_right);
    if (hovered != m_buttonsHovered) {
        m_buttonsHovered = hovered;
        update(titleBar());
    }
}

Button::Button(DecorationButtonType type, Decoration *decoration, QObject *parent)
    : KDecoration3::DecorationButton(type, decoration, parent)
{
    setGeometry(QRectF(0, 0, ButtonSize, ButtonSize));
    connect(this, &DecorationButton::hoveredChanged, decoration, &Decoration::updateButtonHover);

    const auto w = decoration->window();
    using KDecoration3::DecoratedWindow;
    switch (type) {
    case DecorationButtonType::Close:
        setVisible(w->isCloseable());
        connect(w, &DecoratedWindow::closeableChanged, this, &Button::setVisible);
        break;
    case DecorationButtonType::Maximize:
        setVisible(w->isMaximizeable());
        connect(w, &DecoratedWindow::maximizeableChanged, this, &Button::setVisible);
        break;
    case DecorationButtonType::Minimize:
        setVisible(w->isMinimizeable());
        connect(w, &DecoratedWindow::minimizeableChanged, this, &Button::setVisible);
        break;
    case DecorationButtonType::ContextHelp:
        setVisible(w->providesContextHelp());
        connect(w, &DecoratedWindow::providesContextHelpChanged, this, &Button::setVisible);
        break;
    case DecorationButtonType::Shade:
        setVisible(w->isShadeable());
        connect(w, &DecoratedWindow::shadeableChanged, this, &Button::setVisible);
        break;
    case DecorationButtonType::ApplicationMenu:
        setVisible(w->hasApplicationMenu());
        connect(w, &DecoratedWindow::hasApplicationMenuChanged, this, &Button::setVisible);
        break;
    default:
        break;
    }
}

void Button::paint(QPainter *painter, const QRectF &repaintArea)
{
    if (!isVisible() || !geometry().intersects(repaintArea)) {
        return;
    }
    const auto deco = static_cast<Decoration *>(decoration());
    const auto w = deco->window();
    QRectF dot(0, 0, DotSize, DotSize);
    dot.moveCenter(geometry().center());

    painter->save();
    painter->setRenderHint(QPainter::Antialiasing);

    if (type() == DecorationButtonType::Menu) {
        w->icon().paint(painter, dot.adjusted(-1.5, -1.5, 1.5, 1.5).toRect());
        painter->restore();
        return;
    }
    if (type() == DecorationButtonType::Spacer) {
        painter->restore();
        return;
    }

    if (deco->buttonStyle() != ButtonStyle::Lights) {
        const bool glyphsOnly = deco->buttonStyle() == ButtonStyle::Glyphs;
        const QColor ink = w->color(w->isActive() ? ColorGroup::Active : ColorGroup::Inactive, ColorRole::Foreground);
        const bool alert = type() == DecorationButtonType::Close && (isHovered() || isPressed());
        qreal level = glyphsOnly ? 0 : 0.18;
        if (isPressed()) {
            level = 0.34;
        } else if (isHovered() || isChecked()) {
            level = 0.24;
        }
        const QRectF pad = glyphsOnly ? dot.adjusted(-3, -3, 3, 3) : dot.adjusted(-0.5, -0.5, 0.5, 0.5);
        painter->setPen(Qt::NoPen);
        painter->setBrush(alert ? QColor(0xe8, 0x3b, 0x36).darker(isPressed() ? 120 : 100) : withAlpha(ink, level));
        if (glyphsOnly) {
            painter->drawEllipse(pad);
        } else {
            painter->drawRoundedRect(pad, 4, 4);
        }
        if (glyphsOnly || deco->buttonsHovered() || isChecked()) {
            drawGlyph(painter, dot, alert ? QColor(Qt::white) : withAlpha(ink, isEnabled() ? 0.85 : 0.35));
        }
        painter->restore();
        return;
    }

    const bool lit = w->isActive() || deco->buttonsHovered();
    const QColor text = w->color(w->isActive() ? ColorGroup::Active : ColorGroup::Inactive, ColorRole::Foreground);
    QColor fill = withAlpha(text, 0.22);
    if (lit && isEnabled()) {
        switch (type()) {
        case DecorationButtonType::Close:
            fill = QColor(0xff, 0x5f, 0x57);
            break;
        case DecorationButtonType::Minimize:
            fill = QColor(0xfe, 0xbc, 0x2e);
            break;
        case DecorationButtonType::Maximize:
            fill = QColor(0x28, 0xc8, 0x40);
            break;
        default:
            fill = withAlpha(text, isChecked() ? 0.62 : 0.34);
            break;
        }
    }
    if (isPressed()) {
        fill = fill.darker(125);
    }
    painter->setPen(QPen(withAlpha(Qt::black, 0.14), 0.8));
    painter->setBrush(fill);
    painter->drawEllipse(dot.adjusted(0.4, 0.4, -0.4, -0.4));

    if (deco->buttonsHovered() || isChecked()) {
        drawGlyph(painter, dot, withAlpha(Qt::black, 0.65));
    }
    painter->restore();
}

void Button::drawGlyph(QPainter *painter, const QRectF &dot, const QColor &color) const
{
    painter->setPen(QPen(color, 1.3, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    painter->setBrush(Qt::NoBrush);
    const QPointF c = dot.center();
    const qreal s = DotSize * 0.19;
    const auto line = [&](qreal x1, qreal y1, qreal x2, qreal y2) {
        painter->drawLine(c + QPointF(x1, y1) * s, c + QPointF(x2, y2) * s);
    };
    switch (type()) {
    case DecorationButtonType::Close:
        line(-1, -1, 1, 1);
        line(1, -1, -1, 1);
        break;
    case DecorationButtonType::Minimize:
        line(-1.2, 0, 1.2, 0);
        break;
    case DecorationButtonType::Maximize:
        line(-1.2, 0, 1.2, 0);
        if (!isChecked()) {
            line(0, -1.2, 0, 1.2);
        }
        break;
    case DecorationButtonType::KeepAbove:
    case DecorationButtonType::Shade:
        line(-1.1, 0.5, 0, -0.6);
        line(0, -0.6, 1.1, 0.5);
        break;
    case DecorationButtonType::KeepBelow:
        line(-1.1, -0.5, 0, 0.6);
        line(0, 0.6, 1.1, -0.5);
        break;
    case DecorationButtonType::ApplicationMenu:
        line(-1.1, -0.9, 1.1, -0.9);
        line(-1.1, 0, 1.1, 0);
        line(-1.1, 0.9, 1.1, 0.9);
        break;
    case DecorationButtonType::ContextHelp: {
        QFont font = painter->font();
        font.setPixelSize(10);
        font.setBold(true);
        painter->setFont(font);
        painter->drawText(dot, Qt::AlignCenter, QStringLiteral("?"));
        break;
    }
    default: // on all desktops and anything added later
        painter->setBrush(painter->pen().color());
        painter->setPen(Qt::NoPen);
        painter->drawEllipse(c, s * 0.8, s * 0.8);
        break;
    }
}

} // namespace Glass

#include "glassdecoration.moc"
#include "moc_glassdecoration.cpp"
