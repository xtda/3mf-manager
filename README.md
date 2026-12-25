# 3MF Manager

Browse 3MF files on macOS, inspect individual print plates and rotate models, then move unwanted files to the Trash. Previews stay on your Mac.

![The 3MF Manager gallery with eight models, folder filters, file sizes and modification dates](docs/screenshots/gallery.png)

## Get the app

[Download the latest release](https://github.com/xtda/3mf-manager/releases/latest) for Apple silicon on macOS 13 or later. Unzip it and open **3MF Manager.app**. The app runs offline using AppKit, WebKit and a bundled Three.js viewer. It requires no separate server or Node installation.

The download is ad hoc signed and has no Apple notarization. macOS may block it on first launch. You can also build it locally from the source below.

## Browse and review

| Inspect individual print plates | Rotate and zoom in 3D |
| --- | --- |
| [![Plate 1 of a two-plate planter with the plate controls below the preview](docs/screenshots/plate-preview.png)](docs/screenshots/plate-preview.png) | [![A spiral vase rendered in the interactive 3D viewer](docs/screenshots/3d-view.png)](docs/screenshots/3d-view.png) |

- **⌘O** opens the folder chooser. The scanner includes visible subfolders on the same volume and skips symlinks and package contents.
- **⌘F** searches names and relative paths. Sort by name, file size or modification date. **⌘R** rescans the folder and clears the selection.
- Click a model for cover and plate images. Use **←** and **→** to browse, **Esc** to return. Drag in **3D view** to rotate and scroll to zoom.
- Use the checkboxes or **Select** to choose several files. Filtering drops hidden selections. **⌘Delete** or **Move to Trash** opens a confirmation with the selected paths. Only scanned, unchanged files can be moved. To restore a file, open Trash in Finder and choose **Put Back** if available.

The gallery prefers embedded images. If none are available, it tries to render the build geometry. The interactive model uses one color and doesn't simulate slicing, textures, or filament colors. Complex, invalid, or unsupported models may have no preview. Mesh loading is limited to 160 MiB of model XML, two million vertices and three million triangles. Reading a model may update its filesystem access time.

## Build

Run `./build.sh` on macOS with Xcode Command Line Tools, Node and npm. It installs missing build dependencies from the lockfile and signs the local app ad hoc.

For a smoke test run `./build.sh test "/path/to/sample-copies"` using a folder containing known previewable models. This also checks the Trash operation with a new disposable file in a separate temporary folder. The optional `MODELS="/path/to/scratch-copies" bash Tests/ui.sh` captures window snapshots in that scratch folder. Its scripted interactions expect a multi-plate or cover-plus-plate first model, a filename containing skadis and at least one subfolder. Use copies only.
