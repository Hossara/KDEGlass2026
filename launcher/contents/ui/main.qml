// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.private.kicker as Kicker

PlasmoidItem {
    id: root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    property var apps: null

    Plasmoid.icon: "start-here-kde-symbolic"
    preferredRepresentation: fullRepresentation

    // Plasma's own app list and search, the same ones its launchers use.
    Kicker.RootModel {
        id: rootModel
        autoPopulate: false
        appNameFormat: 0 // the name only
        flat: true
        sorted: true
        showSeparators: false
        appletInterface: root
        showAllApps: true
        showAllAppsCategorized: false
        showTopLevelItems: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        onRefreshed: {
            for (let i = 0; i < count; ++i) {
                const model = modelForRow(i);
                if (model?.description === "KICKER_ALL_MODEL") {
                    root.apps = model;
                    return;
                }
            }
        }
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        mergeResults: true
        runners: ["krunner_services", "krunner_systemsettings", "krunner_sessions", "krunner_powerdevil",
                  "calculator", "unitconverter"]
    }

    // Everything is ready before the first click, but does not slow down the login.
    Timer {
        interval: 2500
        running: true
        onTriggered: screen.prepare()
    }

    LauncherScreen {
        id: screen
        visualParent: root
        apps: root.apps
        runner: runnerModel
        function prepare(): void {
            if (!root.apps) {
                rootModel.refresh();
            }
        }
    }

    Connections {
        target: Plasmoid
        function onActivated(): void {
            screen.open = !screen.open;
        }
    }

    fullRepresentation: Kirigami.Icon {
        Layout.maximumWidth: root.vertical ? Infinity : height
        Layout.maximumHeight: root.vertical ? width : Infinity

        source: Plasmoid.icon
        roundToIconSize: false
        active: hover.hovered
        scale: tap.pressed ? 0.92 : 1

        Accessible.name: Plasmoid.title
        Accessible.role: Accessible.Button

        HoverHandler {
            id: hover
        }
        TapHandler {
            id: tap
            onTapped: screen.open = !screen.open
        }
    }
}
