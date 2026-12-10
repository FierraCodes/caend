pragma Singleton

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import "../utils/scripts/booru.js" as BooruApi

// Image board search for the left drawer's Anime page. Results live here so they survive the
// drawer closing.
Singleton {
    id: root

    readonly property var conf: GlobalConfig.ai.booru
    readonly property var providers: Object.keys(BooruApi.providers).map(id => ({
                id,
                name: BooruApi.providers[id].name
            }))
    readonly property string provider: BooruApi.providers[conf.provider] ? conf.provider : "yandere"

    property string tags
    property list<var> posts: []
    property int page: 1
    property bool loading
    property bool exhausted
    property string error
    property int requestId

    function search(newTags: string): void {
        tags = newTags.trim();
        page = 1;
        posts = [];
        exhausted = false;
        fetch();
    }

    function more(): void {
        if (loading || exhausted || posts.length === 0)
            return;
        page++;
        fetch();
    }

    function fetch(): void {
        const id = ++requestId;
        const nsfw = conf.allowNsfw;
        const limit = Math.max(1, conf.limit);
        loading = true;
        error = "";
        Requests.get(BooruApi.buildUrl(provider, tags, page, limit, nsfw), text => {
            if (id !== requestId)
                return;
            loading = false;
            const got = BooruApi.parse(provider, text, nsfw);
            // Judge the end by the raw page size: a page can be fully filtered out with more to come
            let raw = 0;
            try {
                raw = JSON.parse(text).length ?? 0;
            } catch (e) {}
            exhausted = raw < limit;
            posts = [...posts, ...got];
        }, err => {
            if (id !== requestId)
                return;
            loading = false;
            error = err;
        }, {
            "User-Agent": "caelestia-shell"
        });
    }

    readonly property bool allowNsfw: conf.allowNsfw

    // Results were fetched for the old provider or rating filter, so fetch again
    onProviderChanged: if (posts.length > 0 || error)
        search(tags)
    onAllowNsfwChanged: if (posts.length > 0 || error || loading)
        search(tags)
}
