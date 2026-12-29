# Kagi News for Omarchy

A focused Kagi News reader in the Omarchy bar. Choose the categories you care about, move between them as tabs, and read Kagi's current limited briefing without opening a browser or entering an endless feed.

![The Kagi News panel showing Technology stories](preview.png)

## Features

- Native Omarchy bar widget and themed panel
- Latest Kagi News beta API
- Compact category chips with explicit removal, drag-to-reorder enabled tabs, and available-only search
- Up to 24 enabled category tabs with persistent ordering
- Up to 12 current story clusters per category
- Expandable structured briefings with summaries, highlights, perspectives, timelines, contextual sections, numbered citations, and source links
- Read stories marked with a checkmark and remembered across restarts
- Pointer and keyboard navigation
- Last-good data remains visible when a refresh fails
- No accounts, API keys, tracking, remote images, or telemetry

## Requirements

- Omarchy 4 with the Quattro shell plugin system
- `curl`
- Internet access to `https://news.kagi.com`

## Install

```bash
omarchy plugin add https://github.com/codefriendly/omarchy-kagi-news.git --enable
```

For local development, link this checkout at:

```text
~/.config/omarchy/plugins/codefriendly.kagi-news
```

Then rescan and enable it:

```bash
omarchy-shell shell rescanPlugins
omarchy plugin enable codefriendly.kagi-news
```

The shell does not pick up code changes through the symlink. After editing, restart it:

```bash
omarchy restart shell
```

## Use

Click the newspaper icon in the bar. Opening the panel checks Kagi's latest batch metadata. Previously visited categories appear immediately from a bounded in-memory cache; missing or stale categories update in the background without hiding cached stories. Middle-click forces a refresh without opening the panel.

Inside the panel:

- **Left/Right:** switch category tabs
- **Up/Down:** select a story
- **Enter:** expand or collapse the selected story
- **R:** force-refresh categories and the active briefing
- **S:** open or close category settings
- **Escape:** return from settings or close the panel

Expanding a story marks it as read. Click its checkmark to switch it between read and unread.

The Categories screen keeps enabled tabs visible above the search field. Use × to disable a tab, drag enabled chips to reorder them, and search the available list to add another category. At least one category remains enabled.

## Data, privacy, and security

The plugin contacts only the fixed `https://news.kagi.com` API origin to fetch public categories and story data. Selecting a source opens that publisher URL in your default browser. Publisher URLs are accepted only when they use HTTPS.

The plugin does not upload the complete enabled-category list. Opening the panel checks the latest category metadata; selecting an uncached or stale category sends that category's transient UUID in the request path. Up to 12 recently visited categories are cached only in memory and are discarded when the shell stops. Omarchy stores enabled-category preferences inline in `~/.config/omarchy/shell.json`. Removing the plugin disables and removes its source, but Omarchy may retain its settings entry according to the shell's normal plugin lifecycle.

Read stories are kept in `~/.local/state/omarchy/kagi-news/read.json` (under `$XDG_STATE_HOME` if set). The file holds only the IDs of the latest 500 stories marked as read, and is never sent anywhere. If it is missing, damaged, or larger than 64 KB, all stories show as unread.

Remote text is bounded and sanitized before rendering. Labels use plain text; briefing prose is HTML-escaped before the plugin inserts its own limited styled citation links. Responses, links, and identifiers are validated before use, and every opened URL is rechecked as HTTPS. Plugins run unsandboxed inside the long-lived Omarchy shell; review the source before enabling it.

See [SECURITY.md](SECURITY.md) for private vulnerability reporting.

## Kagi News attribution

News data is provided by [Kagi News](https://kite.kagi.com/) under the [Creative Commons Attribution-NonCommercial 4.0 International license](https://creativecommons.org/licenses/by-nc/4.0/). This plugin presents and truncates selected fields from Kagi's API for a native Omarchy interface. It is intended for non-commercial use.

Kagi News and Kagi are trademarks of their respective owner. This community plugin is not affiliated with or endorsed by Kagi.

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Validate

```bash
omarchy plugin validate .
node tests/test-news-model.mjs
qs_root=$(mktemp -d)
ln -s "${OMARCHY_PATH:-/usr/share/omarchy}/shell" "$qs_root/qs"
qmllint -I "$qs_root" ./*.qml
qmltestrunner -input tests -import "${OMARCHY_PATH:-/usr/share/omarchy}/shell"
git diff --check
```

## Remove

```bash
omarchy plugin remove codefriendly.kagi-news
```

If this was linked manually, this removes only the symlink and leaves your checkout in place.

Removing the plugin leaves the list of read stories behind. To delete it too:

```bash
rm -r "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/kagi-news"
```

## License

Plugin source is released under the [MIT License](LICENSE). Kagi News data remains subject to CC BY-NC 4.0 as described above.
