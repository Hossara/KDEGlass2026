/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "scene/borderradius.h"
#include "scene/shadowitem.h"
#include "scene/windowitem.h"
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
 *
 * Also takes the shadow away from a clear menu bar, because Plasma has only
 * one shadow for all panels and the dock needs it.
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
        m_clearBar = false;
        updateAll();
    }

    void reconfigure()
    {
        const auto config = KSharedConfig::openConfig(QStringLiteral("glass2026rc"));
        config->reparseConfiguration();
        m_radius = std::clamp(config->group(QStringLiteral("Window")).readEntry("Radius", 14), 0, 30);
        m_clearBar = config->group(QStringLiteral("Window")).readEntry("ClearBar", true);
        updateAll();
    }

    /// The menu bar along the top of a screen, unless it should be frosted
    bool isClearBar(const EffectWindow *w) const
    {
        if (!m_clearBar || !w->isDock() || w->isDeleted()) {
            return false;
        }
        const auto frame = w->frameGeometry();
        const auto screen = effects->clientArea(ScreenArea, w);
        return frame.top() <= screen.top() && frame.left() <= screen.left() && frame.right() >= screen.right()
            && frame.height() < screen.height() / 4;
    }

private:
    void watch(EffectWindow *w)
    {
        Window *window = w->window();
        if (window && w->isDock()) {
            const auto refresh = [this, w]() {
                updateBar(w);
            };
            connect(window, &Window::shadowChanged, this, refresh);
            connect(window, &Window::frameGeometryChanged, this, refresh);
            updateBar(w);
        }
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
            updateBar(w);
        }
    }

    void updateBar(EffectWindow *w)
    {
        if (w->isDock() && w->windowItem() && w->windowItem()->shadowItem()) {
            w->windowItem()->shadowItem()->setVisible(!isClearBar(w));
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
    bool m_clearBar = false;
};

} // namespace KWin
