// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later
"use strict";

// KWin leaves all of Plasma's windows out of its own open and close animations.
// Here the compositor fades the launcher, together with the blur behind it, so
// it is smooth even while Plasma is busy.
function isLauncher(window) {
    return window.caption === "Glass 2026 Launcher" && window.windowClass.indexOf("plasmashell") === 0;
}

effects.windowAdded.connect(window => {
    if (!isLauncher(window) || effects.hasActiveFullScreenEffect) {
        return;
    }
    window.setData(Effect.WindowForceBlurRole, true);
    animate({
        window: window,
        curve: QEasingCurve.OutCubic,
        duration: animationTime(240),
        type: Effect.Opacity,
        from: 0,
        to: 1
    });
});

effects.windowClosed.connect(window => {
    if (!isLauncher(window) || effects.hasActiveFullScreenEffect) {
        return;
    }
    window.setData(Effect.WindowForceBlurRole, true);
    animate({
        window: window,
        curve: QEasingCurve.OutCubic,
        duration: animationTime(180),
        type: Effect.Opacity,
        from: 1,
        to: 0
    });
});
