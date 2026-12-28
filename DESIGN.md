# Design

## Direction

A native Omarchy briefing panel: operationally dense enough to scan twelve stories, but intentionally finite and calm. It mirrors Kagi News's category-tab mental model without copying the website's chrome.

## Visual system

- Inherit colors, typography, spacing, borders, focus states, and corner treatment from `qs.Commons` and `qs.Ui`.
- Use one restrained accent through selected tabs, selected stories, and enabled-category rows.
- Keep remote content in plain-text surfaces with clear title, metadata, summary, and sources hierarchy.
- Avoid thumbnails and decorative cards; the finite story list is the interface's defining material.

## Layout

The bar icon opens a centered, screen-bounded keyboard panel. A compact action header leads into horizontally scrollable category tabs. The main reading region is a single vertical story list; expanding a row reveals a structured briefing with summary, highlights, perspectives, timeline, applicable context sections, and wrapping numbered source controls. Category settings replace the reading region in place and preserve the header/footer frame. Enabled categories appear first as wrapping chips in persisted tab order; an explicit × disables them and dragging visibly reorders them. Search sits below that fixed group and filters only the alphabetical wrapping list of available category chips, which enable on click. Only the available list scrolls, with a persistent scrollbar whenever it overflows.

## Interaction

Pointer and keyboard selection use the same visible state. Left/right switches tabs, up/down chooses stories, Enter expands, R force-refreshes, and S toggles settings. Opening the panel checks the latest Kagi batch; a bounded in-memory cache makes revisited tabs immediate and stale briefings update in place without hiding last-good content. Category order is persisted and restored. Expanding a story marks it read; its checkmark toggles that, and read stories use a filled checkmark and lighter title.

## Accessibility and safety

Externally derived labels remain `Text.PlainText`. Briefing prose is sanitized, HTML-escaped, and converted into controlled `Text.StyledText` containing only generated citation links; every activated URL is revalidated as HTTPS. State is not conveyed by color alone: selected and enabled controls change text weight or labels. Remote images remain intentionally absent.
