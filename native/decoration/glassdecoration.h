/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include <KDecoration3/Decoration>
#include <KDecoration3/DecorationButton>
#include <KDecoration3/DecorationButtonGroup>

#include <QVariantList>

#include <memory>

namespace Glass
{

/// How the title bar buttons look.
enum class ButtonStyle {
    Lights, ///< red, yellow and green dots
    Squares, ///< soft grey squares
    Glyphs, ///< plain symbols
};

struct Settings
{
    ButtonStyle buttons = ButtonStyle::Lights;
    qreal opacity = 0.72;
    qreal radius = 14;
    qreal rim = 1.0;
    int shadowSize = 28;
    qreal shadowStrength = 0.34;

    static Settings load();
    bool operator==(const Settings &) const = default;
};

class Decoration : public KDecoration3::Decoration
{
    Q_OBJECT

public:
    explicit Decoration(QObject *parent = nullptr, const QVariantList &args = {});

    bool init() override;
    void paint(QPainter *painter, const QRectF &repaintArea) override;

    ButtonStyle buttonStyle() const;

    /// macOS habit: pointing at one button labels the whole group.
    bool buttonsHovered() const;
    void updateButtonHover();

private:
    void reconfigure();
    void updateGeometry();
    void updateFrame();
    void placeButtons();
    std::shared_ptr<KDecoration3::DecorationShadow> shadowFor(bool active) const;

    Settings m_settings;
    std::unique_ptr<KDecoration3::DecorationButtonGroup> m_left;
    std::unique_ptr<KDecoration3::DecorationButtonGroup> m_right;
    bool m_buttonsHovered = false;
    // KDecoration applies borders and radii a moment later, so its own getters
    // still return the old values while the title bar is laid out.
    qreal m_height = 0;
    qreal m_topLeft = 0;
    qreal m_topRight = 0;
};

class Button : public KDecoration3::DecorationButton
{
    Q_OBJECT

public:
    Button(KDecoration3::DecorationButtonType type, Decoration *decoration, QObject *parent);

    void paint(QPainter *painter, const QRectF &repaintArea) override;

private:
    void drawGlyph(QPainter *painter, const QRectF &dot, const QColor &color) const;
};

} // namespace Glass
