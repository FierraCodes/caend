# CLI agents in the AI sidebar

The AI sidebar can talk to command-line agents instead of an HTTP API. caend ships presets for
[Claude Code](https://code.claude.com/docs/en/headless) (`claude`), [Antigravity](https://antigravity.google/docs/cli/headless) (`agy`)
and Gemini CLI (`gemini`). Installed ones show up in `/model` as `cli:claude`, `cli:agy` and `cli:gemini`.

- Log in once by running the CLI in a terminal. caend never sees your credentials.
- Each message runs the CLI headless and streams its answer into the chat. Follow-up messages resume the same
  CLI session, so the agent keeps its context. `/clear` starts a new one.
- The agent runs in `$HOME`, or in `ai.cliWorkingDir`.
- The stop button sends SIGTERM to the agent.

## Permissions

By default an agent can only answer: tools that need approval (editing files, running commands) are denied,
since the sidebar can't show approval prompts. To let one agent act on its own, set `fullAccess` on it:

```json
{
    "ai": {
        "cliBackends": [{ "id": "claude", "fullAccess": true }],
        "cliWorkingDir": "~/projects"
    }
}
```

This passes `--dangerously-skip-permissions` (claude, agy) or `--approval-mode=yolo` (gemini). Only do this for
a working directory you are happy for the agent to change.

## Custom agents

An entry with a new `id` adds an agent; one with a preset's `id` overrides only the fields it gives.

| Field | Meaning |
| --- | --- |
| `name` | Shown in the sidebar header |
| `command` | Binary and arguments. `{PROMPT}` is replaced by the message; without it `-- <message>` is appended |
| `resume` | Arguments added after the binary from the second message on. `{SESSION}` is the session id |
| `format` | `claude`, `agy`, `gemini` (their `stream-json` output), or `text` (plain stdout, no sessions) |
| `fullAccess` | `true` adds `fullAccessArgs` after the binary |

```json
{ "id": "aider", "name": "Aider", "command": ["aider", "--yes-always", "--no-pretty", "--message", "{PROMPT}"], "format": "text" }
```

## Known issues

- `agy -p` can print nothing when its output is not a terminal on some versions
  ([antigravity-cli#76](https://github.com/google-antigravity/antigravity-cli/issues/76)). caend already closes
  its stdin, the maintainer's suggested fix. If answers stay empty, update agy.
- The shell's PATH is used to find the binary. If the CLI lives in `~/.local/bin` (claude's native installer)
  and your compositor session doesn't have that on PATH, use the full path, e.g.
  `{ "id": "claude", "command": ["/home/you/.local/bin/claude", ...] }`, or add it to your session PATH.
- A CLI agent only sees its own session, not messages sent to other models earlier in the chat.
