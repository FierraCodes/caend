pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import "../../utils/scripts/translate.js" as Translate

// Translates as you type (after a short pause) through Google Translate's web endpoint
Item {
    id: root

    required property ScreenState screenState
    required property bool current

    readonly property var conf: GlobalConfig.ai.translator
    readonly property string source: conf.sourceLanguage || "auto"
    readonly property string target: !conf.targetLanguage || conf.targetLanguage === "auto" ? Translate.fromLocale(Tr.locale.name) : conf.targetLanguage
    property string output
    property string detected
    property string error
    property bool loading
    property int requestId
    // "source" or "target" while picking a language
    property string picking

    function translate(): void {
        const text = input.text.trim();
        const id = ++requestId;
        if (!text) {
            output = "";
            detected = "";
            error = "";
            loading = false;
            return;
        }
        loading = true;
        Requests.get(Translate.buildUrl(source, target, text), body => {
            if (id !== requestId)
                return;
            loading = false;
            const res = Translate.parse(body);
            error = res ? "" : Tr.tr("Unexpected response from the translator");
            output = res?.text ?? "";
            detected = res?.detected ?? "";
        }, err => {
            if (id !== requestId)
                return;
            loading = false;
            error = err;
        });
    }

    function swap(): void {
        const from = source === "auto" ? (detected || "auto") : source;
        if (from === "auto")
            return;
        GlobalConfig.ai.translator.sourceLanguage = target;
        GlobalConfig.ai.translator.targetLanguage = from;
        if (output)
            input.text = output;
    }

    onSourceChanged: debounce.restart()
    onTargetChanged: debounce.restart()

    Timer {
        id: debounce

        interval: Math.max(0, root.conf.delay)
        onTriggered: root.translate()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            LanguageButton {
                Layout.fillWidth: true
                text: root.source === "auto" ? (root.detected ? Tr.tr("Detected: %1").arg(Translate.nameOf(root.detected)) : Tr.tr("Detect language")) : Translate.nameOf(root.source)
                onClicked: root.picking = root.picking === "source" ? "" : "source"
            }

            IconButton {
                type: IconButton.Text
                icon: "swap_horiz"
                disabled: root.source === "auto" && !root.detected
                onClicked: root.swap()
            }

            LanguageButton {
                Layout.fillWidth: true
                text: Translate.nameOf(root.target)
                onClicked: root.picking = root.picking === "target" ? "" : "target"
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            StyledRect {
                anchors.fill: parent
                radius: Tokens.rounding.large
                color: Colours.tPalette.m3surfaceContainerLow
            }

            TextBox {
                anchors.fill: parent
                contentHeight: input.implicitHeight

                T.TextArea {
                    id: input

                    width: parent.width
                    focus: root.current && root.screenState.aichat
                    wrapMode: TextEdit.Wrap
                    placeholderText: Tr.tr("Enter text to translate")
                    placeholderTextColor: Colours.palette.m3onSurfaceVariant
                    color: Colours.palette.m3onSurface
                    selectionColor: Qt.alpha(Colours.palette.m3primary, 0.4)
                    font: Tokens.font.body.medium
                    onTextChanged: debounce.restart()
                    Keys.onEscapePressed: root.screenState.aichat = false
                }
            }

            IconButton {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.padding.small
                type: IconButton.Text
                icon: "close"
                visible: input.text.length > 0
                onClicked: input.clear()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            StyledRect {
                anchors.fill: parent
                radius: Tokens.rounding.large
                color: Colours.tPalette.m3surfaceContainer
            }

            TextBox {
                anchors.fill: parent
                contentHeight: outputArea.implicitHeight

                T.TextArea {
                    id: outputArea

                    width: parent.width
                    readOnly: true
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    text: root.error ? Tr.tr("Translation failed: %1").arg(root.error) : root.output
                    placeholderText: root.loading ? Tr.tr("Translating…") : Tr.tr("Translation")
                    placeholderTextColor: Colours.palette.m3onSurfaceVariant
                    color: root.error ? Colours.palette.m3error : Colours.palette.m3onSurface
                    selectionColor: Qt.alpha(Colours.palette.m3primary, 0.4)
                    font: Tokens.font.body.medium
                }
            }

            IconButton {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.padding.small
                type: IconButton.Text
                icon: "content_copy"
                visible: root.output.length > 0 && !root.error
                onClicked: Quickshell.clipboardText = root.output
            }
        }
    }

    // Language picker over the page
    StyledRect {
        anchors.fill: parent
        visible: opacity > 0
        opacity: root.picking ? 1 : 0
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainerHigh
        onVisibleChanged: if (visible) {
            filter.text = "";
            filter.forceActiveFocus();
        }

        Behavior on opacity {
            Anim {}
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true

                StyledTextField {
                    id: filter

                    Layout.fillWidth: true
                    type: StyledTextField.Filled
                    leadingIcon: "search"
                    placeholderText: root.picking === "source" ? Tr.tr("Translate from") : Tr.tr("Translate to")
                    Keys.onEscapePressed: root.picking = ""
                    onAccepted: {
                        if (list.count > 0)
                            list.itemAtIndex(0)?.pick();
                    }
                }

                IconButton {
                    type: IconButton.Text
                    icon: "close"
                    onClicked: root.picking = ""
                }
            }

            StyledListView {
                id: list

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                model: ScriptModel {
                    values: {
                        const query = filter.text.trim().toLowerCase();
                        const langs = root.picking === "source" ? [
                            {
                                code: "auto",
                                name: Tr.tr("Detect language")
                            },
                            ...Translate.languages] : Translate.languages;
                        return query ? langs.filter(l => l.name.toLowerCase().includes(query) || l.code.toLowerCase() === query) : langs;
                    }
                }

                delegate: StyledRect {
                    id: langItem

                    required property var modelData
                    readonly property bool selected: modelData.code === (root.picking === "source" ? root.source : root.target)

                    function pick(): void {
                        if (root.picking === "source")
                            GlobalConfig.ai.translator.sourceLanguage = modelData.code;
                        else
                            GlobalConfig.ai.translator.targetLanguage = modelData.code;
                        root.picking = "";
                    }

                    width: ListView.view.width
                    implicitHeight: langName.implicitHeight + Tokens.padding.medium * 2
                    radius: Tokens.rounding.full
                    color: selected ? Colours.palette.m3secondaryContainer : "transparent"

                    StateLayer {
                        radius: Tokens.rounding.full
                        onClicked: langItem.pick()
                    }

                    StyledText {
                        id: langName

                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Tokens.padding.large
                        text: langItem.modelData.name
                        color: langItem.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }
                }
            }
        }
    }

    component LanguageButton: IconTextButton {
        type: IconButton.Tonal
        icon: "language"
        label.elide: Text.ElideRight
    }

    component TextBox: StyledFlickable {
        clip: true
        topMargin: Tokens.padding.medium
        bottomMargin: Tokens.padding.medium
        leftMargin: Tokens.padding.medium
        rightMargin: Tokens.padding.medium
        contentWidth: width - leftMargin - rightMargin
    }
}
