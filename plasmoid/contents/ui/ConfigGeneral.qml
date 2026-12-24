// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    property alias cfg_zoom: zoom.value
    property alias cfg_onlyCurrentDesktop: onlyCurrentDesktop.checked

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: zoom
            Kirigami.FormData.label: i18n("Icon size under the pointer:")
            from: 100
            to: 200
            stepSize: 5
            textFromValue: value => i18n("%1%", value)
            valueFromText: text => parseInt(text)
        }
        QQC2.CheckBox {
            id: onlyCurrentDesktop
            Kirigami.FormData.label: i18n("Show:")
            text: i18n("Only windows from the current virtual desktop")
        }
    }
}
