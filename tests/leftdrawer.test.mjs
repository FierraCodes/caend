// node tests/leftdrawer.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const load = (file, names) => {
    const src = readFileSync(new URL(`../utils/scripts/${file}`, import.meta.url), "utf8").replace(".pragma library", "");
    return new Function(`${src}; return { ${names} };`)();
};

// Translator
const T = load("translate.js", "languages, nameOf, fromLocale, buildUrl, parse");
assert.equal(T.fromLocale("en_US"), "en");
assert.equal(T.fromLocale("zh_TW"), "zh-TW");
assert.equal(T.fromLocale("he_IL"), "iw");
assert.equal(T.fromLocale("xx_YY"), "en");
assert.equal(T.nameOf("ja"), "Japanese");
assert.match(T.buildUrl("auto", "en", "a b&c"), /sl=auto&tl=en&q=a%20b%26c$/);
assert.deepEqual(T.parse(JSON.stringify([[["Hello ", "Hallo ", null], ["world", "Welt", null]], null, "de"])), { text: "Hello world", detected: "de" });
assert.equal(T.parse("<html>"), null);

// Booru
const B = load("booru.js", "providers, buildUrl, parse");
assert.equal(B.buildUrl("yandere", "cat  rating:e", 2, 20, false), "https://yande.re/post.json?tags=cat%20rating%3As&limit=20&page=2");
assert.equal(B.buildUrl("konachan", "", 1, 10, false), "https://konachan.net/post.json?tags=rating%3As&limit=10&page=1");
assert.equal(B.buildUrl("konachan", "", 1, 10, true), "https://konachan.com/post.json?tags=&limit=10&page=1");
assert.equal(B.buildUrl("danbooru", "cat", 1, 5, false), "https://danbooru.donmai.us/posts.json?tags=cat%20rating%3Ag&limit=5&page=1");

const moe = JSON.stringify([
    { id: 1, preview_url: "p1", sample_url: "s1", file_url: "f1", width: 10, height: 20, rating: "s", tags: "a b" },
    { id: 2, preview_url: "p2", sample_url: "s2", file_url: "f2", rating: "e", tags: "" },
    { id: 3, rating: "s" }
]);
const safe = B.parse("yandere", moe, false);
assert.equal(safe.length, 1);
assert.equal(safe[0].sample, "s1");
assert.equal(safe[0].postUrl, "https://yande.re/post/show/1");
assert.equal(B.parse("yandere", moe, true).length, 2);

const dan = JSON.stringify([{ id: 9, preview_file_url: "p", large_file_url: "l", file_url: "f", rating: "g", tag_string: "x", image_width: 1, image_height: 2 }, { id: 10, rating: "g" }, { id: 11, preview_file_url: "p", rating: "s" }]);
const d = B.parse("danbooru", dan, false);
assert.equal(d.length, 1);
assert.equal(d[0].sample, "l");
assert.equal(d[0].postUrl, "https://danbooru.donmai.us/posts/9");
assert.equal(B.parse("danbooru", dan, true).length, 2);
assert.deepEqual(B.parse("danbooru", "{\"success\":false}", false), []);

console.log("leftdrawer tests passed");

// AI images
const I = load("aiimages.js", "openaiContent, geminiParts, cliPrompt");
assert.equal(I.openaiContent("hi", []), "hi");
assert.equal(I.openaiContent("hi", [""]), "hi");
assert.deepEqual(I.openaiContent("hi", ["data:image/png;base64,QUJD"]), [{ type: "text", text: "hi" }, { type: "image_url", image_url: { url: "data:image/png;base64,QUJD" } }]);
assert.deepEqual(I.geminiParts("hi", ["data:image/jpeg;base64,QUJD", ""]), [{ text: "hi" }, { inline_data: { mime_type: "image/jpeg", data: "QUJD" } }]);
assert.equal(I.cliPrompt("claude", "hi", []), "hi");
assert.equal(I.cliPrompt("gemini", "hi", ["/a b.png"]), "hi\n\n@/a\\ b.png");
assert.match(I.cliPrompt("claude", "hi", ["/a.png"]), /\/a\.png$/);
console.log("aiimages tests passed");
