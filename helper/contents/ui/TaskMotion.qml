// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

/**
 * Lets app icons grow into the dock and shrink out of it.
 *
 * A new size for the panel's window takes KWin, Plasma and every desktop some
 * work, too much to do it for each frame. So the window changes once: before
 * the motion when the dock gets longer, after it when it gets shorter. In
 * between everything keeps an absolute place, whatever the layouts do, and is
 * moved there with transforms, which cost next to nothing.
 *
 * Places are measured from the point of the window that stays where it is on
 * the screen, which is the middle for a centred dock.
 */
Item {
    id: root

    required property Item list // the row of tasks
    required property Item repeater
    required property Item frame // the panel's outermost item
    required property bool vertical

    readonly property int duration: Kirigami.Units.longDuration * 1.4
    property bool armed: false
    property bool active: false
    property var base: null // how things were before the first change
    property int held: 0 // how many tasks the window has room for
    property real progress: 0
    property string waiting // for the window to "grow" or "shrink", or the layouts to "settle"
    property bool moves: false // still has to start
    property var puffs: [] // icons that grow or shrink
    property var fresh: [] // tasks without a place so far
    property var births: new Map() // when tasks came, and whether they were just starting

    objectName: "glass2026-motion"
    visible: false
    onListChanged: if (!list) destroy() // the task manager was removed

    readonly property real space: (vertical ? frame?.height : frame?.width) ?? 0
    readonly property real anchor: (base?.fixed ?? 0.5) * space
    readonly property bool singleRow: (vertical ? list?.columns : list?.rows) === 1

    // Nothing moves while the panel is being built.
    Timer {
        interval: 3000
        running: true
        onTriggered: root.armed = true
    }

    // ------------------------------------------------------------ measuring

    // Where the layouts have put an item, without transforms.
    function layoutPlace(item: Item): real {
        let sum = 0;
        for (let at = item; at && at !== frame; at = at.parent) {
            sum += vertical ? at.y : at.x;
        }
        return sum;
    }
    function sizeOf(item: Item): real {
        return vertical ? item.height : item.width;
    }
    function background(): Item {
        // The other backgrounds fill the one with the real size.
        for (const child of frame?.children ?? []) {
            const target = child.anchors.fill;
            if (target && target.parent === frame && "imagePath" in target) {
                return target;
            }
        }
        return null;
    }

    function measure(count: int, except: Item, oldIndex: var): var {
        const tasks = [];
        for (let i = 0; i < repeater.count; ++i) {
            const task = repeater.itemAt(i);
            if (task && task !== except) {
                tasks.push({item: task, index: oldIndex(i)});
            }
        }
        const cell = tasks.length > 0 ? taskSizeOf(tasks[0].item) : 0;
        // Not when there is too little space and the icons are smaller than they want to be.
        if (cell <= 0 || !singleRow || Math.abs(sizeOf(tasks[0].item) - cell) > 1.5) {
            return null;
        }
        let widget = list;
        while (widget && !widget.applet) { // the item that holds a widget in the panel
            widget = widget.parent;
        }
        const back = background();
        if (!widget || !back) {
            return null;
        }
        const layout = frame.containment?.Layout;
        const grows = !(vertical ? layout?.fillHeight : layout?.fillWidth);
        const side = frame.Window.window?.alignment ?? Qt.AlignCenter;
        const fixed = !grows || side & (Qt.AlignLeft | Qt.AlignTop) ? 0 : side & (Qt.AlignRight | Qt.AlignBottom) ? 1 : 0.5;
        const from = fixed * space;
        const own = layoutPlace(widget);
        const pitch = sizeOf(tasks[0].item); // a full taskbar squeezes them a little
        // The magnifying dock has already moved its icons to their new places.
        const moved = "held" in list;
        const first = layoutPlace(tasks[0].item) - from - (moved ? tasks[0].item.index : tasks[0].index) * pitch;
        const others = widget.parent.children.filter(item => item !== widget && item.visible && sizeOf(item) > 0)
            .map(item => ({item: item, place: layoutPlace(item) - from, after: layoutPlace(item) > own,
                           flexible: vertical ? item.Layout.fillHeight : item.Layout.fillWidth}));
        // How much of a new length goes to the start, and what moves along.
        let share = fixed;
        if (!grows) {
            const before = others.some(other => other.flexible && !other.after);
            const after = others.some(other => other.flexible && other.after);
            share = before ? (after ? 0.5 : 1) : 0;
            for (const other of others) {
                const between = item => other.after ? item.after && item.place <= other.place
                                                    : !item.after && item.place >= other.place;
                other.still = others.some(item => item.flexible && between(item));
            }
        }
        return {
            share: share, count: count, cell: cell, pitch: pitch, first: first, grows: grows, fixed: fixed,
            tasks: tasks.map(({item, index}) => ({item: item, place: moved ? first + index * pitch : layoutPlace(item) - from})),
            others: others,
            back: back, backPlace: (vertical ? back.y : back.x) - from, backSize: sizeOf(back),
            space: space
        };
    }

    // ------------------------------------------------------------ places

    // Moves one item to its absolute place.
    Component {
        id: shiftType

        Translate {
            id: shift
            required property Item item
            property bool used: false
            property real from: 0
            property real to: 0
            readonly property real shown: from + (to - from) * root.progress
            readonly property real layoutPlace: root.active && used ? root.layoutPlace(item) : 0
            readonly property real offset: root.active && used ? shown + root.anchor - layoutPlace : 0
            x: root.vertical ? 0 : offset
            y: root.vertical ? offset : 0
        }
    }
    property var shifts: new Map()
    function shiftOf(item: Item): var {
        let shift = shifts.get(item);
        if (!shift) {
            shift = shiftType.createObject(item, {item: item});
            item.transform.push(shift);
            shifts.set(item, shift);
            item.Component.destruction.connect(() => root?.shifts.delete(item));
        }
        return shift;
    }
    function put(item: Item, place: real): void {
        const shift = shiftOf(item);
        shift.from = shift.to = place;
        shift.used = true;
    }

    property real backFrom: 0
    property real backTo: 0
    property real sizeFrom: 0
    property real sizeTo: 0
    readonly property bool backMoves: active && (base?.grows ?? false)
    readonly property int backStart: Math.round(backFrom + (backTo - backFrom) * progress + anchor)
    readonly property int backEnd: Math.round(backFrom + sizeFrom + (backTo + sizeTo - backFrom - sizeFrom) * progress + anchor)
    Binding {
        target: root.base?.back ?? null
        property: root.vertical ? "y" : "x"
        value: root.backStart
        when: root.backMoves
        restoreMode: Binding.RestoreBinding
    }
    Binding {
        target: root.base?.back ?? null
        property: root.vertical ? "height" : "width"
        value: root.backEnd - root.backStart
        when: root.backMoves
        restoreMode: Binding.RestoreBinding
    }

    // KWin gets the area to blur up to a frame before the picture that goes with
    // it. When the background grows, it is drawn as large as it will be by then,
    // or the blur would shine out at its ends.
    FrameAnimation {
        id: clock
        running: slide.running && root.sizeTo > root.sizeFrom
    }
    readonly property real lead: clock.running
        ? Math.min(0.2, 1 - progress, 2 * Math.sqrt(Math.max(0, 1 - progress)) * Math.max(clock.frameTime * 1000, 16) / duration) : 0
    Scale {
        id: ahead
        readonly property real startMoves: Math.max(0, root.backFrom - root.backTo) * root.lead
        readonly property real endMoves: Math.max(0, root.backTo + root.sizeTo - root.backFrom - root.sizeFrom) * root.lead
        readonly property real length: Math.max(1, root.backEnd - root.backStart)
        readonly property real factor: root.backMoves ? (length + startMoves + endMoves) / length : 1
        readonly property real middle: startMoves + endMoves > 0 ? length * startMoves / (startMoves + endMoves) : 0
        xScale: root.vertical ? 1 : factor
        yScale: root.vertical ? factor : 1
        origin.x: root.vertical ? 0 : middle
        origin.y: root.vertical ? middle : 0
    }
    Component.onCompleted: background()?.transform.push(ahead)

    // Plasma tells KWin what to blur when the background changes its size, but
    // not when it only moves.
    Connections {
        target: root.background()
        function onXChanged(): void {
            root.frame.panelMaskChanged();
        }
        function onYChanged(): void {
            root.frame.panelMaskChanged();
        }
    }

    // The length of the row decides the length of the panel. Plasma's own value
    // is off for a moment whenever a task comes or goes, so it is always set here.
    readonly property real taskSize: {
        const first = repeater?.count > 0 ? repeater.itemAt(0) : null;
        return first ? taskSizeOf(first) : 0;
    }
    function taskSizeOf(task: Item): real {
        const most = vertical ? task.Layout.maximumHeight : task.Layout.maximumWidth;
        return isFinite(most) && most > 0 ? most : sizeOf(task);
    }
    Binding {
        target: root.list && !("held" in root.list) ? root.list.Layout : null
        property: root.vertical ? "maximumHeight" : "maximumWidth"
        value: Math.round(root.active ? root.held * root.base.cell : (root.repeater?.count ?? 0) * root.taskSize)
        when: root.armed && root.singleRow && (root.active || root.taskSize > 0)
        restoreMode: Binding.RestoreBinding
    }
    // A new task comes before the window has grown. Without its full length the
    // row would squeeze all icons until then, and they would twitch.
    Binding {
        target: root.list && !("held" in root.list) ? root.list : null
        property: root.vertical ? "height" : "width"
        value: Math.round(Math.max(root.held, root.repeater?.count ?? 0) * (root.base?.cell ?? 0))
        when: root.active && (root.base?.grows ?? false)
        restoreMode: Binding.RestoreBinding
    }
    Binding {
        target: root.list && "held" in root.list ? root.list : null
        property: "held"
        value: root.held
        when: root.active
        restoreMode: Binding.RestoreBindingOrValue
    }

    // ------------------------------------------------------------ changes

    Connections {
        target: root.repeater
        function onItemAdded(index: int, item: Item): void {
            root.births.set(item, {time: Date.now(), starting: root.isStarting(item)});
            if (root.prepare(root.repeater.count - 1, item, i => i > index ? i - 1 : i)) {
                root.added(index, item);
            }
        }
        function onItemRemoved(index: int, item: Item): void {
            if (root.prepare(root.repeater.count + 1, null, i => i >= index ? i + 1 : i)) {
                root.removed(index, item);
            }
            root.births.delete(item);
        }
    }

    // Keeps everything where it is. The layouts have not reacted yet.
    function prepare(count: int, except: Item, oldIndex: var): bool {
        if (!armed || duration <= 1 || !frame.Window.window?.visible) {
            return false;
        }
        if (!active) {
            base = measure(count, except, oldIndex);
            if (!base) {
                return false;
            }
            held = count;
            progress = 0;
            for (const {item, place} of base.tasks.concat(base.others)) {
                put(item, place);
            }
            backFrom = backTo = base.backPlace;
            sizeFrom = sizeTo = base.backSize;
            active = true;
        }
        holdStill();
        Qt.callLater(retarget);
        return true;
    }

    // Else Plasma lets every task chase its place on its own.
    function holdStill(): void {
        for (let i = 0; i < repeater.count; ++i) {
            const task = repeater.itemAt(i);
            if (task && "completed" in task) {
                task.completed = false;
            }
        }
    }

    // Where everything belongs with the tasks there are now.
    function retarget(): void {
        if (!active || !list) {
            return;
        }
        const kept = puffs.filter(puff => puff.kept).sort((a, b) => a.index - b.index);
        const count = repeater.count + kept.length;
        const more = (count - base.count) * base.pitch;
        // Plasma makes the icons smaller or adds a row when there is no space.
        const limit = vertical ? frame.Screen.height : frame.Screen.width;
        if (count === 0 || !singleRow || (base.grows && base.space + more > limit)) {
            finish();
            return;
        }
        holdStill();
        const begin = base.first - base.share * more;
        const goals = [];
        for (let slot = 0, i = 0; slot < count; ++slot) {
            const place = begin + slot * base.pitch;
            if (kept.length > 0 && (kept[0].index <= slot || i >= repeater.count)) {
                goals.push([kept.shift(), place + base.pitch / 2]);
                continue;
            }
            const task = repeater.itemAt(i++);
            if (task) {
                goals.push([shiftOf(task), place]);
                if (fresh.includes(task)) {
                    put(task, place);
                }
            }
        }
        fresh = [];
        for (const {item, place, after, still} of base.others) {
            if (item) {
                goals.push([shiftOf(item), still ? place : place + ((after ? 1 : 0) - base.share) * more]);
            }
        }
        const same = goals.every(([shift, place]) => shift.used && Math.abs(shift.to - place) < 0.5)
            && Math.abs(sizeTo - base.backSize - more) < 0.5;
        if (same) {
            // One task took the place of another.
            if (waiting === "" || waiting === "settle") {
                start();
            }
            return;
        }
        // From here on, wherever things are at the moment.
        const now = progress;
        slide.stop();
        for (const [shift, place] of goals) {
            shift.from = shift.from + (shift.to - shift.from) * now;
            shift.to = place;
        }
        const back = backFrom + (backTo - backFrom) * now;
        const size = sizeFrom + (sizeTo - sizeFrom) * now;
        backFrom = back;
        sizeFrom = size;
        backTo = base.backPlace - base.fixed * more;
        sizeTo = base.backSize + more;
        progress = 0;
        moves = true;
        if (count > held) {
            held = count;
            waiting = base.grows ? "grow" : "";
        } else if (waiting !== "grow") {
            waiting = "";
        }
        if (waiting === "") {
            start();
        } else {
            patience.restart();
        }
    }

    function start(): void {
        waiting = "";
        if (moves) {
            moves = false;
            slide.restart();
        }
        for (const puff of puffs) {
            puff.start();
        }
        check();
    }

    NumberAnimation {
        id: slide
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.duration
        // A new app shows at once and comes to rest softly.
        easing.type: root.sizeTo > root.sizeFrom ? Easing.OutQuad : Easing.InOutSine
        onFinished: root.check()
    }

    // Is all done?
    function check(): void {
        if (!active || waiting !== "" || slide.running || puffs.length > 0) {
            return;
        }
        if (base.grows && held !== repeater.count) {
            held = repeater.count;
            waiting = "shrink";
            patience.restart();
        } else {
            waiting = "settle";
            settled.restart();
        }
    }

    onSpaceChanged: {
        if (waiting === "grow") {
            Qt.callLater(start);
        } else if (waiting === "shrink") {
            settled.restart();
        }
    }
    Timer { // if the window keeps its size for some reason
        id: patience
        interval: 200
        onTriggered: {
            if (root.waiting === "grow") {
                root.start();
            } else if (root.waiting === "shrink") {
                root.finish();
            }
        }
    }
    Timer { // the layouts need a moment for the new size
        id: settled
        interval: 50
        onTriggered: if (root.waiting === "shrink" || root.waiting === "settle") root.finish()
    }

    function finish(): void {
        waiting = "";
        slide.stop();
        for (const puff of puffs.slice()) {
            puff.end();
        }
        moves = false;
        fresh = [];
        active = false;
        for (const shift of shifts.values()) {
            shift.used = false;
        }
        for (let i = 0; i < (repeater?.count ?? 0); ++i) {
            const task = repeater.itemAt(i);
            if (task && "oldX" in task) {
                // -1 is Plasma's own value for a task that has no place yet.
                task.oldX = task.width > 0 ? task.x : -1;
                task.oldY = task.width > 0 ? task.y : -1;
                task.completed = true;
            }
        }
        base = null;
    }

    // ------------------------------------------------------------ icons

    function nameOf(item: Item): var {
        const mark = item.children.find(child => child.objectName === "glass2026-marks");
        return {appId: mark?.appId ?? "", url: mark?.url ?? item.url ?? ""};
    }

    // A pinned app that starts is a new task in place of the old one, and so is
    // the window of an app that was starting. The default file manager even has
    // another name than Dolphin, so the same place in the same moment counts too.
    function samePuff(gap: bool, name: var, index: int, starting: bool): var {
        const all = puffs.filter(puff => puff.gap === gap);
        return all.find(puff => (name.appId !== "" && puff.name.appId === name.appId)
                || (name.url !== "" && puff.name.url === name.url))
            ?? all.find(puff => Math.abs(puff.index - index) < 2
                && (Date.now() - puff.began < 60 || (puff.kept && !starting)));
    }

    function isStarting(item: Item): bool {
        return item.model?.IsStartup ?? false;
    }

    // Many apps end their start some time before they show a window, and some
    // replace their first window. The dock would close the gap and open it again,
    // so the icon keeps its place for a while. In ms, 0 for an app that is closed.
    function patienceFor(item: Item): int {
        const birth = births.get(item);
        return !birth ? 0 : birth.starting ? 2000 : Date.now() - birth.time < 1000 ? 700 : 0;
    }

    function added(index: int, item: Item): void {
        const name = nameOf(item);
        const old = samePuff(true, name, index, isStarting(item));
        const amount = old?.amount ?? 0;
        if (old) {
            put(item, old.shown - base.pitch / 2);
            old.end();
        } else {
            put(item, base.first + index * base.pitch);
        }
        fresh = fresh.concat([item]);
        // Kept even when it is complete, to know what to do if the old one goes only now.
        puffs = puffs.concat([puffType.createObject(root, {
            item: item, gap: false, amount: amount, index: index, name: name
        })]);
    }

    function removed(index: int, item: Item): void {
        if (!shiftOf(item).used) {
            put(item, base.first + index * base.pitch);
        }
        const own = puffs.find(puff => puff.item === item);
        const amount = own?.amount ?? 1;
        own?.end();
        const name = nameOf(item);
        const other = samePuff(false, name, index, false);
        if (other) {
            const shift = shiftOf(item);
            if (other.item && shift.used) {
                put(other.item, shift.shown);
            }
            other.goOn(amount);
            return;
        }
        const icon = iconOf(item);
        const shift = shiftOf(item);
        const place = shift.shown + base.pitch / 2;
        const middle = icon?.mapToItem(frame, icon.width / 2, icon.height / 2);
        const patience = icon ? patienceFor(item) : 0;
        const puff = puffType.createObject(root, {
            item: null, gap: true, amount: amount, index: index, name: name, from: place, to: place,
            kept: patience > 0, patience: patience
        });
        if (icon && middle) {
            puff.ghost = ghostType.createObject(frame, {
                source: icon.source, size: Math.min(icon.width, icon.height) * (icon.scale || 1), puff: puff,
                across: vertical ? middle.x : middle.y
            });
        }
        puffs = puffs.concat([puff]);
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

    Component {
        id: puffType

        QtObject {
            id: puff

            required property Item item
            required property bool gap
            required property real amount
            required property int index
            required property var name
            // The middle of an icon that goes
            property real from: 0
            property real to: 0
            readonly property real shown: from + (to - from) * root.progress
            readonly property bool used: true
            property bool kept: false // its window may still come
            property int patience: 0
            readonly property real began: Date.now()
            property Item ghost: null
            property bool ended: false

            onAmountChanged: show()
            Component.onCompleted: show()

            function show(): void {
                if (item && !ended) {
                    item.scale = 0.3 + 0.7 * amount;
                    item.opacity = Math.min(1, amount * 1.6);
                }
            }
            function start(): void {
                if (!animation.running && !(kept && amount === 1)) {
                    animation.start();
                }
            }
            function goOn(from: real): void {
                const running = animation.running;
                animation.stop();
                amount = from;
                if (running) {
                    animation.start();
                }
            }
            function end(): void {
                if (ended) {
                    return;
                }
                ended = true;
                animation.stop();
                if (item) {
                    item.scale = 1;
                    item.opacity = 1;
                }
                ghost?.destroy();
                root.puffs = root.puffs.filter(other => other !== puff);
                puff.destroy();
            }

            readonly property Timer giveUp: Timer {
                interval: puff.patience
                running: puff.kept
                onTriggered: {
                    puff.animation.stop();
                    puff.from = puff.to = puff.shown;
                    puff.kept = false;
                    root.retarget();
                }
            }
            readonly property NumberAnimation animation: NumberAnimation {
                target: puff
                property: "amount"
                to: puff.gap && !puff.kept ? 0 : 1
                duration: root.duration
                easing.type: puff.gap && !puff.kept ? Easing.OutSine : Easing.OutCubic
                onFinished: {
                    if (puff.kept) {
                        return;
                    }
                    puff.end();
                    root.check();
                }
            }
        }
    }

    // The icon of an app that is gone.
    Component {
        id: ghostType

        Kirigami.Icon {
            required property var puff
            required property real size
            required property real across
            readonly property real along: (puff?.shown ?? 0) + root.anchor

            x: (root.vertical ? across : along) - width / 2
            y: (root.vertical ? along : across) - height / 2
            width: size
            height: size
            roundToIconSize: false
            animated: false
            scale: 0.3 + 0.7 * (puff?.amount ?? 0)
            opacity: Math.min(1, (puff?.amount ?? 0) * (puff?.kept ? 1.6 : 1))
        }
    }
}
