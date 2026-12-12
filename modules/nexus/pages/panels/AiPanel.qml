pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var pageNames: ({
            ai: Tr.tr("Assistant"),
            notes: Tr.tr("Notes"),
            translator: Tr.tr("Translator"),
            anime: Tr.tr("Anime"),
            news: Tr.tr("News")
        })
    property string newFeedName
    property string newFeedUrl

    // QVariantList config: edits replace the whole list
    function updateFeeds(fn: var): void {
        const list = (GlobalConfig.ai.news.feeds ?? []).map(f => Object.assign({}, f));
        fn(list);
        GlobalConfig.ai.news.feeds = list;
    }

    function addFeed(): void {
        const url = newFeedUrl.trim();
        if (!url)
            return;
        updateFeeds(list => list.push({
                name: newFeedName.trim() || url,
                url
            }));
        feedNameField.clear();
        feedUrlField.clear();
        newFeedName = newFeedUrl = "";
    }

    title: Tr.tr("Left drawer")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("General")
        }

        ToggleRow {
            first: true
            text: Tr.trCtx("Enabled", "toggle label")
            subtext: Tr.tr("Show the drawer with AI chat, notes, translator, anime and news on the left edge")
            checked: Config.ai.enabled
            onToggled: GlobalConfig.ai.enabled = checked
        }

        ToggleRow {
            text: Tr.tr("Show on hover")
            subtext: Tr.tr("Reveal when the cursor reaches the left edge")
            checked: Config.ai.showOnHover
            onToggled: GlobalConfig.ai.showOnHover = checked
        }

        StepperRow {
            last: true
            label: Tr.tr("Drag threshold")
            subtext: Tr.tr("Pixels dragged before the drawer opens")
            value: Config.ai.dragThreshold
            from: 0
            to: 300
            stepSize: 10
            onMoved: v => GlobalConfig.ai.dragThreshold = v
        }

        SectionHeader {
            text: Tr.tr("Pages")
        }

        ListEditor {
            function labelFor(item: var): string {
                return root.pageNames[item.id] ?? item.id;
            }

            function toggledFor(item: var): bool {
                return item.enabled;
            }

            z: 1
            first: true
            values: Config.ai.pages.values
            onItemMoved: (from, to) => GlobalConfig.ai.pages.move(from, to)
            onItemRemoved: index => GlobalConfig.ai.pages.remove(index)
            onItemToggled: (index, checked) => GlobalConfig.ai.pages.at(index).enabled = checked
        }

        DialogSelectButton {
            rootParent: root.flickable
            icon: "add"
            label: Tr.tr("Add page")
            header: Tr.tr("Add a page")
            acceptLabel: Tr.trCtx("Add", "button")
            model: Object.keys(root.pageNames).filter(k => !Config.ai.pages.values.some(p => p.id === k)).map(k => ({
                        id: k,
                        label: root.pageNames[k]
                    }))
            onAccepted: {
                if (selectedItem)
                    GlobalConfig.ai.pages.insert({
                        id: selectedItem,
                        enabled: true
                    });
            }
        }

        SectionHeader {
            text: Tr.tr("Model")
        }

        TextFieldRow {
            first: true
            label: Tr.tr("Model")
            subtext: Tr.tr("e.g. gemini-2.5-flash or openrouter:deepseek/deepseek-chat. Empty picks the first available")
            value: GlobalConfig.ai.model
            onEditingFinished: value => GlobalConfig.ai.model = value
        }

        StepperRow {
            label: Tr.tr("Temperature")
            subtext: Tr.tr("Higher is more creative, lower is more focused")
            value: Config.ai.temperature
            from: 0
            to: 2
            stepSize: 0.1
            onMoved: v => GlobalConfig.ai.temperature = Math.round(v * 10) / 10
        }

        TextFieldRow {
            label: Tr.tr("System prompt")
            subtext: Tr.tr("{DE}, {DISTRO}, {DATETIME} and {WINDOWCLASS} are filled in")
            value: GlobalConfig.ai.systemPrompt
            onEditingFinished: value => GlobalConfig.ai.systemPrompt = value
        }

        TextFieldRow {
            last: true
            label: Tr.tr("Ollama endpoint")
            subtext: Tr.tr("Local models are listed from here. Empty disables Ollama")
            value: GlobalConfig.ai.ollamaEndpoint
            placeholderText: "http://localhost:11434"
            onEditingFinished: value => GlobalConfig.ai.ollamaEndpoint = value
        }

        SectionHeader {
            text: Tr.tr("Keys and providers")
        }

        InfoRow {
            first: true
            last: true
            icon: "key"
            label: Tr.tr("API keys")
            subtext: Tr.tr("Type /key <provider> <key> in the chat. Keys are stored in your keyring. Custom providers go in ai.providers in shell.json")
        }

        SectionHeader {
            text: Tr.tr("Translator")
        }

        TextFieldRow {
            first: true
            label: Tr.tr("Translate from")
            subtext: Tr.tr("Language code such as en or ja, or auto to detect")
            value: GlobalConfig.ai.translator.sourceLanguage
            placeholderText: "auto"
            onEditingFinished: value => GlobalConfig.ai.translator.sourceLanguage = value.trim() || "auto"
        }

        TextFieldRow {
            last: true
            label: Tr.tr("Translate to")
            subtext: Tr.tr("Language code, or auto for your shell language")
            value: GlobalConfig.ai.translator.targetLanguage
            placeholderText: "auto"
            onEditingFinished: value => GlobalConfig.ai.translator.targetLanguage = value.trim() || "auto"
        }

        SectionHeader {
            text: Tr.tr("Anime")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Allow NSFW")
            subtext: Tr.tr("Show questionable and explicit posts. Off shows safe ratings only")
            checked: GlobalConfig.ai.booru.allowNsfw
            onToggled: GlobalConfig.ai.booru.allowNsfw = checked
        }

        StepperRow {
            last: true
            label: Tr.tr("Results per page")
            value: GlobalConfig.ai.booru.limit
            from: 5
            to: 100
            stepSize: 5
            onMoved: v => GlobalConfig.ai.booru.limit = v
        }

        SectionHeader {
            text: Tr.tr("News feeds")
        }

        ListEditor {
            function labelFor(item: var): string {
                return `${item.name || item.url}  ·  ${item.url}`;
            }

            function toggledFor(item: var): bool {
                return item.enabled ?? true;
            }

            z: 1
            first: true
            values: GlobalConfig.ai.news.feeds ?? []
            onItemMoved: (from, to) => root.updateFeeds(list => list.splice(to, 0, ...list.splice(from, 1)))
            onItemRemoved: index => root.updateFeeds(list => list.splice(index, 1))
            onItemToggled: (index, checked) => root.updateFeeds(list => list[index].enabled = checked)
        }

        TextFieldRow {
            id: feedNameField

            label: Tr.tr("Feed name")
            placeholderText: "Hacker News"
            onValueEdited: value => root.newFeedName = value
        }

        TextFieldRow {
            id: feedUrlField

            label: Tr.tr("Feed URL")
            subtext: Tr.tr("Any RSS or Atom feed")
            placeholderText: "https://hnrss.org/frontpage"
            onValueEdited: value => root.newFeedUrl = value
        }

        RowButton {
            icon: "add"
            text: Tr.tr("Add feed")
            disabled: !root.newFeedUrl.trim()
            onClicked: root.addFeed()
        }

        StepperRow {
            last: true
            label: Tr.tr("Refresh after (minutes)")
            subtext: Tr.tr("News is fetched when the page opens, if older than this")
            value: GlobalConfig.ai.news.refreshMinutes
            from: 5
            to: 720
            stepSize: 5
            onMoved: v => GlobalConfig.ai.news.refreshMinutes = v
        }
    }
}
