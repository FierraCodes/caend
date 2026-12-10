// node tests/clistream.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const src = readFileSync(new URL("../utils/scripts/clistream.js", import.meta.url), "utf8").replace(".pragma library", "");
const C = new Function(`${src}; return { parseLine, buildCommand };`)();
const p = (format, obj, tools = {}) => C.parseLine(format, JSON.stringify(obj), tools);

// claude -p --output-format stream-json --include-partial-messages
assert.equal(p("claude", { type: "system", subtype: "init", session_id: "s1" }).session, "s1");
assert.equal(p("claude", { type: "stream_event", session_id: "s1", event: { type: "content_block_delta", delta: { type: "text_delta", text: "Hi" } } }).text, "Hi");
assert.equal(p("claude", { type: "stream_event", event: { type: "content_block_start", content_block: { type: "tool_use", name: "Bash" } } }).tool, "Bash");
assert.equal(p("claude", { type: "result", is_error: false, result: "Hi", session_id: "s1" }).final, "Hi");
assert.equal(p("claude", { type: "result", is_error: true, result: "Not logged in" }).error, "Not logged in");
assert.equal(C.parseLine("claude", "Some plain warning", {}), null);

// agy --output-format stream-json: tool steps stream several updates, reported once
const tools = {};
assert.equal(p("agy", { event: "init", conversation_id: "c1", init: {} }).session, "c1");
assert.equal(p("agy", { event: "step_update", step_update: { conversation_id: "c1", step_index: 1, step_type: "agent_response", state: "ACTIVE", text_delta: "Yo" } }).text, "Yo");
assert.equal(p("agy", { event: "step_update", step_update: { step_index: 2, step_type: "tool", state: "ACTIVE", tool_name: "run_command" } }, tools).tool, "run_command");
assert.equal(p("agy", { event: "step_update", step_update: { step_index: 2, step_type: "tool", state: "DONE", tool_name: "run_command" } }, tools).tool, "");
const agyResult = p("agy", { event: "result", result: { conversation_id: "c1", status: "ERROR", response: "", error: "quota" } });
assert.equal(agyResult.error, "quota");
assert.equal(agyResult.session, "c1");

// gemini --output-format stream-json
assert.equal(p("gemini", { type: "init", session_id: "g1", model: "x" }).session, "g1");
assert.equal(p("gemini", { type: "message", role: "assistant", content: "ok", delta: true }).text, "ok");
assert.equal(p("gemini", { type: "message", role: "user", content: "echo" }).text, "");
assert.equal(p("gemini", { type: "result", status: "error", error: { message: "bad" } }).error, "bad");

// Commands: resume and full access args go right after the binary, prompt fills its placeholder
const claude = { command: ["claude", "-p", "--", "{PROMPT}"], resume: ["--resume", "{SESSION}"], fullAccessArgs: ["--dangerously-skip-permissions"] };
assert.deepEqual(C.buildCommand(claude, "-h {SESSION}", ""), ["claude", "-p", "--", "-h {SESSION}"]);
assert.deepEqual(C.buildCommand({ ...claude, fullAccess: true }, "hi", "s1"), ["claude", "--resume", "s1", "--dangerously-skip-permissions", "-p", "--", "hi"]);
assert.deepEqual(C.buildCommand({ command: ["mycli", "ask"] }, "--yolo", "s1"), ["mycli", "ask", "--", "--yolo"]);

console.log("clistream ok");
