# Left drawer

The drawer on the left screen edge (`AI sidebar | bar | windows`) has pages, picked with the tabs
along its top or Ctrl+PageUp / Ctrl+PageDown. It opens with the `aichat` shortcut, or on hover when
`ai.showOnHover` is on, and `ai.enabled` turns the whole drawer off.

| Page | What it does |
| --- | --- |
| Assistant (`ai`) | AI chat, see [ai-cli.md](ai-cli.md) for CLI agents |
| Notes (`notes`) | Quick notes; paste (Ctrl+V), drop or pick images into a note |
| Translator (`translator`) | Translates as you type through Google Translate's web endpoint (no key) |
| Anime (`anime`) | Searches yande.re, Konachan or Danbooru by tags |
| News (`news`) | Headlines from your RSS/Atom feeds |

Everything is editable in Settings → Panels → Left drawer, or in `shell.json`:

```json
"ai": {
    "pages": [
        { "id": "ai", "enabled": true },
        { "id": "notes", "enabled": true },
        { "id": "translator", "enabled": true },
        { "id": "anime", "enabled": true },
        { "id": "news", "enabled": true }
    ],
    "translator": { "sourceLanguage": "auto", "targetLanguage": "auto", "delay": 400 },
    "booru": { "provider": "yandere", "limit": 20, "allowNsfw": false },
    "news": {
        "feeds": [
            { "name": "Hacker News", "url": "https://hnrss.org/frontpage" },
            { "name": "BBC World", "url": "https://feeds.bbci.co.uk/news/world/rss.xml" }
        ],
        "refreshMinutes": 30,
        "maxItemsPerFeed": 20
    }
}
```

- Page order follows `ai.pages`; set `enabled` to false to hide one.
- Notes live in `$XDG_STATE_HOME/caelestia/notes.json`; their images are copied to
  `$XDG_DATA_HOME/caelestia/notes/` and deleted with the note. Click an image to open it.
- Translator languages are Google codes (`en`, `ja`, `zh-CN`, ...). Target `auto` uses the shell language.
- Anime shows safe ratings only (Danbooru: general only) unless `allowNsfw` is true, and re-searches when you flip it (Konachan then switches from konachan.net
  to konachan.com). Click a picture to open the image, right click to open its post.
- News is fetched when the page opens and the last fetch is older than `refreshMinutes`; nothing runs in
  the background. Feeds can be RSS 2.0, RSS 1.0 or Atom, and a feed with `"enabled": false` is skipped.
