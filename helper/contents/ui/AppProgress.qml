// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import org.kde.kirigami as Kirigami

/** Progress of a download or copy, drawn across the lower part of an app icon. */
Rectangle {
    id: root

    property int percent: 0

    x: parent.width * 0.06
    y: parent.height * 0.94 - height
    width: parent.width * 0.88
    height: Math.max(6, Math.round(parent.height * 0.15))
    radius: height / 2
    color: Qt.rgba(0, 0, 0, 0.72)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.55)

    Rectangle {
        x: 2
        y: 2
        height: parent.height - 4
        width: Math.max(height, (parent.width - 4) * Math.max(0, Math.min(100, root.percent)) / 100)
        radius: height / 2
        color: Kirigami.Theme.highlightColor

        Behavior on width {
            NumberAnimation {
                duration: Kirigami.Units.shortDuration
            }
        }
    }
}
