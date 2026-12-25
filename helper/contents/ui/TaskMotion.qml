// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

/**
 * Lets app icons grow into the dock and shrink out of it. Plasma's row of tasks
 * adds and removes them at once. While one moves, its place in the row is made
 * smaller with negative margins, and a removed one leaves a gap that closes.
 */
Item {
    id: root

    required property Item list // Plasma's row of tasks
    required property Item repeater
    required property bool vertical

    property bool armed: false
    property var moves: []
    property var row: [0, 0] // how many tasks its length is for, and what is added to that
    property bool changing: false // all of a change is applied in one step
    readonly property int duration: Kirigami.Units.longDuration * 1.3

    objectName: "glass2026-motion"
    onListChanged: if (!list) destroy() // the task manager was removed
    visible: false

    // Nothing moves while the panel is being built.
    Timer {
        interval: 3000
        running: true
        onTriggered: {
            root.apply();
            root.armed = true;
        }
    }

    // Plasma makes the row longer at once when a task is added. The panel would
    // move to its new place before the motion starts, so the length is set here.
    readonly property real cell: {
        const first = repeater?.count > 0 ? repeater.itemAt(0) : null;
        const size = first ? (vertical ? first.Layout.maximumHeight : first.Layout.maximumWidth) : 0;
        return isFinite(size) ? size : 0;
    }
    readonly property bool singleRow: (vertical ? list?.columns : list?.rows) === 1
    Binding {
        target: root.list?.Layout ?? null
        property: root.vertical ? "maximumHeight" : "maximumWidth"
        value: Math.round(root.row[0] * root.cell) + root.row[1]
        when: root.armed && root.singleRow && root.cell > 0 && root.row[0] > 0
        restoreMode: Binding.RestoreBinding
    }

    Connections {
        target: root.repeater
        function onItemAdded(index: int, item: Item): void {
            root.changing = true;
            root.added(index, item);
            root.changing = false;
            root.apply();
        }
        function onItemRemoved(index: int, item: Item): void {
            root.changing = true;
            root.removed(index, item);
            root.changing = false;
            root.apply();
        }
    }

    // A pinned app that starts is a new task in place of the old one, and so is
    // the window of an app that was starting. The new one goes on where the old was.
    function markOf(item: Item): var {
        return item.children.find(child => child.objectName === "glass2026-marks") ?? null;
    }
    function sameApp(move: var, item: Item, index: int): bool {
        // "The default file manager" and Dolphin have different names, but the
        // one takes the place of the other in the same moment.
        const neighbours = [index - 1, index, index + 1].map(i => repeater.itemAt(i));
        if (Date.now() - move.began < 60 && neighbours.includes(move.item)) {
            return true;
        }
        const mark = markOf(item);
        return !!mark && ((move.appId !== "" && move.appId === mark.appId) || (move.url !== "" && move.url === mark.url));
    }

    function possible(): bool {
        return armed && singleRow && duration > 1 && moves.length < 4;
    }

    function added(index: int, item: Item): void {
        const old = moves.find(move => move.gap && sameApp(move, item, index));
        const amount = old ? old.amount : 0;
        old?.finish();
        if (amount > 0.98 || !possible()) {
            return;
        }
        const size = vertical ? item.Layout.maximumHeight : item.Layout.maximumWidth;
        if (isFinite(size) && size > 0) {
            begin(item, item, size, amount, false, false);
        }
    }

    function removed(index: int, item: Item): void {
        const amount = moves.find(move => move.item === item && !move.gap)?.amount ?? 1;
        for (const move of moves.filter(move => move.item === item)) {
            move.finish();
        }
        const fresh = moves.find(move => !move.gap && sameApp(move, item, index));
        if (fresh) {
            if (amount > 0.98) {
                fresh.finish();
            } else {
                fresh.goOn(amount);
            }
            return;
        }
        if (amount < 0.02 || !possible()) {
            return;
        }
        const next = [repeater.itemAt(index), repeater.itemAt(index + 1)].find(other => other && other !== item);
        const neighbour = next ?? repeater.itemAt(index - 1);
        if (neighbour) {
            begin(neighbour, item, vertical ? item.height : item.width, amount, true, !next);
        }
    }

    function iconOf(item: Item): Item {
        if ("roundToIconSize" in item) {
            return item;
        }
        for (const child of item.children) {
            const icon = iconOf(child);
            if (icon) {
                return icon;
            }
        }
        return null;
    }

    function begin(item: Item, app: Item, size: real, amount: real, gap: bool, after: bool): void {
        const mark = markOf(app);
        const move = moveType.createObject(root, {
            item: item,
            size: size,
            amount: amount,
            gap: gap,
            after: after,
            appId: mark?.appId ?? "",
            url: mark?.url ?? ""
        });
        if (gap) {
            const icon = iconOf(app);
            if (icon) {
                move.ghost = ghostType.createObject(item, {source: icon.source, size: Math.min(icon.width, icon.height), move: move});
            }
        }
        moves = moves.concat([move]);
        apply();
        move.start();
    }

    // Sets the margins of all tasks for the current moment.
    function apply(): void {
        if (changing) {
            return;
        }
        const margins = new Map();
        let sum = 0;
        for (const move of moves) {
            if (!move.item) {
                continue;
            }
            const space = margins.get(move.item) ?? [0, 0];
            // An even number of pixels keeps a centred dock from trembling.
            const shown = 2 * Math.round(move.size * move.amount / 2);
            if (move.gap) {
                space[move.after ? 1 : 0] += shown;
                sum += shown;
            } else {
                const cut = move.size - shown;
                space[0] -= cut / 2;
                space[1] -= cut / 2;
                sum -= cut;
                move.item.scale = 0.3 + 0.7 * move.amount;
                move.item.opacity = move.amount;
            }
            margins.set(move.item, space);
        }
        for (let i = 0; i < repeater.count; ++i) {
            const task = repeater.itemAt(i);
            if (!task) {
                continue;
            }
            const [before, behind] = margins.get(task) ?? [0, 0];
            if (vertical) {
                task.Layout.topMargin = before;
                task.Layout.bottomMargin = behind;
            } else {
                task.Layout.leftMargin = before;
                task.Layout.rightMargin = behind;
            }
            // Plasma would let every task chase its place on its own.
            if (moves.length > 0) {
                task.completed = false;
            } else if (!task.completed) {
                // -1 is Plasma's own value for a task that has no place yet.
                task.oldX = task.width > 0 ? task.x : -1;
                task.oldY = task.width > 0 ? task.y : -1;
                task.completed = true;
            }
        }
        row = [repeater.count, sum];
    }

    function finished(move: var): void {
        if (move.item && !move.gap) {
            move.item.scale = 1;
            move.item.opacity = 1;
        }
        move.ghost?.destroy();
        moves = moves.filter(other => other !== move);
        apply();
        move.destroy();
    }

    Component {
        id: moveType

        QtObject {
            id: move

            required property Item item
            required property real size
            required property bool gap
            required property bool after
            required property string appId
            required property string url
            readonly property real began: Date.now()
            property Item ghost: null
            property bool done: false
            required property real amount

            onAmountChanged: root.apply()

            function start(): void {
                animation.start();
            }
            function goOn(from: real): void {
                animation.stop();
                amount = from;
                animation.start();
            }
            function finish(): void {
                if (!done) {
                    done = true;
                    animation.stop();
                    root.finished(move);
                }
            }

            readonly property NumberAnimation animation: NumberAnimation {
                target: move
                property: "amount"
                to: move.gap ? 0 : 1
                duration: root.duration
                easing.type: Easing.InOutSine
                onFinished: move.finish()
            }
        }
    }

    // The icon of an app that is gone, in the middle of its closing gap.
    Component {
        id: ghostType

        Kirigami.Icon {
            required property var move
            required property real size
            readonly property real middle: (move.after ? 1 : -1) * move.size * move.amount / 2

            x: root.vertical ? (parent.width - width) / 2 : (move.after ? parent.width : 0) + middle - width / 2
            y: root.vertical ? (move.after ? parent.height : 0) + middle - height / 2 : (parent.height - height) / 2
            width: size
            height: size
            roundToIconSize: false
            animated: false
            scale: 0.3 + 0.7 * move.amount
            opacity: move.amount
        }
    }
}
