.pragma library

// Booru search: request URLs and response normalising for the anime page.
// Moebooru (yande.re, konachan) and Danbooru JSON APIs, no keys needed.

const providers = {
    yandere: {
        name: "yande.re",
        format: "moebooru",
        base: () => "https://yande.re",
        postUrl: id => `https://yande.re/post/show/${id}`
    },
    konachan: {
        name: "Konachan",
        format: "moebooru",
        // konachan.net is the safe-for-work mirror
        base: nsfw => nsfw ? "https://konachan.com" : "https://konachan.net",
        postUrl: (id, nsfw) => `${nsfw ? "https://konachan.com" : "https://konachan.net"}/post/show/${id}`
    },
    danbooru: {
        name: "Danbooru",
        format: "danbooru",
        base: () => "https://danbooru.donmai.us",
        postUrl: id => `https://danbooru.donmai.us/posts/${id}`
    }
};

// Danbooru's "s" is "sensitive" (suggestive), so only "g" (general) counts as safe there
function safeRatings(format) {
    return format === "danbooru" ? ["g"] : ["s"];
}

function buildUrl(providerId, tags, page, limit, nsfw) {
    const provider = providers[providerId] ?? providers.yandere;
    let query = tags.trim().split(/\s+/).filter(t => t && !t.startsWith("rating:"));
    if (!nsfw)
        query.push(provider.format === "danbooru" ? "rating:g" : "rating:s");
    const params = `tags=${encodeURIComponent(query.join(" "))}&limit=${limit}&page=${page}`;
    const path = provider.format === "danbooru" ? "/posts.json" : "/post.json";
    return `${provider.base(nsfw)}${path}?${params}`;
}

// Returns [{ id, preview, sample, file, width, height, rating, tags, source, postUrl }]
function parse(providerId, text, nsfw) {
    const provider = providers[providerId] ?? providers.yandere;
    let data;
    try {
        data = JSON.parse(text);
    } catch (e) {
        return [];
    }
    if (!Array.isArray(data))
        return [];

    const allowed = safeRatings(provider.format);
    const out = [];
    for (const p of data) {
        let post;
        if (provider.format === "danbooru") {
            if (!p.preview_file_url)
                continue; // Deleted or gold-only posts come without urls
            post = {
                id: p.id,
                preview: p.preview_file_url,
                sample: p.large_file_url || p.file_url || p.preview_file_url,
                file: p.file_url || p.large_file_url,
                width: p.image_width,
                height: p.image_height,
                rating: p.rating,
                tags: p.tag_string ?? "",
                source: p.source ?? ""
            };
        } else {
            if (!p.preview_url)
                continue;
            post = {
                id: p.id,
                preview: p.preview_url,
                sample: p.sample_url || p.jpeg_url || p.file_url,
                file: p.file_url || p.jpeg_url,
                width: p.width,
                height: p.height,
                rating: p.rating,
                tags: p.tags ?? "",
                source: p.source ?? ""
            };
        }
        if (!nsfw && !allowed.includes(post.rating))
            continue;
        post.postUrl = provider.postUrl(post.id, nsfw);
        out.push(post);
    }
    return out;
}
