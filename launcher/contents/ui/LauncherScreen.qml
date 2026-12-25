// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.private.kicker as Kicker

/**
 * The launcher itself. Its window is hidden and shown again instead of closed,
 * so nothing has to be loaded or drawn anew when it opens.
 */
Kicker.DashboardWindow {
    id: root

    property bool open: false
    property var apps: null
    required property Kicker.RunnerModel runner

    readonly property string query: field.text.trim()
    readonly property var results: query !== "" && runner.count > 0 ? runner.modelForRow(0) : null

    title: "Glass 2026 Launcher" // the effect in motion/ knows the window by this name
    backgroundColor: "transparent"
    keyEventProxy: field

    function prepare(): void {}

    onOpenChanged: {
        if (open) {
            prepare();
            field.clear();
            grid.positionViewAtBeginning();
            grid.currentIndex = -1;
            arrive.stop();
            page.zoom = Kirigami.Units.longDuration > 1 ? 1.08 : 1;
            page.waiting = true;
            showFullScreen();
            requestActivate();
            field.forceActiveFocus();
        } else {
            menu.close();
            hide(); // KWin fades it out
        }
    }
    // The first picture can take a moment, so the zoom starts after it.
    onFrameSwapped: {
        if (page.waiting) {
            page.waiting = false;
            arrive.start();
        }
    }
    onActiveChanged: {
        if (!active && !menu.shown) {
            open = false;
        }
    }
    onKeyEscapePressed: {
        if (field.text !== "") {
            field.clear();
        } else {
            open = false;
        }
    }
    onQueryChanged: runner.query = query

    function launch(index: int): void {
        if (index >= 0 && index < grid.count) {
            grid.model.trigger(index, "", null);
            open = false;
        }
    }

    mainItem: Item {
        id: page

        property real zoom: 1
        property bool waiting: false

        NumberAnimation {
            id: arrive
            target: page
            property: "zoom"
            to: 1
            duration: Kirigami.Units.longDuration * 1.6
            easing.type: Easing.OutCubic
        }

        anchors.fill: parent
        Kirigami.Theme.colorSet: Kirigami.Theme.Window
        Kirigami.Theme.inherit: false

        Rectangle {
            anchors.fill: parent
            color: Kirigami.Theme.backgroundColor
            opacity: 0.62
        }

        TapHandler {
            onTapped: root.open = false
        }

        // The search field: a glass pill in the middle.
        Rectangle {
            id: pill

            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.07)
            width: Math.min(parent.width - 80, 460)
            height: 48
            radius: height / 2
            scale: page.zoom
            color: Qt.alpha(Kirigami.Theme.textColor, 0.10)
            border.width: 1
            border.color: Qt.alpha(Kirigami.Theme.textColor, field.text !== "" ? 0.34 : 0.20)

            TapHandler {
                onTapped: field.forceActiveFocus()
            }

            Kirigami.Icon {
                id: glass
                anchors.verticalCenter: parent.verticalCenter
                x: 18
                width: 20
                height: 20
                source: "search-symbolic"
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: 0.75
            }

            TextInput {
                id: field

                anchors.left: glass.right
                anchors.leftMargin: 12
                anchors.right: clear.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                focus: true
                color: Kirigami.Theme.textColor
                selectionColor: Kirigami.Theme.highlightColor
                selectedTextColor: Kirigami.Theme.highlightedTextColor
                font.pixelSize: 18
                Accessible.name: placeholder.text
                Accessible.searchEdit: true

                Text {
                    id: placeholder
                    visible: field.text === "" && field.preeditText === ""
                    text: i18nd("plasma_applet_org.kde.plasma.kickoff", "Search…")
                    color: Kirigami.Theme.textColor
                    opacity: 0.5
                    font: field.font
                }

                // The field keeps the keyboard, the arrow keys move through the apps.
                Keys.onPressed: event => {
                    const row = grid.columns;
                    const now = grid.currentIndex;
                    let next = now;
                    switch (event.key) {
                    case Qt.Key_Down:
                        next = now < 0 ? 0 : now + row;
                        break;
                    case Qt.Key_Up:
                        next = now - row;
                        break;
                    case Qt.Key_Tab:
                        next = now + 1;
                        break;
                    case Qt.Key_Backtab:
                        next = now - 1;
                        break;
                    case Qt.Key_PageDown:
                        next = Math.min(grid.count - 1, Math.max(0, now) + row * 4);
                        break;
                    case Qt.Key_PageUp:
                        next = Math.max(0, now - row * 4);
                        break;
                    case Qt.Key_Left:
                    case Qt.Key_Right:
                        if (now < 0) {
                            return; // moves the cursor in the text
                        }
                        next = now + (event.key === Qt.Key_Right ? 1 : -1);
                        break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        root.launch(Math.max(0, now));
                        event.accepted = true;
                        return;
                    default:
                        return;
                    }
                    if (next >= 0 && next < grid.count) {
                        grid.currentIndex = next;
                    }
                    event.accepted = true;
                }
            }

            Rectangle {
                id: clear
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text !== ""
                width: 22
                height: 22
                radius: 11
                color: Qt.alpha(Kirigami.Theme.textColor, clearHover.hovered ? 0.30 : 0.18)

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    roundToIconSize: false
                    source: "window-close-symbolic"
                    isMask: true
                    color: Kirigami.Theme.textColor
                }
                HoverHandler {
                    id: clearHover
                }
                TapHandler {
                    onTapped: field.clear()
                }
            }
        }

        // Shows whole rows only. What scrolls past the edges fades out.
        Item {
            id: view

            readonly property int fade: Math.round(grid.iconSize * 0.2)
            readonly property real room: page.height * 0.96 - y - 2 * fade
            readonly property int rows: Math.max(1, Math.floor(room / (grid.iconSize * 1.95)))

            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(pill.y + pill.height + page.height * 0.045) - fade
            width: grid.width
            height: rows * grid.cellHeight + 2 * fade
            scale: page.zoom

            layer.enabled: grid.contentHeight > grid.height
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: edges
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }

            GridView {
                id: grid

                readonly property int columns: Math.max(1, Math.floor(width / cellWidth))
                readonly property int iconSize: page.height < 900 ? 64 : 80

                anchors.horizontalCenter: parent.horizontalCenter
                y: view.fade
                height: parent.height - 2 * view.fade
                width: Math.max(1, Math.min(9, Math.floor(page.width * 0.86 / cellWidth))) * cellWidth
                cellWidth: Math.round(iconSize * 2.05)
                cellHeight: Math.floor(Math.max(iconSize * 1.95, Math.min(iconSize * 2.4, view.room / view.rows)))
                displayMarginBeginning: view.fade
                displayMarginEnd: view.fade
                snapMode: GridView.SnapToRow

                model: root.results ?? (root.query === "" ? root.apps : null)
                cacheBuffer: Math.max(0, height)
                reuseItems: true
                boundsBehavior: Flickable.StopAtBounds
                currentIndex: -1
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 0
                keyNavigationEnabled: false
                onModelChanged: currentIndex = root.query === "" ? -1 : 0
                onCountChanged: {
                    if (root.query !== "" && currentIndex < 0 && count > 0) {
                        currentIndex = 0; // Return opens the best match
                    }
                }

                Kirigami.WheelHandler {
                    target: grid
                    verticalStepSize: grid.cellHeight / 3 // a notch is three steps
                }
                // A touchpad can stop anywhere: go on to the nearest row.
                onContentYChanged: rest.restart()
                Timer {
                    id: rest
                    interval: 180
                    onTriggered: {
                        const row = Math.round((grid.contentY - grid.originY) / grid.cellHeight);
                        const end = grid.originY + Math.max(0, grid.contentHeight - grid.height);
                        const to = Math.min(end, grid.originY + row * grid.cellHeight);
                        if (!grid.moving && Math.abs(to - grid.contentY) > 0.5) {
                            settle.to = to;
                            settle.restart();
                        }
                    }
                }
                NumberAnimation {
                    id: settle
                    target: grid
                    property: "contentY"
                    duration: Kirigami.Units.longDuration
                    easing.type: Easing.OutCubic
                }

                delegate: Item {
                    id: app

                    required property int index
                    required property var model

                    width: grid.cellWidth
                    height: grid.cellHeight

                    Accessible.role: Accessible.Button
                    Accessible.name: model.display

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 18
                        color: Kirigami.Theme.textColor
                        opacity: app.GridView.isCurrentItem ? 0.16 : hover.hovered ? 0.09 : 0
                    }

                    Kirigami.Icon {
                        id: icon
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round(grid.iconSize * 0.22)
                        width: grid.iconSize
                        height: width
                        roundToIconSize: false
                        animated: false
                        source: app.model.decoration
                        scale: tap.pressed ? 0.92 : 1
                    }

                    Text {
                        anchors.top: icon.bottom
                        anchors.topMargin: 8
                        x: 12
                        width: parent.width - 24
                        text: app.model.display
                        textFormat: Text.PlainText
                        color: Kirigami.Theme.textColor
                        font: Kirigami.Theme.defaultFont
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }

                    HoverHandler {
                        id: hover
                    }
                    TapHandler {
                        id: tap
                        onTapped: root.launch(app.index)
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: menu.show(app, app.index, app.model)
                    }
                }
            }
        }

        Rectangle {
            id: edges
            width: view.width
            height: view.height
            visible: false
            layer.enabled: view.layer.enabled
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: view.fade / view.height; color: "white" }
                GradientStop { position: 1 - view.fade / view.height; color: "white" }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        // Where in the list this is, when there is more than fits.
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: view.y + view.fade + (grid.height - height) * grid.visibleArea.yPosition / Math.max(0.001, 1 - grid.visibleArea.heightRatio)
            visible: grid.contentHeight > grid.height
            width: 5
            height: Math.max(40, grid.height * grid.visibleArea.heightRatio)
            radius: 2.5
            color: Kirigami.Theme.textColor
            opacity: 0.25
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: view.y + view.fade + 40
            visible: root.query !== "" && grid.count === 0 && !root.runner.querying
            text: i18nd("plasma_applet_org.kde.plasma.kickoff", "No matches")
            color: Kirigami.Theme.textColor
            opacity: 0.6
            font.pixelSize: 18
        }

        // What Plasma offers for an app: pin it, open one of its actions, and so on.
        PlasmaExtras.Menu {
            id: menu

            property var source: null
            property int row: -1
            readonly property bool shown: status !== PlasmaExtras.Menu.Closed
            property list<QtObject> entries

            function show(item: Item, index: int, model: var): void {
                clearMenuItems();
                entries.forEach(entry => entry.destroy());
                entries = [];
                source = grid.model;
                row = index;
                const actions = model.hasActionList ? model.actionList : [];
                for (const action of actions) {
                    const entry = entryType.createObject(menu, {
                        text: action.text ?? "",
                        icon: action.icon ?? "",
                        separator: action.type === "separator",
                        section: action.type === "title",
                        action: action,
                        // Submenus are left out, and what is not usable stays grey.
                        enabled: action.enabled ?? true
                    });
                    entries.push(entry);
                    addMenuItem(entry);
                }
                if (entries.length > 0) {
                    visualParent = item;
                    openRelative();
                }
            }

            placement: PlasmaExtras.Menu.BottomPosedLeftAlignedPopup
        }
        Component {
            id: entryType
            PlasmaExtras.MenuItem {
                property var action
                onClicked: {
                    if (menu.source.trigger(menu.row, action.actionId, action.actionArgument)) {
                        root.open = false;
                    }
                }
            }
        }
    }
}
