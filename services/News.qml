pragma Singleton

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n

// RSS/Atom reader for the left drawer's News page. Fetches only when asked (the page asks when it
// opens), and skips the fetch if the last one is newer than news.refreshMinutes.
Singleton {
    id: root

    readonly property var conf: GlobalConfig.ai.news
    readonly property var feeds: (conf.feeds ?? []).filter(f => f?.url && f.enabled !== false)

    // [{ title, link, date, summary, image, feed }], newest first
    property list<var> items: []
    property var errors: ({}) // feed name -> error string
    property int pending
    property real lastFetch
    readonly property bool loading: pending > 0

    function feedName(feed: var): string {
        return feed.name || feed.url;
    }

    function ensureFresh(): void {
        if (!loading && Date.now() - lastFetch > Math.max(1, conf.refreshMinutes) * 60000)
            refresh();
    }

    function refresh(): void {
        if (loading)
            return;
        const feeds = root.feeds;
        lastFetch = Date.now();
        if (feeds.length === 0) {
            items = [];
            errors = {};
            return;
        }

        const collected = [];
        const errs = {};
        pending = feeds.length;

        const done = () => {
            if (--pending > 0)
                return;
            collected.sort((a, b) => b.date - a.date);
            items = collected;
            errors = errs;
        };

        for (const feed of feeds) {
            const name = feedName(feed);
            Requests.get(feed.url, text => {
                const parsed = FeedParser.parse(text);
                const list = parsed.items.slice(0, Math.max(1, conf.maxItemsPerFeed));
                if (list.length === 0)
                    errs[name] = Tr.tr("No items");
                for (const item of list)
                    collected.push(Object.assign(item, {
                        feed: name
                    }));
                done();
            }, err => {
                errs[name] = err;
                done();
            }, {
                // Some hosts (e.g. Reddit) refuse Qt's default agent
                "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) caelestia-shell"
            });
        }
    }

    // Feed list edits make the next open refetch
    onFeedsChanged: lastFetch = 0
}
