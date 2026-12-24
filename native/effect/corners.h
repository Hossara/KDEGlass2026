/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "scene/borderradius.h"
#include "window.h"

#include <KConfigGroup>
#include <KSharedConfig>

#include <QObject>

#include <algorithm>

namespace KWin
{

/**
 * Rounds the corners of apps that draw their own title bar. Windows with a
 * KDE title bar get their corners from the decoration, and apps that bring
 * their own shadow (GTK, for example) have rounded themselves already.
 */
class CornerRounder : public QObject
{
public:
    CornerRounder()
    {
        connect(effects, &EffectsHandler::windowAdded, this, &CornerRounder::watch);
        reconfigure();
        for (EffectWindow *w : effects->stackingOrder()) {
            watch(w);
        }
    }

    ~CornerRounder() override
    {
        m_radius = 0;
        updateAll();
    }

    void reconfigure()
    {
        const auto config = KSharedConfig::openConfig(QStringLiteral("glass2026rc"));
        config->reparseConfiguration();
        m_radius = std::clamp(config->group(QStringLiteral("Window")).readEntry("Radius", 14), 0, 30);
        updateAll();
    }

private:
    void watch(EffectWindow *w)
    {
        Window *window = w->window();
        if (!window || !window->isNormalWindow()) {
            return;
        }
        const auto refresh = [this, w]() {
            update(w);
        };
        connect(window, &Window::decorationChanged, this, refresh);
        connect(window, &Window::maximizedChanged, this, refresh);
        connect(window, &Window::fullScreenChanged, this, refresh);
        connect(window, &Window::frameGeometryChanged, this, refresh);
        update(w);
    }

    void updateAll()
    {
        for (EffectWindow *w : effects->stackingOrder()) {
            update(w);
        }
    }

    void update(EffectWindow *w)
    {
        Window *window = w->window();
        if (!window || w->isDeleted() || !window->isNormalWindow() || window->isDecorated()) {
            return;
        }
        const auto frame = window->frameGeometry();
        const bool plain = frame == window->bufferGeometry() && window->isResizable() && !window->isFullScreen()
            && window->maximizeMode() != MaximizeFull && frame != effects->clientArea(ScreenArea, w)
            && frame != effects->clientArea(MaximizeArea, w);
        window->setBorderRadius(plain && m_radius > 0 ? BorderRadius(m_radius) : BorderRadius());
    }

    qreal m_radius = 0;
};

} // namespace KWin
