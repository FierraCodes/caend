pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import qs.services
import qs.utils

// Quick notes for the left drawer: [{ id, text, images: [path], updated }] in $XDG_STATE_HOME/caelestia/notes.json.
// Images are copied into $XDG_DATA_HOME/caelestia/notes/, so notes keep them after the originals move.
Singleton {
    id: root

    readonly property string imageDir: `${Paths.data}/notes`
    property list<var> notes: []

    function newId(): string {
        return `${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}`;
    }

    function add(): string {
        const id = newId();
        save([
            {
                id,
                text: "",
                images: [],
                updated: Date.now()
            },
            ...notes]);
        return id;
    }

    function update(id: string, changes: var): void {
        save(notes.map(n => n.id === id ? Object.assign({}, n, changes, {
                updated: Date.now()
            }) : n));
    }

    function remove(id: string): void {
        const note = notes.find(n => n.id === id);
        for (const img of note?.images ?? [])
            CUtils.deleteFile(Qt.resolvedUrl(img));
        save(notes.filter(n => n.id !== id));
    }

    // Copies a picked or dropped image file into the notes folder
    function addImageFile(id: string, path: string): void {
        const ext = path.includes(".") ? path.slice(path.lastIndexOf(".")) : "";
        const target = `${imageDir}/${newId()}${ext}`;
        if (CUtils.copyFile(Qt.resolvedUrl(path), Qt.resolvedUrl(target), false))
            attach(id, target);
    }

    // Pastes the clipboard image into a note (no-op if the clipboard has no image)
    function pasteImage(id: string): void {
        ClipboardImage.save(`${imageDir}/${newId()}`, path => {
            if (path)
                attach(id, path);
        });
    }

    function attach(id: string, path: string): void {
        const note = notes.find(n => n.id === id);
        if (note)
            update(id, {
                images: [...note.images, path]
            });
    }

    function removeImage(id: string, path: string): void {
        const note = notes.find(n => n.id === id);
        if (!note)
            return;
        CUtils.deleteFile(Qt.resolvedUrl(path));
        update(id, {
            images: note.images.filter(p => p !== path)
        });
    }

    function save(next: var): void {
        notes = next;
        storage.setText(JSON.stringify(next, null, 2));
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.state}/notes.json`

        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.notes = Array.isArray(data) ? data.filter(n => n?.id).map(n => ({
                            id: String(n.id),
                            text: String(n.text ?? ""),
                            images: Array.isArray(n.images) ? n.images.filter(p => typeof p === "string") : [],
                            updated: Number(n.updated) || 0
                        })) : [];
            } catch (e) {
                console.warn("[Notes] notes.json is not valid JSON, ignoring it");
            }
        }
    }
}
