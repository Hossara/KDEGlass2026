// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property real thickness: vertical ? width : height
    readonly property real zoom: Math.max(1, Plasmoid.configuration.zoom / 100)

    // Icons are laid out once at their resting size. Magnifying only changes
    // transforms, so moving the pointer never resizes the panel.
    readonly property real dotSpace: 6
    readonly property real largest: Math.max(16, thickness - 2 * dotSpace)
    readonly property real iconSize: Math.round(largest / zoom)
    readonly property real cell: iconSize + Plasmoid.configuration.spacing
    readonly property real reach: cell * 2.4
    readonly property real spread: 0.62 * (zoom - 1) * reach / 2
    readonly property real sidePadding: Math.ceil(spread + (largest - iconSize) / 4)

    // Pointer position along the dock, and how far the magnifier has opened.
    property real pointer: 0
    property bool hovered: false
    property real open: hovered && !menu.visible ? 1 : 0
    Behavior on open {
        NumberAnimation {
            duration: Kirigami.Units.longDuration
            easing.type: Easing.OutCubic
        }
    }

    preferredRepresentation: fullRepresentation
    Plasmoid.constraintHints: Plasmoid.CanFillArea

    // Knows the badge and progress an app has announced. Null where Plasma's
    // task manager cannot be used, and then there is just nothing to show.
    property Component statusType: null
    function appStatus(parent: Item): QtObject {
        if (!statusType) {
            // Once the library is loaded, the import only fails for not being a module.
            const status = Qt.createComponent("AppStatus.qml");
            const loaded = status.status === Component.Ready || status.errorString().indexOf("does not implement") >= 0;
            status.destroy();
            // Plasma remembers a module it has looked for in vain, or without having
            // seen its files, and would then show an empty task manager.
            const file = "qrc:/qt/qml/plasma/applet/org/kde/plasma/taskmanager/TaskList.qml";
            if (!loaded || Qt.createComponent(file).status !== Component.Ready) {
                return null;
            }
            statusType = Qt.createComponent("plasma.applet.org.kde.plasma.taskmanager", "SmartLauncherItem");
        }
        return statusType.status === Component.Ready ? statusType.createObject(parent) : null;
    }

    TaskManager.VirtualDesktopInfo {
        id: desktopInfo
    }
    TaskManager.ActivityInfo {
        id: activityInfo
    }

    TaskManager.TasksModel {
        id: tasksModel

        virtualDesktop: desktopInfo.currentDesktop
        activity: activityInfo.currentActivity
        filterByVirtualDesktop: Plasmoid.configuration.onlyCurrentDesktop
        filterByActivity: true
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        hideActivatedLaunchers: true

        onLauncherListChanged: Plasmoid.configuration.launchers = launcherList
        Component.onCompleted: launcherList = Plasmoid.configuration.launchers
    }

    // Switches between the windows of one app, newest first.
    function cycle(index: var): void {
        const count = tasksModel.rowCount(index);
        for (let i = 0; i < count; ++i) {
            const child = tasksModel.makeModelIndex(index.row, i);
            if (tasksModel.data(child, TaskManager.AbstractTasksModel.IsActive)) {
                tasksModel.requestActivate(tasksModel.makeModelIndex(index.row, (i + 1) % count));
                return;
            }
        }
        tasksModel.requestActivate(tasksModel.makeModelIndex(index.row, 0));
    }

    fullRepresentation: Item {
        id: strip

        // The helper widget lets icons come and go smoothly, see TaskMotion.qml
        // there. It keeps room for some more tasks while it does.
        property int held: 0
        readonly property int rows: 1
        readonly property int columns: 1
        readonly property real length: 2 * Math.round(Math.max(held, repeater.count) * root.cell / 2) + 2 * root.sidePadding
        objectName: "glass2026-strip"
        implicitWidth: root.vertical ? root.thickness : length
        implicitHeight: root.vertical ? length : root.thickness
        Layout.minimumWidth: root.vertical ? 0 : length
        Layout.maximumWidth: root.vertical ? Infinity : length
        Layout.minimumHeight: root.vertical ? length : 0
        Layout.maximumHeight: root.vertical ? length : Infinity

        HoverHandler {
            id: hover
            onHoveredChanged: root.hovered = hovered
            onPointChanged: {
                if (hovered) {
                    root.pointer = root.vertical ? point.position.y : point.position.x;
                }
            }
        }

        Repeater {
            id: repeater
            model: tasksModel
            delegate: PlasmaCore.ToolTipArea {
                id: task

                required property int index
                required property var model

                readonly property var modelIndex: tasksModel.makeModelIndex(index)
                readonly property bool running: model.IsWindow || model.IsGroupParent || false
                readonly property string url: String(model.LauncherUrlWithoutIcon ?? "")
                readonly property int windows: model.IsGroupParent ? model.ChildCount : running ? 1 : 0
                property QtObject status: null
                readonly property real centre: root.sidePadding + (index + 0.5) * root.cell
                // -1 .. 1 across the magnifier, 0 right under the pointer.
                readonly property real offset: Math.max(-1, Math.min(1, (centre - root.pointer) / root.reach))
                readonly property real lift: root.open * (0.5 + 0.5 * Math.cos(Math.PI * offset))
                // Integral of the curve above: neighbours make room for the big icon.
                readonly property real shift: root.open * root.spread * (offset + Math.sin(Math.PI * offset) / Math.PI)

                width: root.vertical ? root.thickness : root.cell
                height: root.vertical ? root.cell : root.thickness
                x: root.vertical ? 0 : root.sidePadding + index * root.cell
                y: root.vertical ? root.sidePadding + index * root.cell : 0
                z: lift

                transform: Translate {
                    x: root.vertical ? 0 : task.shift
                    y: root.vertical ? task.shift : 0
                }

                mainText: model.AppName || model.display || ""
                subText: windows > 1 ? i18np("%1 window", "%1 windows", windows)
                                     : running && model.display !== mainText ? (model.display ?? "") : ""

                // A dock that slides in under a resting pointer only gets this.
                onContainsMouseChanged: {
                    if (hover.hovered) {
                        return;
                    }
                    if (containsMouse) {
                        root.pointer = centre;
                    }
                    root.hovered = containsMouse;
                }

                Component.onCompleted: {
                    status = root.appStatus(task);
                    if (status) {
                        status.launcherUrl = Qt.binding(() => task.model.LauncherUrlWithoutIcon);
                    }
                }

                Accessible.role: Accessible.Button
                Accessible.name: mainText

                Kirigami.Icon {
                    id: icon
                    anchors.centerIn: parent
                    // Rendered at the largest size, so it stays sharp when magnified.
                    width: Math.round(root.largest)
                    height: width
                    scale: (1 + (root.zoom - 1) * task.lift) / root.zoom * (tap.pressed ? 0.92 : 1)
                    source: task.model.decoration
                    opacity: task.model.IsMinimized ? 0.72 : 1
                    animated: false

                    AppProgress {
                        visible: task.status?.progressVisible ?? false
                        percent: task.status?.progress ?? 0
                    }

                    // Unread messages and the like.
                    Rectangle {
                        visible: task.status?.countVisible ?? false
                        anchors.right: parent.right
                        width: Math.max(height, badge.implicitWidth + height * 0.5)
                        height: Math.round(parent.height * 0.36)
                        radius: height / 2
                        color: Kirigami.Theme.highlightColor

                        Text {
                            id: badge
                            readonly property int count: task.status?.count ?? 0
                            anchors.centerIn: parent
                            text: count > 999 ? "999+" : count
                            color: Kirigami.Theme.highlightedTextColor
                            font.pixelSize: Math.max(8, Math.round(parent.height * 0.68))
                        }
                    }

                    transform: Translate {
                        id: hop
                    }

                    SequentialAnimation {
                        running: task.model.IsStartup || task.model.IsDemandingAttention || false
                        loops: Animation.Infinite
                        onStopped: hop.y = 0
                        NumberAnimation {
                            target: hop
                            property: "y"
                            to: -root.dotSpace
                            duration: 260
                            easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: hop
                            property: "y"
                            to: 0
                            duration: 260
                            easing.type: Easing.InQuad
                        }
                        PauseAnimation {
                            duration: 160
                        }
                    }
                }

                WindowDots {
                    anchors.fill: parent
                    count: task.windows
                    active: task.model.IsActive || false
                    vertical: root.vertical
                    farSide: Plasmoid.location === PlasmaCore.Types.RightEdge
                }

                TapHandler {
                    id: tap
                    acceptedButtons: Qt.LeftButton
                    onTapped: {
                        if (task.model.IsGroupParent) {
                            root.cycle(task.modelIndex);
                        } else if (task.model.IsActive && task.model.IsMinimizable) {
                            tasksModel.requestToggleMinimized(task.modelIndex);
                        } else {
                            tasksModel.requestActivate(task.modelIndex);
                        }
                    }
                }
                TapHandler {
                    acceptedButtons: Qt.MiddleButton
                    onTapped: tasksModel.requestNewInstance(task.modelIndex)
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    gesturePolicy: TapHandler.WithinBounds
                    onTapped: menu.show(task)
                }
            }
        }
    }

    PlasmaExtras.Menu {
        id: menu

        property var modelIndex
        property url launcher
        property bool pinned
        property bool running
        readonly property bool visible: status === PlasmaExtras.Menu.Open

        function show(task: Item): void {
            modelIndex = task.modelIndex;
            launcher = task.model.LauncherUrlWithoutIcon;
            pinned = tasksModel.launcherPosition(launcher) !== -1;
            running = task.running;
            visualParent = task;
            openRelative();
        }

        placement: {
            switch (Plasmoid.location) {
            case PlasmaCore.Types.LeftEdge:
                return PlasmaExtras.Menu.RightPosedTopAlignedPopup;
            case PlasmaCore.Types.RightEdge:
                return PlasmaExtras.Menu.LeftPosedTopAlignedPopup;
            case PlasmaCore.Types.TopEdge:
                return PlasmaExtras.Menu.BottomPosedLeftAlignedPopup;
            default:
                return PlasmaExtras.Menu.TopPosedLeftAlignedPopup;
            }
        }

        PlasmaExtras.MenuItem {
            text: menu.running ? i18n("Open New Window") : i18n("Open")
            icon: "window-new"
            onClicked: tasksModel.requestNewInstance(menu.modelIndex)
        }
        PlasmaExtras.MenuItem {
            text: menu.pinned ? i18n("Remove from Dock") : i18n("Keep in Dock")
            icon: menu.pinned ? "window-unpin" : "window-pin"
            onClicked: {
                if (menu.pinned) {
                    tasksModel.requestRemoveLauncher(menu.launcher);
                } else {
                    tasksModel.requestAddLauncher(menu.launcher);
                }
            }
        }
        PlasmaExtras.MenuItem {
            separator: true
            visible: menu.running
        }
        PlasmaExtras.MenuItem {
            visible: menu.running
            text: i18n("Close")
            icon: "window-close"
            onClicked: tasksModel.requestClose(menu.modelIndex)
        }
    }
}
