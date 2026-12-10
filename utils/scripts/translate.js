.pragma library

// Google Translate's public web endpoint (the one translate-shell uses), no key needed

const languages = [
    ["af", "Afrikaans"], ["sq", "Albanian"], ["ar", "Arabic"], ["hy", "Armenian"], ["az", "Azerbaijani"],
    ["eu", "Basque"], ["be", "Belarusian"], ["bn", "Bengali"], ["bs", "Bosnian"], ["bg", "Bulgarian"],
    ["ca", "Catalan"], ["zh-CN", "Chinese (Simplified)"], ["zh-TW", "Chinese (Traditional)"], ["hr", "Croatian"],
    ["cs", "Czech"], ["da", "Danish"], ["nl", "Dutch"], ["en", "English"], ["eo", "Esperanto"], ["et", "Estonian"],
    ["fil", "Filipino"], ["fi", "Finnish"], ["fr", "French"], ["gl", "Galician"], ["ka", "Georgian"],
    ["de", "German"], ["el", "Greek"], ["gu", "Gujarati"], ["ht", "Haitian Creole"], ["iw", "Hebrew"],
    ["hi", "Hindi"], ["hu", "Hungarian"], ["is", "Icelandic"], ["id", "Indonesian"], ["ga", "Irish"],
    ["it", "Italian"], ["ja", "Japanese"], ["jw", "Javanese"], ["kn", "Kannada"], ["kk", "Kazakh"],
    ["km", "Khmer"], ["ko", "Korean"], ["ku", "Kurdish"], ["lo", "Lao"], ["la", "Latin"], ["lv", "Latvian"],
    ["lt", "Lithuanian"], ["mk", "Macedonian"], ["ms", "Malay"], ["ml", "Malayalam"], ["mt", "Maltese"],
    ["mr", "Marathi"], ["mn", "Mongolian"], ["my", "Myanmar (Burmese)"], ["ne", "Nepali"], ["no", "Norwegian"],
    ["fa", "Persian"], ["pl", "Polish"], ["pt", "Portuguese"], ["pa", "Punjabi"], ["ro", "Romanian"],
    ["ru", "Russian"], ["sr", "Serbian"], ["si", "Sinhala"], ["sk", "Slovak"], ["sl", "Slovenian"],
    ["es", "Spanish"], ["sw", "Swahili"], ["sv", "Swedish"], ["ta", "Tamil"], ["te", "Telugu"], ["th", "Thai"],
    ["tr", "Turkish"], ["uk", "Ukrainian"], ["ur", "Urdu"], ["uz", "Uzbek"], ["vi", "Vietnamese"],
    ["cy", "Welsh"], ["yi", "Yiddish"], ["zu", "Zulu"]
].map(([code, name]) => ({ code, name }));

function nameOf(code) {
    return languages.find(l => l.code === code)?.name ?? code;
}

// Maps a locale like "en_US" or "zh_TW" to a supported language code
function fromLocale(locale) {
    const [lang, region] = (locale || "en").replace("-", "_").split("_");
    if (lang === "zh")
        return region === "TW" || region === "HK" ? "zh-TW" : "zh-CN";
    if (lang === "he")
        return "iw";
    return languages.some(l => l.code === lang) ? lang : "en";
}

function buildUrl(source, target, text) {
    return `https://translate.googleapis.com/translate_a/single?client=gtx&dt=t&sl=${encodeURIComponent(source || "auto")}&tl=${encodeURIComponent(target)}&q=${encodeURIComponent(text)}`;
}

// Returns { text, detected } or null
function parse(body) {
    let data;
    try {
        data = JSON.parse(body);
    } catch (e) {
        return null;
    }
    if (!Array.isArray(data) || !Array.isArray(data[0]))
        return null;
    return {
        text: data[0].map(chunk => chunk?.[0] ?? "").join(""),
        detected: typeof data[2] === "string" ? data[2] : ""
    };
}
