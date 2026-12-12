#pragma once

#include <qvariantlist.h>

#include "settings/objectnode.hpp"
#include "common.hpp"

using Qt::StringLiterals::operator""_s;

namespace caelestia::shell::config {

class AiTranslator : public settings::ObjectNode {
    CONFIG_NODE(AiTranslator, settings::ObjectNode)

    // Language codes such as "en" or "ja"; "auto" detects the source / uses the UI language as target
    CONFIG_GLOBAL_PROPERTY(QString, sourceLanguage, u"auto"_s)
    CONFIG_GLOBAL_PROPERTY(QString, targetLanguage, u"auto"_s)
    // Milliseconds of typing pause before translating
    CONFIG_GLOBAL_PROPERTY(int, delay, 400)
};

class AiBooru : public settings::ObjectNode {
    CONFIG_NODE(AiBooru, settings::ObjectNode)

    // yandere, konachan, danbooru or safebooru
    CONFIG_GLOBAL_PROPERTY(QString, provider, u"yandere"_s)
    CONFIG_GLOBAL_PROPERTY(int, limit, 20)
    CONFIG_GLOBAL_PROPERTY(bool, allowNsfw, false)
};

class AiNews : public settings::ObjectNode {
    CONFIG_NODE(AiNews, settings::ObjectNode)

    // RSS or Atom feeds: [{ "name", "url", "enabled" (default true) }]
    CONFIG_GLOBAL_PROPERTY(QVariantList, feeds,
        QVariantList({
            settings::vmap({ { u"name"_s, u"Hacker News"_s }, { u"url"_s, u"https://hnrss.org/frontpage"_s } }),
            settings::vmap(
                { { u"name"_s, u"BBC World"_s }, { u"url"_s, u"https://feeds.bbci.co.uk/news/world/rss.xml"_s } }),
            settings::vmap(
                { { u"name"_s, u"The Verge"_s }, { u"url"_s, u"https://www.theverge.com/rss/index.xml"_s } }),
        }))
    // Feeds are fetched when the page opens and its last fetch is older than this
    CONFIG_GLOBAL_PROPERTY(int, refreshMinutes, 30)
    CONFIG_GLOBAL_PROPERTY(int, maxItemsPerFeed, 20)
};

class AiConfig : public settings::ObjectNode {
    CONFIG_NODE(AiConfig, settings::ObjectNode)

    CONFIG_PROPERTY(bool, enabled, true)
    CONFIG_PROPERTY(bool, showOnHover, false)
    CONFIG_PROPERTY(int, dragThreshold, 80)
    // Id of the selected model, e.g. "gemini-2.5-flash"; empty picks the first available
    CONFIG_PROPERTY(QString, model, {})
    CONFIG_PROPERTY(qreal, temperature, 0.5)
    // {DISTRO}, {DATETIME}, {WINDOWCLASS} and {DE} are substituted
    CONFIG_PROPERTY(QString, systemPrompt,
        u"You are a helpful assistant inside the user's Linux desktop shell ({DE} on {DISTRO}). It is {DATETIME}. "
        u"The focused window is {WINDOWCLASS}. Be concise and use Markdown."_s)
    // Local Ollama server; its installed models are listed automatically. Empty disables it.
    CONFIG_PROPERTY(QString, ollamaEndpoint, u"http://localhost:11434"_s)
    // Custom providers: [{ "id", "baseUrl", optional "name", "format" ("openai" default, or "gemini"),
    // "keyless", "keyHeader" (default Authorization: Bearer), "keyPrefix", "headers" {name: value} }]
    // e.g. { "id": "together", "baseUrl": "https://api.together.xyz/v1" }, then /model together:<model-id>
    CONFIG_PROPERTY(QVariantList, providers, {})
    // Extra OpenAI-compatible models: [{ "name", "model", "endpoint", "keyId" (optional) }]
    CONFIG_PROPERTY(QVariantList, extraModels, {})
    // CLI agents as backends, picked with /model cli:<id>. Presets: claude, agy, gemini. Entries override a
    // preset's fields by id or add a new one: [{ "id", "name", "command": [binary, ...args, "{PROMPT}"],
    // "resume": ["--resume", "{SESSION}"], "format" ("claude", "agy", "gemini" or "text"), "fullAccess",
    // "fullAccessArgs" }]. fullAccess (default false) lets the agent edit files and run commands unasked.
    CONFIG_PROPERTY(QVariantList, cliBackends, {})
    // Working directory for CLI agents; empty means $HOME
    CONFIG_PROPERTY(QString, cliWorkingDir, {})
    // Pages of the left drawer, in tab order: ai, notes, translator, anime, news
    CONFIG_LIST(EntryList, pages,
        DEFAULT_ARG({
            LIST_ENTRY(ai, true),
            LIST_ENTRY(notes, true),
            LIST_ENTRY(translator, true),
            LIST_ENTRY(anime, true),
            LIST_ENTRY(news, true),
        }))
    CONFIG_GLOBAL_SUBOBJECT(AiTranslator, translator)
    CONFIG_GLOBAL_SUBOBJECT(AiBooru, booru)
    CONFIG_GLOBAL_SUBOBJECT(AiNews, news)
};

} // namespace caelestia::shell::config
