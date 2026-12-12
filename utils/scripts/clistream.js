.pragma library

// Parses one stdout line of a headless CLI agent into { text, tool, session, error, final }.
// format: "claude" (claude -p stream-json), "agy" (Antigravity stream-json), "gemini" (Gemini CLI stream-json).
// seenTools is a per-run object, so a tool step that streams several updates is reported once.
// Returns null when the line is not JSON.
function parseLine(format, line, seenTools) {
    let j;
    try {
        j = JSON.parse(line);
    } catch (e) {
        return null;
    }
    const out = { text: "", tool: "", session: "", error: "", final: "" };
    if (format === "claude") {
        out.session = j.session_id ?? "";
        const ev = j.event;
        if (j.type === "stream_event" && ev?.delta?.type === "text_delta")
            out.text = ev.delta.text ?? "";
        else if (j.type === "stream_event" && ev?.type === "content_block_start" && ev.content_block?.type === "tool_use")
            out.tool = ev.content_block.name ?? "tool";
        else if (j.type === "result" && j.is_error)
            out.error = j.result || j.subtype || "unknown error";
        else if (j.type === "result")
            out.final = j.result ?? "";
    } else if (format === "agy") {
        const step = j.step_update;
        const result = j.result;
        out.session = j.conversation_id ?? step?.conversation_id ?? result?.conversation_id ?? "";
        if (j.event === "step_update" && step?.step_type === "agent_response") {
            out.text = step.text_delta ?? "";
        } else if (j.event === "step_update" && step?.step_type === "tool" && !seenTools[step.step_index]) {
            seenTools[step.step_index] = true;
            out.tool = step.tool_name ?? step.tool_info?.name ?? "tool";
        } else if (j.event === "result") {
            out.error = result?.error?.message ?? (typeof result?.error === "string" ? result.error : "");
            out.final = result?.response ?? "";
        }
    } else if (format === "gemini") {
        out.session = j.session_id ?? "";
        if (j.type === "message" && j.role === "assistant")
            out.text = j.content ?? "";
        else if (j.type === "tool_use")
            out.tool = j.tool_name ?? j.name ?? "tool";
        else if (j.type === "result" && j.status === "error")
            out.error = j.error?.message ?? "unknown error";
    }
    return out;
}

// Full argv for one turn: binary, resume args (when a session exists), full access args, then the command's
// args with {PROMPT} filled in. Without the placeholder the prompt is appended after "--", so a message
// starting with "-" is never read as a flag.
function buildCommand(backend, prompt, session) {
    const args = backend.command.slice(1).map(a => a.split("{PROMPT}").join(prompt));
    if (!backend.command.some(a => a.includes("{PROMPT}")))
        args.push("--", prompt);
    const resume = session ? (backend.resume ?? []).map(a => a.split("{SESSION}").join(session)) : [];
    const full = backend.fullAccess ? backend.fullAccessArgs ?? [] : [];
    return [backend.command[0], ...resume, ...full, ...args];
}
