pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.filedialog
import qs.components.images
import qs.services
import qs.utils

// Quick notes with images: paste (Ctrl+V), drop or pick image files into a note
Item {
    id: root

    required property ScreenState screenState
    required property bool current
    property string pickingFor // note id the file dialog adds to
    property string focusNote // new note to focus once its delegate exists

    readonly property FileDialog imagePicker: FileDialog {
        title: Tr.tr("Add an image")
        filterLabel: Tr.tr("Image files")
        filters: Images.validImageExtensions
        onAccepted: path => Notes.addImageFile(root.pickingFor, path)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.small

        IconTextButton {
            Layout.fillWidth: true
            type: IconButton.Tonal
            icon: "add"
            text: Tr.tr("New note")
            onClicked: root.focusNote = Notes.add()
        }

        StyledListView {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Tokens.spacing.small

            model: ScriptModel {
                values: [...Notes.notes]
                objectProp: "id"
            }

            delegate: StyledRect {
                id: note

                required property var modelData

                Component.onCompleted: if (modelData.id === root.focusNote)
                    area.forceActiveFocus()

                width: ListView.view.width
                implicitHeight: noteLayout.implicitHeight + Tokens.padding.medium * 2
                radius: Tokens.rounding.large
                color: drop.containsDrag ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainerLow

                DropArea {
                    id: drop

                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onDropped: event => {
                        for (const url of event.urls) {
                            const path = Paths.toLocalFile(url);
                            if (path && Images.isValidImageByName(path.toLowerCase()))
                                Notes.addImageFile(note.modelData.id, path);
                        }
                    }
                }

                ColumnLayout {
                    id: noteLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.small

                    T.TextArea {
                        id: area

                        Layout.fillWidth: true
                        text: note.modelData.text
                        wrapMode: TextEdit.Wrap
                        placeholderText: Tr.tr("Write something, or paste an image")
                        placeholderTextColor: Colours.palette.m3onSurfaceVariant
                        color: Colours.palette.m3onSurface
                        selectionColor: Qt.alpha(Colours.palette.m3primary, 0.4)
                        font: Tokens.font.body.medium
                        onTextChanged: if (activeFocus)
                            saveTimer.restart()
                        onActiveFocusChanged: if (!activeFocus && saveTimer.running) {
                            saveTimer.stop();
                            Notes.update(note.modelData.id, {
                                text
                            });
                        }
                        Keys.onEscapePressed: root.screenState.aichat = false
                        // Clipboard without text: try it as an image instead
                        Keys.onPressed: event => {
                            if (event.matches(StandardKey.Paste) && !Quickshell.clipboardText) {
                                Notes.pasteImage(note.modelData.id);
                                event.accepted = true;
                            }
                        }

                        Timer {
                            id: saveTimer

                            interval: 500
                            onTriggered: Notes.update(note.modelData.id, {
                                text: area.text
                            })
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        visible: note.modelData.images.length > 0
                        spacing: Tokens.spacing.small

                        Repeater {
                            model: note.modelData.images

                            delegate: ImageThumb {
                                required property string modelData

                                path: modelData
                                onRemove: Notes.removeImage(note.modelData.id, modelData)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        StyledText {
                            Layout.fillWidth: true
                            text: Tr.formatDateTime(new Date(note.modelData.updated), "MMM d, hh:mm")
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        IconButton {
                            type: IconButton.Text
                            icon: "content_paste"
                            onClicked: Notes.pasteImage(note.modelData.id)
                        }

                        IconButton {
                            type: IconButton.Text
                            icon: "add_photo_alternate"
                            onClicked: {
                                root.pickingFor = note.modelData.id;
                                root.imagePicker.open();
                            }
                        }

                        IconButton {
                            type: IconButton.Text
                            icon: "delete"
                            inactiveOnColour: Colours.palette.m3error
                            onClicked: Notes.remove(note.modelData.id)
                        }
                    }
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: list.count === 0
                color: Colours.palette.m3onSurfaceVariant
                text: Tr.tr("No notes yet")
            }
        }
    }
}
