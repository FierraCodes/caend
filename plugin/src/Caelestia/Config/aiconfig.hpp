#pragma once

#include "settings/objectnode.hpp"
#include "common.hpp"

using Qt::StringLiterals::operator""_s;

namespace caelestia::shell::config {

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
};

} // namespace caelestia::shell::config
