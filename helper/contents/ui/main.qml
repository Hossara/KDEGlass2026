// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

/**
 * Has no looks of its own. It adjusts a few details of the panel it is in that
 * neither the theme nor Plasma's scripting can reach. Everything is looked up by
 * name and left alone when it is not there, so another Plasma version at worst
 * shows its normal panel.
 */
PlasmoidItem {
    id: root

    readonly property bool keepFloating: Plasmoid.configuration.keepFloating
    readonly property bool exactIcons: Plasmoid.configuration.exactIcons
    readonly property bool floatPopups: Plasmoid.configuration.floatPopups
    property var frame: null // the item that draws the panel
    property var watched: []
    property QtObject space: null

    preferredRepresentation: fullRepresentation
    fullRepresentation: Item {}
    Plasmoid.status: PlasmaCore.Types.HiddenStatus

    onParentChanged: Qt.callLater(start)
    onKeepFloatingChanged: {
        frame?.stateTriggersChanged(); // Plasma decides anew
        stayFloating();
    }
    // A script that adds this widget writes its settings a moment later.
    onExactIconsChanged: settle.restart()
    onFloatPopupsChanged: Qt.callLater(letPopupsFloat)
    Component.onCompleted: Qt.callLater(start)

    function start(): void {
        let item = root.parent;
        while (item && !("floatingnessTarget" in item)) {
            item = item.parent;
        }
        if (!item || item === frame) {
            return;
        }
        frame = item;
        stayFloating();
        letPopupsFloat();
        reserveSpace();
        tune();
    }

    // Not on every system, see install.sh.
    function reserveSpace(): void {
        const component = Qt.createComponent("DockSpace.qml");
        const panel = root.Window.window;
        if (!space && component.status === Component.Ready && panel && "visibilityMode" in panel) {
            space = component.createObject(root, {panel: panel, wanted: Qt.binding(() => root.keepFloating)});
        }
        component.destroy();
    }

    function letPopupsFloat(): void {
        const panel = root.Window.window;
        if (floatPopups && panel && "floatingApplets" in panel) {
            panel.floatingApplets = true;
            Plasmoid.configuration.floatPopups = false; // from now on it is the user's choice
        }
    }

    function stayFloating(): void {
        if (keepFloating && frame && frame.floating && frame.floatingnessTarget < 1) {
            frame.floatingnessTarget = 1;
        }
    }

    Connections {
        target: root.frame
        ignoreUnknownSignals: true
        function onFloatingnessTargetChanged(): void {
            root.stayFloating();
        }
    }

    // Shows how many windows an app has open, and the progress of its downloads.
    // Plasma has both, but as a small arrow and as a tint behind the icon.
    Component {
        id: marks

        Item {
            id: mark

            property var task: parent
            readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
            readonly property real iconSize: (vertical ? width : height) * 0.72

            // Which app this is. Still known when the task is being removed.
            property string appId
            property string url
            readonly property string currentAppId: task.model?.AppId ?? ""
            readonly property string currentUrl: String(task.model?.LauncherUrlWithoutIcon ?? "")
            onCurrentAppIdChanged: if (currentAppId !== "") appId = currentAppId
            onCurrentUrlChanged: if (currentUrl !== "") url = currentUrl

            objectName: "glass2026-marks"
            anchors.fill: parent

            WindowDots {
                anchors.fill: parent
                count: mark.task.model.IsGroupParent ? mark.task.childCount : mark.task.model.IsWindow ? 1 : 0
                active: mark.task.model.IsActive || false
                vertical: mark.vertical
                farSide: Plasmoid.location === PlasmaCore.Types.RightEdge
            }
            Item {
                anchors.centerIn: parent
                width: mark.iconSize
                height: width

                AppProgress {
                    visible: mark.task.smartLauncherItem?.progressVisible ?? false
                    percent: mark.task.smartLauncherItem?.progress ?? 0
                }
            }
        }
    }

    Component {
        id: motionType
        TaskMotion {
            vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        }
    }

    // App icons come and go smoothly. New ones are ready before they are drawn.
    function animateTasks(list: Item): void {
        const repeater = list.children.find(child => "itemAt" in child && "count" in child);
        if (repeater && frame && !root.children.some(child => child.objectName === "glass2026-motion" && child.list === list)) {
            repeater.itemAdded.connect((index, item) => adjust(item, 5)); // before the motion starts
            motionType.createObject(root, {list: list, repeater: repeater, frame: frame});
        }
    }

    // Widgets and tasks come and go, so look again when a list changes.
    function watch(item: var): void {
        if (watched.indexOf(item) < 0) {
            watched.push(item);
            item.childrenChanged.connect(() => settle?.restart());
        }
    }

    Timer {
        id: settle
        interval: 30
        onTriggered: root.tune()
    }

    function tune(): void {
        const container = root.parent;
        if (!container?.parent) {
            return;
        }
        watch(container.parent);
        // Plasma leaves 4 pixels at the ends of a thin menu bar, too few for a highlight.
        const area = container.parent.parent;
        if (Plasmoid.location === PlasmaCore.Types.TopEdge && !frame?.floating && "marginHighlightSvg" in area) {
            area.anchors.leftMargin = area.anchors.rightMargin = 10;
            // Room for the highlights of two widgets next to each other.
            container.parent.columnSpacing = 14;
        }
        for (const other of container.parent.children) {
            if (other !== container && other.applet) {
                adjust(other, 0);
            }
        }
    }

    function adjust(item: var, depth: int): void {
        if (exactIcons && item.roundToIconSize === true) {
            item.roundToIconSize = false;
        }
        if ("smartLauncherItem" in item && "childCount" in item && !item.inPopup) {
            if (!item.children.some(child => child.objectName === "glass2026-marks")) {
                marks.createObject(item);
            }
        }
        if (("stripeCount" in item && "animationsRunning" in item) || item.objectName === "glass2026-strip") {
            animateTasks(item);
        }
        // The row of tasks, and the outer items of a widget, which are filled later.
        if (depth < 5 || "stripeCount" in item) {
            watch(item);
        }
        // The highlight behind an open widget is as wide as its text: add some room.
        const highlight = item.objectName === "org.kde.desktop-CompactApplet" ? item.expandedFeedback : null;
        if (highlight && Plasmoid.formFactor !== PlasmaCore.Types.Vertical) {
            highlight.anchors.leftMargin = -6;
            highlight.anchors.rightMargin = -6;
        }
        for (const child of item.children) {
            adjust(child, depth + 1);
        }
    }
}
