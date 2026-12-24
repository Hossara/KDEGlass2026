// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import org.kde.kirigami as Kirigami

/** One dot for each open window of an app, and a number when there are many. */
Item {
    id: root

    property int count: 0
    property bool active: false
    property bool vertical: false
    property bool farSide: false // dots on the right, for a dock on the right
    property real edge: 3 // distance from the edge of the dock

    readonly property real size: 4
    readonly property bool number: count > 4

    visible: count > 0
    opacity: active ? 0.95 : 0.65

    Grid {
        visible: !root.number
        spacing: 2
        rows: root.vertical ? -1 : 1
        columns: root.vertical ? 1 : -1
        x: !root.vertical ? (root.width - width) / 2 : root.farSide ? root.width - width - root.edge : root.edge
        y: root.vertical ? (root.height - height) / 2 : root.height - height - root.edge

        Repeater {
            model: root.number ? 0 : root.count
            Rectangle {
                // The active app has a short bar when it has a single window.
                readonly property real longSide: root.active && root.count === 1 ? 12 : root.size
                width: root.vertical ? root.size : longSide
                height: root.vertical ? longSide : root.size
                radius: root.size / 2
                color: Kirigami.Theme.textColor
            }
        }
    }

    Rectangle {
        visible: root.number
        width: Math.max(height, label.implicitWidth + 6)
        height: 12
        radius: 6
        color: Kirigami.Theme.textColor
        x: !root.vertical ? (root.width - width) / 2 : root.farSide ? root.width - width - 1 : 1
        y: root.vertical ? (root.height - height) / 2 : root.height - height - 1

        Text {
            id: label
            anchors.centerIn: parent
            text: root.count
            color: Kirigami.Theme.backgroundColor
            font.pixelSize: 9
            font.bold: true
        }
    }
}
