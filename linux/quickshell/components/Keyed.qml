import QtQuick

// Keeps list delegates alive across data refreshes. `source` is replaced with a fresh array
// on every `railside watch` frame; `model` is a ListModel of {key} updated in place (rows
// are only inserted, removed or *moved*), so a Repeater over it keeps its delegates — and
// their animations — when values change or rows reorder. Delegates declare
// `required property string key` and read fresh data from `byKey[key]`.
QtObject {
    id: keyed
    property var source: []
    property string key: "id"
    property var keyOf: null           // optional function(item, index) -> string
    property var keys: []
    property var byKey: ({})
    property ListModel model: ListModel {}

    function keyFor(item, index) {
        if (keyOf) return String(keyOf(item, index));
        if (item !== null && typeof item === "object") return String(item[key]);
        return String(item);
    }

    onSourceChanged: {
        const list = source || [];
        const map = {};
        const next = [];
        for (let i = 0; i < list.length; i++) {
            let k = keyFor(list[i], i);
            while (map[k] !== undefined) k += "#";   // duplicate keys stay distinct
            map[k] = list[i];
            next.push(k);
        }
        // Data first (union, so outgoing delegates still resolve), then structure, then data.
        byKey = Object.assign({}, byKey, map);
        if (next.join("\u0001") !== keys.join("\u0001")) {
            sync(next, map);
            keys = next;
        }
        byKey = map;
    }

    function sync(next, map) {
        for (let i = model.count - 1; i >= 0; i--)
            if (map[model.get(i).key] === undefined) model.remove(i);
        for (let i = 0; i < next.length; i++) {
            if (i < model.count && model.get(i).key === next[i]) continue;
            let j = -1;
            for (let n = i + 1; n < model.count; n++)
                if (model.get(n).key === next[i]) { j = n; break; }
            if (j >= 0) model.move(j, i, 1);
            else model.insert(i, { key: next[i] });
        }
    }
}
