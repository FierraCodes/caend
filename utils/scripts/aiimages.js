.pragma library

// Builds image-bearing message content for the AI chat. dataUrls are "data:<mime>;base64,..." strings
// (empty ones, for unreadable files, are skipped).

function split(dataUrl) {
    const m = /^data:([^;,]+);base64,(.*)$/.exec(dataUrl || "");
    return m ? { mime: m[1], data: m[2] } : null;
}

// OpenAI-compatible chat content: plain string without images, parts array with them
function openaiContent(text, dataUrls) {
    const urls = (dataUrls || []).filter(u => split(u));
    if (urls.length === 0)
        return text;
    return [{ type: "text", text }, ...urls.map(url => ({ type: "image_url", image_url: { url } }))];
}

// Gemini parts
function geminiParts(text, dataUrls) {
    const parts = [{ text }];
    for (const url of dataUrls || []) {
        const d = split(url);
        if (d)
            parts.push({ inline_data: { mime_type: d.mime, data: d.data } });
    }
    return parts;
}

// CLI agents get file paths in the prompt: Gemini CLI reads "@path" references, others are told the paths
function cliPrompt(format, text, paths) {
    if (!paths || paths.length === 0)
        return text;
    if (format === "gemini")
        return `${text}\n\n${paths.map(p => `@${p.replace(/ /g, "\\ ")}`).join(" ")}`;
    return `${text}\n\nAttached image files (read them to see the images):\n${paths.join("\n")}`;
}
