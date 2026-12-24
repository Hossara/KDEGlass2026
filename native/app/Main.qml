/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.ApplicationWindow {
    id: window

    readonly property var sections: JSON.parse(theme.json)
    readonly property var settings: sections.reduce((all, section) => all.concat(section.items), [])
    property var values: ({}) // what the controls show
    property string mode: "dark"
    property int page: 0
    readonly property var changed: settings.filter(item => values[item.key] !== item.value)
    readonly property bool dirty: changed.length > 0 || mode !== theme.mode
    // From a menu bar and dock to one taskbar, or back
    readonly property bool replacesPanels: changed.some(item => item.replaces_panels && [item.value, values[item.key]].includes("taskbar"))

    function reload() {
        const next = {};
        for (const item of settings) {
            next[item.key] = item.value;
        }
        values = next;
        mode = theme.mode;
    }

    function set(key, value) {
        const next = Object.assign({}, values);
        next[key] = value;
        values = next;
        message.visible = false;
    }

    function apply() {
        message.visible = false;
        const next = {};
        for (const item of changed) {
            next[item.key] = values[item.key];
        }
        theme.apply(next, mode);
    }

    title: "Glass 2026 Settings"
    width: Kirigami.Units.gridUnit * 50
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 38
    minimumHeight: Kirigami.Units.gridUnit * 26
    visible: true
    color: Kirigami.Theme.backgroundColor

    Component.onCompleted: {
        reload();
        if (theme.error) {
            message.show(Kirigami.MessageType.Error, theme.error);
        }
    }

    Connections {
        target: theme
        function onApplied(ok, output) {
            if (ok) {
                window.reload();
                message.show(Kirigami.MessageType.Positive, "Saved and applied. Apps that are already open may need a restart.");
            } else {
                message.show(Kirigami.MessageType.Error, "The settings could not be applied.\n" + output);
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        ListView {
            id: list
            Layout.fillHeight: true
            Layout.preferredWidth: Kirigami.Units.gridUnit * 11
            Layout.margins: Kirigami.Units.smallSpacing
            model: window.sections
            keyNavigationEnabled: true
            Keys.onReleased: window.page = currentIndex
            onModelChanged: currentIndex = window.page // new data after applying
            activeFocusOnTab: true
            delegate: QQC2.ItemDelegate {
                required property int index
                required property var modelData
                width: ListView.view.width
                text: modelData.title
                highlighted: ListView.isCurrentItem
                onClicked: {
                    list.currentIndex = index;
                    window.page = index;
                }
            }
        }

        Kirigami.Separator {
            Layout.fillHeight: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            RowLayout {
                enabled: !theme.busy
                Kirigami.Heading {
                    Layout.fillWidth: true
                    text: window.sections[window.page]?.title ?? ""
                }
                QQC2.ButtonGroup {
                    id: modes
                }
                Repeater {
                    model: [["light", "Light"], ["dark", "Dark"], ["auto", "Automatic"]]
                    QQC2.Button {
                        required property var modelData
                        text: modelData[1]
                        checkable: true
                        checked: window.mode === modelData[0]
                        QQC2.ButtonGroup.group: modes
                        onClicked: window.mode = modelData[0]
                    }
                }
            }

            Preview {
                Layout.fillWidth: true
                values: window.values
                dark: window.mode !== "light"
            }

            Kirigami.InlineMessage {
                id: message
                function show(kind, words) {
                    type = kind;
                    text = words;
                    visible = true;
                }
                Layout.fillWidth: true
                showCloseButton: true
            }

            QQC2.ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                enabled: !theme.busy
                ColumnLayout {
                    width: scroll.availableWidth
                    spacing: Kirigami.Units.largeSpacing
                    Repeater {
                        model: window.sections[window.page]?.items ?? []
                        SettingRow {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.rightMargin: Kirigami.Units.gridUnit
                            setting: modelData
                            value: window.values[modelData.key] ?? modelData.value
                            onEdited: value => window.set(modelData.key, value)
                        }
                    }
                }
            }

            RowLayout {
                enabled: !theme.busy
                QQC2.Button {
                    text: "Defaults"
                    icon.name: "edit-undo"
                    enabled: window.settings.some(item => window.values[item.key] !== item.standard)
                    onClicked: {
                        const next = {};
                        for (const item of window.settings) {
                            next[item.key] = item.standard;
                        }
                        window.values = next;
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                QQC2.BusyIndicator {
                    running: theme.busy
                    visible: running
                    implicitHeight: applyButton.implicitHeight
                }
                QQC2.Button {
                    text: "Discard"
                    icon.name: "dialog-cancel"
                    enabled: window.dirty
                    onClicked: window.reload()
                }
                QQC2.Button {
                    id: applyButton
                    text: theme.busy ? "Applying…" : "Apply"
                    icon.name: "dialog-ok-apply"
                    highlighted: true
                    enabled: window.dirty
                    onClicked: window.replacesPanels ? question.open() : window.apply()
                }
            }
        }
    }

    QQC2.Dialog {
        id: question
        anchors.centerIn: parent
        width: Kirigami.Units.gridUnit * 24
        modal: true
        title: "Replace the panels?"
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        onAccepted: window.apply()
        QQC2.Label {
            width: parent.width
            wrapMode: Text.WordWrap
            text: "Switching between a taskbar and a menu bar with a dock creates new panels. Your pinned apps are kept, but other widgets you added to these panels are removed."
        }
    }
}
