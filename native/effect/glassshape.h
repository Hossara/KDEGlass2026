/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include <QList>
#include <QRectF>

#include <algorithm>
#include <array>
#include <cmath>
#include <numbers>
#include <optional>

namespace GlassShape
{

/// Corner radii in the order top left, top right, bottom right, bottom left.
using Radii = std::array<qreal, 4>;

/**
 * Clients describe a rounded pane as a stack of pixel rows. The lens needs the
 * real outline, so work the corner radii back out from those rows.
 *
 * Returns nothing if the region is not a single rounded rectangle; the caller
 * then falls back to plain blur.
 */
inline std::optional<Radii> infer(const QList<QRectF> &rects)
{
    if (rects.isEmpty()) {
        return std::nullopt;
    }
    QRectF bounds;
    qreal area = 0;
    for (const QRectF &rect : rects) {
        bounds |= rect;
        area += rect.width() * rect.height();
    }
    if (bounds.width() < 8 || bounds.height() < 8) {
        return std::nullopt;
    }

    // How far each side is short of reaching its corners.
    qreal topLeft = bounds.height(), bottomLeft = bounds.height();
    qreal topRight = bounds.height(), bottomRight = bounds.height();
    for (const QRectF &rect : rects) {
        if (rect.left() - bounds.left() < 0.5) {
            topLeft = std::min(topLeft, rect.top() - bounds.top());
            bottomLeft = std::min(bottomLeft, bounds.bottom() - rect.bottom());
        }
        if (bounds.right() - rect.right() < 0.5) {
            topRight = std::min(topRight, rect.top() - bounds.top());
            bottomRight = std::min(bottomRight, bounds.bottom() - rect.bottom());
        }
    }

    // A rasterised arc of radius r leaves its outermost pixel column about
    // r - sqrt(r) short of the corner. Solve that for r.
    const auto toRadius = [&bounds](qreal gap) {
        if (gap < 0.5) {
            return 0.0;
        }
        const qreal root = (1 + std::sqrt(1 + 4 * gap)) / 2;
        return std::min(std::round(root * root), std::min(bounds.width(), bounds.height()) / 2);
    };
    const Radii radii{toRadius(topLeft), toRadius(topRight), toRadius(bottomRight), toRadius(bottomLeft)};

    qreal expected = bounds.width() * bounds.height();
    qreal tolerance = 4;
    for (qreal radius : radii) {
        expected -= (1 - std::numbers::pi / 4) * radius * radius;
        tolerance += 2 * radius;
    }
    if (std::abs(expected - area) > tolerance) {
        return std::nullopt;
    }
    return radii;
}

} // namespace GlassShape
