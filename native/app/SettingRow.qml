/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

/// One setting: name and hint on the left, a fitting control on the right.
RowLayout {
    id: row

    required property var setting
    required property string value

    signal edited(string value)

    spacing: Kirigami.Units.largeSpacing

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        QQC2.Label {
            Layout.fillWidth: true
            text: row.setting.label
            wrapMode: Text.WordWrap
        }
        QQC2.Label {
            Layout.fillWidth: true
            visible: text.length > 0
            text: row.setting.hint
            wrapMode: Text.WordWrap
            font: Kirigami.Theme.smallFont
            opacity: 0.7
        }
    }

    Loader {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 15
        sourceComponent: ({range: rangeControl, choice: choiceControl, switch: switchControl, color: colorControl})[row.setting.type]
    }

    Component {
        id: rangeControl
        RowLayout {
            QQC2.Slider {
                Layout.fillWidth: true
                from: row.setting.low
                to: row.setting.high
                value: Number(row.value)
                Accessible.name: row.setting.label
                onMoved: row.edited(String(Math.round(value)))
            }
            QQC2.Label {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                horizontalAlignment: Text.AlignRight
                text: row.value + row.setting.unit
            }
        }
    }

    Component {
        id: choiceControl
        QQC2.ComboBox {
            model: row.setting.choices
            textRole: "text"
            valueRole: "value"
            currentIndex: row.setting.choices.findIndex(choice => choice.value === row.value)
            Accessible.name: row.setting.label
            onActivated: row.edited(currentValue)
        }
    }

    Component {
        id: switchControl
        Item {
            implicitHeight: toggle.implicitHeight
            QQC2.Switch {
                id: toggle
                anchors.right: parent.right
                checked: row.value === "yes"
                Accessible.name: row.setting.label
                onToggled: row.edited(checked ? "yes" : "no")
            }
        }
    }

    Component {
        id: colorControl
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: ["#0071e3", "#8e44d6", "#ff375f", "#ff9500", "#28a745", "#6e7681"]
                Rectangle {
                    required property string modelData
                    implicitWidth: Kirigami.Units.gridUnit * 1.4
                    implicitHeight: implicitWidth
                    radius: width / 2
                    color: modelData
                    border.width: row.value === modelData ? 3 : 0
                    border.color: Kirigami.Theme.textColor
                    TapHandler {
                        onTapped: row.edited(parent.modelData)
                    }
                }
            }
            Item {
                Layout.fillWidth: true
            }
            QQC2.Button {
                text: row.value
                Accessible.name: row.setting.label
                icon.name: "color-picker"
                icon.color: row.value
                onClicked: dialog.open()
            }
            ColorDialog {
                id: dialog
                selectedColor: row.value
                onAccepted: row.edited(selectedColor.toString().slice(0, 7))
            }
        }
    }
}
