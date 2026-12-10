pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.images
import qs.services

// Image board search (yande.re, Konachan, Danbooru). Safe ratings only unless ai.booru.allowNsfw.
Item {
    id: root

    required property bool current

    Component.onCompleted: if (Booru.posts.length === 0 && !Booru.loading)
        Booru.search("")

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledTextField {
                id: search

                Layout.fillWidth: true
                type: StyledTextField.Filled
                leadingIcon: "search"
                placeholderText: Tr.tr("Tags, e.g. scenery sky")
                text: Booru.tags
                focus: root.current
                onAccepted: Booru.search(text)
            }

            TextButton {
                type: TextButton.Tonal
                text: Booru.providers.find(p => p.id === Booru.provider)?.name ?? ""
                onClicked: {
                    const ids = Booru.providers.map(p => p.id);
                    GlobalConfig.ai.booru.provider = ids[(ids.indexOf(Booru.provider) + 1) % ids.length];
                }
            }
        }

        GridView {
            id: grid

            readonly property int columns: 2

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: width / columns
            cellHeight: cellWidth * 1.3
            boundsBehavior: Flickable.StopAtBounds

            model: ScriptModel {
                values: [...Booru.posts]
            }

            onAtYEndChanged: if (atYEnd && count > 0)
                Booru.more()

            delegate: Item {
                id: post

                required property var modelData

                width: grid.cellWidth
                height: grid.cellHeight

                StyledRect {
                    anchors.fill: parent
                    anchors.margins: Tokens.spacing.extraSmall
                    radius: Tokens.rounding.medium
                    color: Colours.tPalette.m3surfaceContainerLow
                    clip: true

                    FadeImage {
                        anchors.fill: parent
                        source: post.modelData.sample || post.modelData.preview
                    }

                    StateLayer {
                        radius: parent.radius
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => Qt.openUrlExternally(mouse.button === Qt.RightButton ? post.modelData.postUrl : (post.modelData.file || post.modelData.sample))
                    }
                }
            }

            footer: Item {
                width: grid.width
                height: Booru.loading || Booru.error || (Booru.exhausted && grid.count > 0) ? status.implicitHeight + Tokens.padding.large * 2 : 0

                StyledText {
                    id: status

                    anchors.centerIn: parent
                    width: parent.width - Tokens.padding.large * 2
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: Booru.error ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                    text: Booru.error ? Tr.tr("Search failed: %1").arg(Booru.error) : Booru.loading ? Tr.tr("Loading…") : Tr.tr("No more results")
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: grid.count === 0 && !Booru.loading && !Booru.error
                color: Colours.palette.m3onSurfaceVariant
                text: Tr.tr("No results")
            }
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            font: Tokens.font.label.small
            color: Colours.palette.m3onSurfaceVariant
            text: Tr.tr("Click opens the image, right click the post")
        }
    }
}
