# File Shelf

A small floating window for files on their way to another app. Drop them on it, go where they are needed, and drag them out. It holds references: the files stay where they are.

## Behavior

- `shelf` in the launcher or the Show File Shelf shortcut (`fileShelfHotKey`, per-Mac, unset by default) shows or hides it. During a drag the shortcut opens it beside the pointer without taking the keyboard, so the drag can end on it.
- It takes files and folders, up to 100, each once. They stay until removed, across restarts.
- Dragging out offers a copy or an alias, never a move. Finder moves a file dragged within one disk whenever the source allows it, so the shelf doesn't (`FileShelfDrag.out`). Dropping in is never accepted as a move either.
- A file that moves or is renamed is followed. One that is deleted, in the Trash or on a disconnected disk shows as Missing, can't be dragged, and comes back if the file does.
- Space previews the selection, Return or a double-click opens it, Delete takes it off. Clear Shelf takes everything off. None of these touch the files.

## Access and storage

Dropping a file on a sandboxed app gives it access to that file. The shelf keeps that access with a security-scoped bookmark, in `shelf.json` in the app's container with the file's last path, readable only by the owner. It is not in `SettingsSync.keys` or backups. A `shelf.json` that can't be read is renamed `shelf.unreadable.json` rather than overwritten.

No entitlement was added. Measured January 1, 2027 on macOS 27.0.1 with Developer ID signed, sandboxed probes and fictional files passed on a pasteboard, as a drag does: with only `files.user-selected.read-write`, which Volant already had, a later launch could read the dropped files and a folder, including a file moved meanwhile, and a second sandboxed app could read what it was handed. Without the drop, both were refused. Adding `files.bookmarks.app-scope` changed nothing.

## Not covered

- Attachments and images that an app only promises to write (some drags from Mail and browsers) carry no file yet, and are refused.
- A file found by launcher search can't be added from its row: the sandboxed app has no access to it until it is dropped.
