pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.images
import qs.services

// Headlines from the feeds in ai.news.feeds
Item {
    id: root

    required property bool current
    property string feedFilter // empty = all feeds

    readonly property var shown: feedFilter ? News.items.filter(i => i.feed === feedFilter) : News.items

    function ago(ms: real): string {
        if (!ms)
            return "";
        const mins = Math.max(0, Math.round((Date.now() - ms) / 60000));
        if (mins < 60)
            return Tr.tr("%1m ago").arg(mins);
        if (mins < 60 * 24)
            return Tr.tr("%1h ago").arg(Math.round(mins / 60));
        return Tr.formatDateTime(new Date(ms), "MMM d");
    }

    onCurrentChanged: if (current)
        News.ensureFresh()
    Component.onCompleted: if (current)
        News.ensureFresh()

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledFlickable {
                Layout.fillWidth: true
                implicitHeight: chips.implicitHeight
                contentWidth: chips.implicitWidth
                flickableDirection: Flickable.HorizontalFlick
                clip: true

                Row {
                    id: chips

                    spacing: Tokens.spacing.small

                    Repeater {
                        model: ScriptModel {
                            values: ["", ...News.feeds.map(f => News.feedName(f))]
                        }

                        delegate: TextButton {
                            required property string modelData

                            type: TextButton.Tonal
                            isToggle: true
                            checked: root.feedFilter === modelData
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.extraSmall
                            text: modelData || Tr.tr("All")
                            onClicked: root.feedFilter = modelData
                        }
                    }
                }
            }

            IconButton {
                type: IconButton.Text
                icon: "refresh"
                disabled: News.loading
                onClicked: News.refresh()
            }
        }

        StyledListView {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Tokens.spacing.small

            model: ScriptModel {
                values: root.shown
            }

            delegate: StyledRect {
                id: card

                required property var modelData

                width: ListView.view.width
                implicitHeight: Math.max(textColumn.implicitHeight, thumb.visible ? thumb.height : 0) + Tokens.padding.medium * 2
                radius: Tokens.rounding.large
                color: Colours.tPalette.m3surfaceContainerLow

                StateLayer {
                    radius: card.radius
                    onClicked: if (card.modelData.link)
                        Qt.openUrlExternally(card.modelData.link)
                }

                FadeImage {
                    id: thumb

                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Tokens.padding.medium
                    width: 72
                    height: 72
                    visible: !!card.modelData.image && status !== Image.Error
                    source: card.modelData.image || ""
                }

                ColumnLayout {
                    id: textColumn

                    anchors.left: parent.left
                    anchors.right: thumb.visible ? thumb.left : parent.right
                    anchors.top: parent.top
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.extraSmall

                    StyledText {
                        Layout.fillWidth: true
                        text: [card.modelData.feed, root.ago(card.modelData.date)].filter(s => s).join(" · ")
                        font: Tokens.font.label.small
                        color: Colours.palette.m3primary
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: card.modelData.title
                        font: Tokens.font.title.small
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: card.modelData.summary
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
            }

            StyledText {
                anchors.centerIn: parent
                width: parent.width - Tokens.padding.large * 2
                visible: list.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Colours.palette.m3onSurfaceVariant
                text: {
                    if (News.loading)
                        return Tr.tr("Loading news…");
                    if (News.feeds.length === 0)
                        return Tr.tr("No feeds. Add RSS or Atom feeds to ai.news.feeds in your config.");
                    const errs = Object.entries(News.errors).map(([name, err]) => `${name}: ${err}`);
                    return errs.length > 0 ? Tr.tr("Couldn't load news\n%1").arg(errs.join("\n")) : Tr.tr("Nothing here yet");
                }
            }
        }
    }
}
