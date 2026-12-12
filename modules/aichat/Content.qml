pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls

// Left drawer: a row of page tabs (AI chat, notes, translator, anime, news) over the current page
Item {
    id: root

    required property ScreenState screenState

    readonly property var allPages: ({
            ai: {
                icon: "auto_awesome",
                name: Tr.tr("Assistant"),
                component: aiPage
            },
            notes: {
                icon: "sticky_note_2",
                name: Tr.tr("Notes"),
                component: notesPage
            },
            translator: {
                icon: "translate",
                name: Tr.tr("Translator"),
                component: translatorPage
            },
            anime: {
                icon: "bookmark_heart",
                name: Tr.tr("Anime"),
                component: animePage
            },
            news: {
                icon: "newspaper",
                name: Tr.tr("News"),
                component: newsPage
            }
        })
    readonly property var pages: {
        const seen = new Set();
        return GlobalConfig.ai.pages.values.filter(p => {
            if (!p.enabled || seen.has(p.id) || !allPages[p.id])
                return false;
            seen.add(p.id);
            return true;
        }).map(p => Object.assign({
                id: p.id
            }, allPages[p.id]));
    }
    readonly property string currentId: pages.some(p => p.id === screenState.aichatPage) ? screenState.aichatPage : (pages[0]?.id ?? "")
    readonly property var currentPage: pages.find(p => p.id === currentId) ?? null

    function cycle(step: int): void {
        const i = pages.findIndex(p => p.id === currentId);
        if (i >= 0)
            screenState.aichatPage = pages[(i + step + pages.length) % pages.length].id;
    }

    Keys.onPressed: event => {
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_PageDown) {
            cycle(1);
            event.accepted = true;
        } else if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_PageUp) {
            cycle(-1);
            event.accepted = true;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.padding.small
            spacing: Tokens.spacing.small

            Repeater {
                model: ScriptModel {
                    values: root.pages
                }

                delegate: IconButton {
                    required property var modelData

                    type: IconButton.Tonal
                    isToggle: true
                    checked: root.currentId === modelData.id
                    icon: modelData.icon
                    onClicked: root.screenState.aichatPage = modelData.id
                }
            }

            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.spacing.small
                text: root.currentPage?.name ?? ""
                font: Tokens.font.title.small
                elide: Text.ElideRight
            }

            IconButton {
                type: IconButton.Text
                icon: "close"
                onClicked: root.screenState.aichat = false
            }
        }

        // Pages load the first time they are opened and then stay, so switching keeps their state
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Repeater {
                model: ScriptModel {
                    values: root.pages
                }

                delegate: Loader {
                    id: pageLoader

                    required property var modelData
                    readonly property bool current: root.currentId === modelData.id

                    anchors.fill: parent
                    visible: current
                    active: false
                    onCurrentChanged: if (current)
                        active = true
                    Component.onCompleted: active = current

                    sourceComponent: modelData.component
                }
            }
        }
    }

    Component {
        id: aiPage

        AiPage {
            screenState: root.screenState
            current: root.currentId === "ai"
        }
    }

    Component {
        id: notesPage

        NotesPage {
            screenState: root.screenState
            current: root.currentId === "notes"
        }
    }

    Component {
        id: translatorPage

        TranslatorPage {
            screenState: root.screenState
            current: root.currentId === "translator"
        }
    }

    Component {
        id: animePage

        AnimePage {
            current: root.currentId === "anime"
        }
    }

    Component {
        id: newsPage

        NewsPage {
            current: root.currentId === "news"
        }
    }
}
