/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "window.h"

#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVariantAnimation>

#include <algorithm>

namespace KWin
{

/**
 * Plasma shows its panels while it still loads the widgets on them, so for a
 * moment they jump around and icons lie on top of each other. This keeps a new
 * panel invisible until nothing has moved on it for a while, and then fades it
 * in. Nothing is blurred behind an
 * invisible panel, which also makes the login lighter.
 */
class PanelReveal : public QObject
{
public:
    static bool isHidden(const EffectWindow *w)
    {
        return w->opacity() <= Invisible;
    }

    PanelReveal()
    {
        connect(effects, &EffectsHandler::windowAdded, this, &PanelReveal::added);
    }

    ~PanelReveal() override
    {
        const auto windows = effects->stackingOrder();
        for (EffectWindow *w : windows) {
            if (w->isDock() && w->window()) {
                w->window()->setOpacity(1);
            }
        }
    }

private:
    // KWin does not let a window draw that cannot be seen at all, and without
    // drawing Plasma would not finish its layout.
    static constexpr qreal Invisible = 0.01;
    static constexpr int Quiet = 350;
    static constexpr int Longest = 4000;

    void added(EffectWindow *w)
    {
        if (!w->isDock() || !w->window()) {
            return;
        }
        QPointer<Window> window = w->window();
        window->setOpacity(Invisible);
        auto quiet = new QTimer(window);
        quiet->setSingleShot(true);
        auto longest = new QTimer(quiet);
        longest->setSingleShot(true);
        const auto wait = [quiet]() {
            quiet->start(Quiet);
        };
        connect(window, &Window::frameGeometryChanged, quiet, wait);
        connect(window, &Window::damaged, quiet, wait);
        const auto show = [quiet, window]() {
            quiet->disconnect();
            quiet->deleteLater();
            if (window) {
                fadeIn(window);
            }
        };
        connect(quiet, &QTimer::timeout, this, show);
        connect(longest, &QTimer::timeout, this, show);
        quiet->start(Quiet);
        longest->start(Longest);
    }

    static void fadeIn(Window *window)
    {
        auto animation = new QVariantAnimation(window);
        animation->setDuration(std::max(1, int(effects->animationTimeFactor() * 220)));
        animation->setStartValue(Invisible);
        animation->setEndValue(1.0);
        animation->setEasingCurve(QEasingCurve::OutCubic);
        connect(animation, &QVariantAnimation::valueChanged, window, [window](const QVariant &value) {
            window->setOpacity(value.toReal());
        });
        animation->start(QAbstractAnimation::DeleteWhenStopped);
    }
};

} // namespace KWin
