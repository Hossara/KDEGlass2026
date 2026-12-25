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

// When the dock asks for another length, KWin moves it to its new place at once,
// but Plasma draws the new size a little later. Until then the old picture
// would stand beside its place, so it is shown where it was.
function isPanel(window) {
    return window.dock && window.windowClass.indexOf("plasmashell") === 0;
}

function onGeometryChanged(window, old) {
    const now = window.geometry;
    const resized = Math.abs(now.width - old.width) > 0.5 || Math.abs(now.height - old.height) > 0.5;
    if (resized) {
        if (window.glassHold) {
            cancel(window.glassHold);
            delete window.glassHold;
        }
        return;
    }
    const x = old.x - now.x, y = old.y - now.y;
    // Along the edge only, and not for a panel that goes somewhere else.
    if ((x === 0) === (y === 0) || Math.abs(x + y) > 200) {
        return;
    }
    if (window.glassHold) {
        cancel(window.glassHold);
    }
    window.setData(Effect.WindowForceBlurRole, true);
    window.glassHold = animate({
        window: window,
        duration: 500, // at most, it ends with the new size
        type: Effect.Translation,
        from: {value1: x, value2: y},
        to: {value1: x, value2: y}
    });
}

function watchPanel(window) {
    if (isPanel(window)) {
        window.windowFrameGeometryChanged.connect(onGeometryChanged);
    }
}
effects.windowAdded.connect(watchPanel);
effects.stackingOrder.forEach(watchPanel);
