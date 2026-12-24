/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Effects

/// A small desktop that follows the settings before they are applied.
Rectangle {
    id: preview

    required property var values
    required property bool dark

    readonly property color glass: dark ? "#171a26" : "#f3f4fa"
    readonly property color ink: dark ? "#f3f4fb" : "#1b1d28"
    readonly property color accent: values.accent_light ? (dark ? values.accent_dark : values.accent_light) : "#0071e3"
    readonly property bool taskbar: values.dock_style === "taskbar"
    readonly property bool vertical: !taskbar && values.dock_position !== "bottom"
    readonly property real gap: values.dock_style === "attached" ? 0 : 6

    function num(name) {
        return Number(values[name] ?? 0);
    }

    implicitHeight: 210
    radius: 10
    color: "#30344a"

    Image {
        id: picture
        anchors.fill: parent
        source: theme.wallpaper + (preview.dark ? "images_dark" : "images") + "/3840x2160.jpg"
        sourceSize.width: 960
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    // Shown twice: sharp, and blurred inside the panes.
    MultiEffect {
        anchors.fill: parent
        source: picture
        maskEnabled: true
        maskSource: corners
    }
    Rectangle {
        id: corners
        anchors.fill: parent
        radius: preview.radius
        visible: false
        layer.enabled: true
    }

    component Pane: Rectangle {
        property real level: 0.5
        color: Qt.alpha(preview.glass, level)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, Math.min(preview.num("rim") / 100 * (preview.dark ? 0.22 : 0.7), 1))
    }

    Pane {
        id: bar
        visible: !preview.taskbar
        width: parent.width
        height: preview.num("bar_height") * 0.55
        topLeftRadius: preview.radius
        topRightRadius: preview.radius
        border.width: preview.values.bar_style === "clear" ? 0 : 1
        level: preview.num("bar_opacity") / 100
        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: 12
            text: "File   Edit   View"
            font.pixelSize: 9
            color: preview.ink
        }
    }

    Rectangle {
        id: frame
        width: 270
        height: 112
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -8
        radius: preview.num("window_radius") * 0.7
        color: Qt.alpha(preview.glass, preview.num("titlebar_opacity") / 100)
        border.width: 1
        border.color: Qt.alpha(preview.ink, 0.15)

        Row {
            y: 7
            x: preview.values.buttons === "right" ? parent.width - width - 9 : 9
            spacing: 5
            Repeater {
                model: ["#ff5f57", "#febc2e", "#28c840"]
                Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool plain: preview.values.window_style === "glyphs" || preview.values.window_style === "breeze"
                    width: 9
                    height: 9
                    radius: preview.values.window_style === "squares" ? 2.5 : 4.5
                    color: preview.values.window_style === "lights" ? modelData : plain ? "transparent" : Qt.alpha(preview.ink, 0.3)
                    Text {
                        anchors.centerIn: parent
                        visible: parent.plain
                        text: ["×", "−", "+"][parent.index]
                        color: preview.ink
                        font.pixelSize: 11
                    }
                }
            }
        }
        Rectangle {
            anchors { fill: parent; topMargin: 23; margins: 1 }
            bottomLeftRadius: frame.radius
            bottomRightRadius: frame.radius
            color: preview.dark ? "#10131c" : "#ffffff"
            Rectangle {
                anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
                width: 62
                height: 22
                radius: preview.num("control_radius") * 0.7
                color: preview.accent
                Text {
                    anchors.centerIn: parent
                    text: "Button"
                    color: "white"
                    font.pixelSize: 10
                }
            }
            Column {
                x: 12
                y: 12
                spacing: 7
                Repeater {
                    model: [150, 190, 120]
                    Rectangle {
                        required property int modelData
                        width: modelData
                        height: 5
                        radius: 2.5
                        color: Qt.alpha(preview.ink, 0.25)
                    }
                }
            }
        }
    }

    Pane {
        id: dock
        readonly property real thickness: preview.num("dock_height") * 0.55
        level: preview.num("opacity") / 100
        radius: Math.min(preview.num("dock_radius") * 0.55, thickness / 2)
        width: preview.taskbar ? parent.width - 2 * preview.gap : preview.vertical ? thickness : icons.width + 14
        height: preview.vertical ? icons.height + 14 : thickness
        x: preview.vertical ? (preview.values.dock_position === "left" ? preview.gap : parent.width - width - preview.gap) : (parent.width - width) / 2
        y: preview.vertical ? (parent.height - height) / 2 : parent.height - height - preview.gap

        Grid {
            id: icons
            anchors.centerIn: parent
            columns: preview.vertical ? 1 : 5
            spacing: preview.num("dock_spacing") * 0.55
            verticalItemAlignment: Grid.AlignVCenter
            horizontalItemAlignment: Grid.AlignHCenter
            Repeater {
                model: ["#2f8fff", "#ff375f", "#28c840", "#febc2e", "#8e44d6"]
                Rectangle {
                    required property string modelData
                    required property int index
                    readonly property real zoom: preview.values.dock_magnify === "yes" && index === 2 ? preview.num("dock_zoom") / 100 : 1
                    width: Math.min(dock.thickness * 0.72 * (preview.values.dock_magnify === "yes" ? 0.75 : 1) * zoom, dock.thickness - 4)
                    height: width
                    radius: width * 0.25
                    color: modelData
                }
            }
        }
    }
}
