pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils
import "../utils/scripts/aiimages.js" as AiImages
import "../utils/scripts/clistream.js" as CliStream

// LLM chat for the AI sidebar. Requests stream through Caelestia's C++ HTTP client (no curl or scripts);
// API keys live in the desktop keyring via secret-tool and never touch disk or process arguments.
// Formats: "gemini" (Google) and "openai" (OpenAI-compatible: OpenRouter, OpenAI, Anthropic, Mistral, Groq,
// DeepSeek, xAI, Ollama, extra models).
// CLI agents (claude, agy, gemini, custom) run headless as a child process; their stream-json output is parsed
// line by line as it arrives and each one keeps its own session, resumed on the next message.
Singleton {
    id: root

    readonly property string interfaceRole: "interface"

    // [{ role: "user" | "assistant" | "interface", content: string, images: [path], model: string, done: bool }]
    property list<var> messages: []
    // Image files for the next message, copied into the cache so CLI agents can read them from $HOME
    property list<string> attachments: []
    readonly property string attachmentDir: `${Paths.cache}/ai`
    // Formats both OpenAI-compatible APIs and Gemini accept
    readonly property list<string> imageExtensions: ["png", "jpg", "jpeg", "webp"]
    property var reply: null // In-flight request, has abort()
    // A stopped CLI agent stays busy until it has exited, so the next run can't share its process
    readonly property bool busy: reply !== null || cliRun !== null

    // CLI agent presets; GlobalConfig.ai.cliBackends overrides them by id or adds more.
    // Safe by default: without fullAccess, tools that need approval are denied (no prompt can be shown here).
    readonly property var cliBackends: {
        const list = {
            claude: {
                name: "Claude Code",
                command: ["claude", "-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages", "--", "{PROMPT}"],
                resume: ["--resume", "{SESSION}"],
                format: "claude",
                fullAccessArgs: ["--dangerously-skip-permissions"]
            },
            agy: {
                name: "Antigravity",
                command: ["agy", "--prompt={PROMPT}", "--output-format", "stream-json"],
                resume: ["--conversation", "{SESSION}"],
                format: "agy",
                fullAccessArgs: ["--dangerously-skip-permissions"]
            },
            gemini: {
                name: "Gemini CLI",
                command: ["gemini", "--prompt={PROMPT}", "--output-format", "stream-json"],
                resume: ["--resume", "{SESSION}"],
                format: "gemini",
                fullAccessArgs: ["--approval-mode=yolo"]
            }
        };
        for (const b of GlobalConfig.ai.cliBackends)
            if (b?.id)
                list[b.id] = Object.assign({}, list[b.id] ?? {}, b);
        for (const id in list)
            if (!list[id].command?.length)
                delete list[id];
        return list;
    }
    property list<string> installedClis: [] // Binaries of cliBackends found on PATH, listed by /model
    property var cliSessions: ({}) // backend id -> session id of the current chat
    property var cliRun: null // { index, backend, format, raw, stderr, exitCode, tools }

    property var apiKeys: ({})
    property bool keysLoaded

    // Every provider takes any of its model ids as "provider:model", e.g. "openrouter:openai/gpt-4o".
    // format "openai" means an OpenAI-compatible chat completions endpoint.
    readonly property var providers: {
        const list = {
            gemini: {
                name: "Gemini",
                format: "gemini",
                keyLink: "https://aistudio.google.com/app/apikey"
            },
            openrouter: {
                name: "OpenRouter",
                format: "openai",
                endpoint: "https://openrouter.ai/api/v1/chat/completions",
                keyLink: "https://openrouter.ai/keys"
            },
            openai: {
                name: "OpenAI",
                format: "openai",
                endpoint: "https://api.openai.com/v1/chat/completions",
                keyLink: "https://platform.openai.com/api-keys"
            },
            anthropic: {
                name: "Anthropic",
                format: "openai",
                endpoint: "https://api.anthropic.com/v1/chat/completions",
                keyLink: "https://console.anthropic.com/settings/keys"
            },
            mistral: {
                name: "Mistral",
                format: "openai",
                endpoint: "https://api.mistral.ai/v1/chat/completions",
                keyLink: "https://console.mistral.ai/api-keys"
            },
            groq: {
                name: "Groq",
                format: "openai",
                endpoint: "https://api.groq.com/openai/v1/chat/completions",
                keyLink: "https://console.groq.com/keys"
            },
            deepseek: {
                name: "DeepSeek",
                format: "openai",
                endpoint: "https://api.deepseek.com/chat/completions",
                keyLink: "https://platform.deepseek.com/api_keys"
            },
            xai: {
                name: "xAI",
                format: "openai",
                endpoint: "https://api.x.ai/v1/chat/completions",
                keyLink: "https://console.x.ai"
            },
            ollama: {
                name: "Ollama",
                format: "openai",
                endpoint: `${GlobalConfig.ai.ollamaEndpoint.replace(/\/+$/, "")}/v1/chat/completions`,
                keyless: true
            }
        };
        for (const p of GlobalConfig.ai.providers) {
            const base = (p?.baseUrl ?? p?.endpoint ?? "").replace(/\/+$/, "");
            if (!p?.id || !base)
                continue;
            const gemini = p.format === "gemini";
            list[p.id] = {
                name: p.name ?? p.id,
                format: gemini ? "gemini" : "openai",
                base,
                endpoint: gemini || base.endsWith("/chat/completions") ? base : `${base}/chat/completions`,
                keyless: p.keyless ?? false,
                keyHeader: p.keyHeader ?? "",
                keyPrefix: p.keyPrefix ?? "",
                headers: p.headers ?? {}
            };
        }
        return list;
    }

    // Shown by /model; any other "provider:model" id works too
    property list<var> ollamaModels: []
    readonly property var models: {
        const clis = Object.keys(cliBackends).filter(id => installedClis.includes(cliBackends[id].command[0])).map(id => `cli:${id}`);
        const list = ["gemini:gemini-2.5-flash", "gemini:gemini-2.5-pro", "openrouter:openrouter/auto", "mistral:mistral-medium-latest", "mistral:mistral-small-latest", ...ollamaModels, ...clis].map(id => resolveModel(id));
        for (const m of GlobalConfig.ai.extraModels) {
            if (!m?.model || !m?.endpoint)
                continue;
            list.push({
                id: m.id ?? m.model,
                name: m.name ?? m.model,
                format: "openai",
                model: m.model,
                endpoint: m.endpoint,
                keyId: m.keyId ?? ""
            });
        }
        return list;
    }
    readonly property var currentModel: models.find(m => m.id === GlobalConfig.ai.model) ?? resolveModel(GlobalConfig.ai.model) ?? models[0]

    readonly property string systemPrompt: {
        const subs = {
            "{DISTRO}": osRelease.prettyName,
            "{DATETIME}": Time.format("dddd d MMMM yyyy, hh:mm"),
            "{WINDOWCLASS}": Compositor.activeWindowAppId || "none",
            "{DE}": Compositor.name
        };
        let prompt = GlobalConfig.ai.systemPrompt;
        for (const key in subs)
            prompt = prompt.split(key).join(subs[key]);
        return prompt;
    }

    // "provider:model" -> model object, or null if the provider is unknown
    function resolveModel(id: string): var {
        const sep = id.indexOf(":");
        const providerId = sep > 0 ? id.slice(0, sep) : "";
        if (providerId === "cli") {
            const backend = cliBackends[id.slice(sep + 1)];
            return backend ? {
                id,
                name: backend.name ?? id.slice(sep + 1),
                format: "cli",
                backend: id.slice(sep + 1),
                keyId: ""
            } : null;
        }
        const provider = providers[providerId];
        const model = id.slice(sep + 1);
        if (!provider || !model)
            return null;
        return {
            id,
            name: `${provider.name} ${model}`,
            format: provider.format,
            model,
            endpoint: provider.format === "gemini" ? `${provider.base ?? "https://generativelanguage.googleapis.com/v1beta"}/models/${model}:streamGenerateContent?alt=sse` : provider.endpoint,
            keyHeader: provider.keyHeader ?? "",
            keyPrefix: provider.keyPrefix ?? "",
            headers: provider.headers ?? {},
            keyId: provider.keyless ? "" : providerId,
            keyLink: provider.keyLink
        };
    }

    function addMessage(content: string, role: string, images: var): void {
        messages = [...messages,
            {
                role,
                content,
                images: images ?? [],
                model: "",
                done: true
            }
        ];
    }

    function isSupportedImage(path: string): bool {
        const lower = path.toLowerCase();
        return imageExtensions.some(e => lower.endsWith(`.${e}`));
    }

    function attachFile(path: string): void {
        if (!isSupportedImage(path))
            return;
        const ext = path.includes(".") ? path.slice(path.lastIndexOf(".")) : "";
        const target = `${attachmentDir}/${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}${ext}`;
        if (CUtils.copyFile(Qt.resolvedUrl(path), Qt.resolvedUrl(target), false))
            attachments = [...attachments, target];
    }

    // Attaches the clipboard image, if there is one
    function pasteImage(): void {
        ClipboardImage.save(`${attachmentDir}/${Date.now().toString(36)}`, path => {
            if (path && root.isSupportedImage(path))
                root.attachments = [...root.attachments, path];
            else if (path)
                CUtils.deleteFile(Qt.resolvedUrl(path));
        });
    }

    // Drops a pending attachment and its staged copy (sent images stay, the chat shows them)
    function detach(path: string): void {
        attachments = attachments.filter(p => p !== path);
        CUtils.deleteFile(Qt.resolvedUrl(path));
    }

    function clear(): void {
        stop();
        messages = [];
        cliSessions = {};
    }

    function stop(): void {
        const r = reply;
        reply = null; // Marks the request as cancelled for its done callback
        r?.abort();
    }

    // Text starting with "/" is a local command, anything else goes to the model
    function send(text: string): void {
        text = text.trim();
        if ((!text && attachments.length === 0) || busy)
            return;
        if (text.startsWith("/")) {
            runCommand(text);
            return;
        }
        addMessage(text, "user", attachments);
        attachments = [];
        request();
    }

    function runCommand(text: string): void {
        const [cmd, ...rest] = text.slice(1).split(/\s+/);
        const arg = rest.join(" ");

        if (cmd === "clear") {
            clear();
        } else if (cmd === "model") {
            const match = models.find(m => m.id.toLowerCase() === arg.toLowerCase()) ?? resolveModel(arg);
            if (match) {
                GlobalConfig.ai.model = match.id;
                addMessage(Tr.tr("Model set to %1").arg(match.name), interfaceRole);
                if (match.keyId && keysLoaded && !apiKeys[match.keyId])
                    addKeyAdvice(match);
            } else {
                addMessage(Tr.tr("Models:\n\n%1\n\nAny model works as `/model provider:model-id`, e.g. `/model openrouter:openai/gpt-4o`. Providers: %2. CLI agents: %3").arg(models.map(m => `- \`${m.id}\``).join("\n")).arg(Object.keys(providers).join(", ")).arg(Object.keys(cliBackends).map(id => `\`cli:${id}\``).join(", ")), interfaceRole);
            }
        } else if (cmd === "key") {
            const model = currentModel;
            if (!model.keyId)
                addMessage(Tr.tr("%1 does not need an API key").arg(model.name), interfaceRole);
            else if (!arg)
                addKeyAdvice(model);
            else
                setKey(model.keyId, arg);
        } else if (cmd === "temp") {
            const value = parseFloat(arg);
            if (isNaN(value) || value < 0 || value > 2) {
                addMessage(Tr.tr("Temperature is %1. Set it with `/temp 0-2`").arg(GlobalConfig.ai.temperature), interfaceRole);
            } else {
                GlobalConfig.ai.temperature = value;
                addMessage(Tr.tr("Temperature set to %1").arg(value), interfaceRole);
            }
        } else if (cmd === "prompt") {
            addMessage(Tr.tr("System prompt:\n\n%1").arg(systemPrompt), interfaceRole);
        } else {
            addMessage(Tr.tr("Commands: `/model [id]`, `/key <key>`, `/temp [0-2]`, `/prompt`, `/clear`"), interfaceRole);
        }
    }

    function addKeyAdvice(model: var): void {
        addMessage(Tr.tr("%1 needs an API key. Get one at %2 and send `/key <your key>`. It is stored in your keyring.").arg(model.name).arg(model.keyLink ?? Tr.tr("the provider's site")), interfaceRole);
    }

    function setKey(keyId: string, key: string): void {
        apiKeys = Object.assign({}, apiKeys, {
            [keyId]: key.trim()
        });
        keyStore.stdinEnabled = true;
        keyStore.running = true;
        addMessage(Tr.tr("API key saved"), interfaceRole);
    }

    function request(): void {
        const model = currentModel;
        if (model.format === "cli") {
            requestCli(model);
            return;
        }
        const key = model.keyId ? apiKeys[model.keyId] : "";
        if (model.keyId && !key) {
            addKeyAdvice(model);
            return;
        }

        const history = messages.filter(m => m.role !== interfaceRole);
        const temperature = GlobalConfig.ai.temperature;
        let body, headers;
        if (model.format === "gemini") {
            body = {
                contents: history.map(m => ({
                            role: m.role === "assistant" ? "model" : "user",
                            parts: AiImages.geminiParts(m.content, (m.images ?? []).map(p => CUtils.fileDataUrl(p)))
                        })),
                system_instruction: {
                    parts: [
                        {
                            text: systemPrompt
                        }
                    ]
                },
                generationConfig: {
                    temperature
                }
            };
            headers = {
                "x-goog-api-key": key
            };
        } else {
            body = {
                model: model.model,
                stream: true,
                temperature,
                messages: [
                    {
                        role: "system",
                        content: systemPrompt
                    },
                    ...history.map(m => ({
                                role: m.role,
                                content: AiImages.openaiContent(m.content, (m.images ?? []).map(p => CUtils.fileDataUrl(p)))
                            }))]
            };
            headers = key ? {
                Authorization: `Bearer ${key}`
            } : {};
        }
        // Custom providers can name their own key header (e.g. Azure's "api-key") and add fixed headers
        if (model.keyHeader && key)
            headers = {
                [model.keyHeader]: model.keyPrefix + key
            };
        headers = Object.assign({}, model.headers ?? {}, headers);

        const index = messages.length;
        messages = [...messages,
            {
                role: "assistant",
                content: "",
                model: model.name,
                done: false
            }
        ];

        let raw = ""; // Non-SSE output, i.e. an error body
        reply = Requests.stream(model.endpoint, JSON.stringify(body), line => {
            if (!line.startsWith("data:")) {
                raw += line;
                return;
            }
            const data = line.slice(5).trim();
            if (data === "[DONE]")
                return;
            try {
                const json = JSON.parse(data);
                const chunk = model.format === "gemini" ? (json.candidates?.[0]?.content?.parts ?? []).map(p => p.text ?? "").join("") : json.choices?.[0]?.delta?.content ?? "";
                const error = json.error?.message;
                appendTo(index, error ? `\n\n**${Tr.tr("Error")}**: ${error}` : chunk);
            } catch (e) {
                raw += data;
            }
        }, (error, status) => {
            if (root.reply === null) { // Stopped by the user
                finish(index);
                return;
            }
            if (error || !messages[index]?.content) {
                let detail = raw;
                try {
                    const json = JSON.parse(raw);
                    detail = (Array.isArray(json) ? json[0] : json)?.error?.message ?? raw;
                } catch (e) {}
                appendTo(index, `**${Tr.tr("Error")}${status ? ` ${status}` : ""}**: ${detail || error || Tr.tr("empty response")}`);
                if (status === 400 || status === 401 || status === 403)
                    addKeyAdvice(model);
            }
            finish(index);
        }, headers);
    }

    function appendTo(index: int, text: string): void {
        if (!text || !messages[index])
            return;
        const next = [...messages];
        next[index] = Object.assign({}, next[index], {
            content: next[index].content + text
        });
        messages = next;
    }

    function finish(index: int): void {
        reply = null;
        if (!messages[index])
            return;
        const next = [...messages];
        next[index] = Object.assign({}, next[index], {
            done: true
        });
        messages = next;
    }

    // Runs a CLI agent headless for the last user message, resuming its session from earlier turns
    function requestCli(model: var): void {
        const backend = cliBackends[model.backend];
        const last = messages[messages.length - 1];
        const prompt = AiImages.cliPrompt(backend.format ?? "text", last.content, last.images ?? []);
        const session = cliSessions[model.backend];
        const home = Quickshell.env("HOME");
        const dir = GlobalConfig.ai.cliWorkingDir.replace(/^~(?=\/|$)/, home) || home;

        const index = messages.length;
        messages = [...messages,
            {
                role: "assistant",
                content: "",
                model: model.name,
                done: false
            }
        ];
        cliRun = {
            index,
            backend: model.backend,
            binary: backend.command[0],
            format: backend.format ?? "text",
            raw: "",
            stderr: "",
            exitCode: null,
            streamed: false,
            tools: {}
        };
        cliProc.command = CliStream.buildCommand(backend, prompt, session);
        cliProc.workingDirectory = dir;
        // Set before starting: a binary that fails to start finishes the run synchronously
        reply = {
            abort: () => cliProc.running = false
        };
        cliProc.running = true;
    }

    // One line of CLI output -> chat text, session id, tool use and errors
    function handleCliLine(line: string): void {
        const run = cliRun;
        // After stop or /clear the rest of the output is dropped, so a cleared session isn't brought back
        if (!run || reply === null || !line.trim())
            return;
        if (run.format === "text") {
            appendTo(run.index, `${line}\n`);
            return;
        }
        const out = CliStream.parseLine(run.format, line, run.tools);
        if (!out) {
            run.raw += `${line}\n`;
            return;
        }
        if (out.session && cliSessions[run.backend] !== out.session)
            cliSessions = Object.assign({}, cliSessions, {
                [run.backend]: out.session
            });
        appendTo(run.index, out.text);
        if (out.text)
            run.streamed = true;
        if (out.tool)
            appendTo(run.index, `\n\n*${Tr.tr("Using %1").arg(out.tool)}*\n\n`);
        // The final answer repeats the streamed text, so only use it when nothing streamed
        if (out.final && !run.streamed)
            appendTo(run.index, out.final);
        if (out.error)
            appendTo(run.index, `\n\n**${Tr.tr("Error")}**: ${out.error}`);
    }

    function finishCli(): void {
        const run = cliRun;
        cliRun = null;
        if (!run)
            return;
        if (root.reply !== null && messages[run.index]?.content && run.exitCode) {
            appendTo(run.index, `\n\n**${Tr.tr("Error")} ${run.exitCode}**: ${run.stderr.trim().slice(-1500) || Tr.tr("the agent exited early")}`);
        } else if (root.reply !== null && !messages[run.index]?.content) {
            let detail;
            if (run.exitCode === null)
                detail = Tr.tr("`%1` could not be started. Is it installed and on your PATH?").arg(run.binary);
            else
                detail = (run.stderr || run.raw).trim().slice(-1500) || Tr.tr("`%1` gave no answer. Run it once in a terminal to log in.").arg(run.binary);
            appendTo(run.index, `**${Tr.tr("Error")}${run.exitCode ? ` ${run.exitCode}` : ""}**: ${detail}`);
        }
        finish(run.index);
    }

    function refreshOllama(): void {
        const base = GlobalConfig.ai.ollamaEndpoint.replace(/\/+$/, "");
        if (!base) {
            ollamaModels = [];
            return;
        }
        Requests.get(`${base}/api/tags`, text => {
            try {
                ollamaModels = JSON.parse(text).models.map(m => `ollama:${m.name}`);
            } catch (e) {
                ollamaModels = [];
            }
        }, () => ollamaModels = []);
    }

    Component.onCompleted: {
        keyLookup.running = true;
        refreshOllama();
        cliLookup.running = true;
    }

    onCliBackendsChanged: {
        // Restarts a lookup that is still running, so it checks the new list
        cliLookup.running = false;
        cliLookup.running = true;
    }

    Connections {
        function onOllamaEndpointChanged(): void {
            root.refreshOllama();
        }

        target: GlobalConfig.ai
    }

    Process {
        id: cliProc

        stdout: SplitParser {
            onRead: line => root.handleCliLine(line)
        }
        stderr: SplitParser {
            onRead: line => {
                if (root.cliRun)
                    root.cliRun.stderr = `${root.cliRun.stderr}${line}\n`.slice(-4000);
            }
        }
        onExited: code => {
            if (root.cliRun)
                root.cliRun.exitCode = code;
        }
        // Also fires when the binary failed to start, which emits no exited signal
        onRunningChanged: if (!running)
            root.finishCli()
    }

    // Which CLI agent binaries are on PATH, for the /model list
    Process {
        id: cliLookup

        command: ["sh", "-c", "for c; do command -v -- \"$c\" >/dev/null && echo \"$c\"; done", "sh", ...new Set(Object.values(root.cliBackends).map(b => b.command[0]))]
        stdout: StdioCollector {
            onStreamFinished: root.installedClis = text.split("\n").filter(c => c)
        }
    }

    Process {
        id: keyLookup

        command: ["secret-tool", "lookup", "application", "caend", "type", "ai-keys"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.apiKeys = text.trim() ? JSON.parse(text) : {};
                } catch (e) {
                    console.warn("[Ai] Keyring entry is not valid JSON, ignoring it");
                }
                root.keysLoaded = true;
            }
        }
    }

    Process {
        id: keyStore

        command: ["secret-tool", "store", "--label=caend AI keys", "application", "caend", "type", "ai-keys"]
        onRunningChanged: {
            if (!running)
                return;
            write(JSON.stringify(root.apiKeys));
            stdinEnabled = false; // Closes stdin so secret-tool saves
        }
    }

    FileView {
        id: osRelease

        readonly property string prettyName: text().match(/^PRETTY_NAME="?([^"\n]*)"?/m)?.[1] ?? "Linux"

        path: "/etc/os-release"
    }
}
