// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQml
import org.kde.layershell as LayerShell

/**
 * Plasma keeps maximised windows away from a floating panel only as far as the
 * panel reaches when it is joined to the screen edge. This adds the gap of one
 * that stays floating.
 */
QtObject {
    id: root

    required property var panel // PanelView
    property bool wanted: false

    readonly property var layer: panel?.LayerShell.Window ?? null
    readonly property int full: panel ? (panel.width > panel.height ? panel.height : panel.width) : 0
    readonly property bool active: wanted && layer !== null && panel.floating && panel.visibilityMode === 0

    onActiveChanged: apply()
    onFullChanged: apply()
    Component.onCompleted: apply()

    function apply(): void {
        if (!layer || layer.exclusionZone < 0) {
            return; // shows above windows, or hides
        }
        const zone = active ? full : panel.thickness;
        if (layer.exclusionZone !== zone) {
            layer.exclusionZone = zone;
            panel.requestUpdate();
        }
    }

    readonly property Connections plasma: Connections {
        target: root.layer
        function onExclusionZoneChanged(): void {
            if (root.active) {
                root.apply();
            }
        }
    }
}
