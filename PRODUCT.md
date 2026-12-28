# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Stack

Omarchy Quattro shell plugin built with QML/JavaScript and the installed Quickshell host APIs.

## Users

Omarchy users who want a short, intentional news briefing without opening a browser or entering an endless feed.

## Product Purpose

Provide a native Kagi News reader in the Omarchy bar. Users choose categories in settings, navigate those categories as tabs, and read Kagi's latest clustered summaries and sources.

## Positioning

The reader preserves Kagi News's limited-news-diet model: a small current batch per chosen category rather than a continuously loading feed.

## Operating Context

The plugin runs unsandboxed inside the long-lived Omarchy shell. It is opened from a bar widget, uses the public Kagi News beta API, follows the active Omarchy theme, and supports pointer and keyboard operation.

## Capabilities and Constraints

- Fetch the latest public Kagi News categories and up to 12 current stories per category.
- Preserve Kagi's editorial structure with bounded summary, highlights, perspectives, timeline, quote, context-specific sections, numbered citations, and sources.
- Let users enable, disable, search, and reorder category tabs.
- Persist category slugs and order through the plugin's Omarchy settings entry; refresh transient UUIDs from each latest category response.
- Remember the latest 500 read story IDs in a local state file.
- Cache up to 12 visited categories in memory, check batch metadata whenever the panel opens, and update stale active content without blanking it.
- Treat all remote text and links as untrusted.
- Use fixed Kagi HTTPS API origins, bounded requests, defensive parsing, and no remote images in the initial release.
- Content filters are planned but not part of the initial implementation.
- Kagi News data is CC BY-NC 4.0 and requires attribution; this plugin is intended for non-commercial use.

## Brand Commitments

Use the name “Kagi News” descriptively and retain visible “Powered by Kagi News” attribution. Match Omarchy's native visual language rather than reproducing Kagi's website styling.

## Evidence on Hand

- Kagi News list and settings screenshots supplied during product discovery.
- Official Kagi News API documentation and OpenAPI schema.
- Official Omarchy Quattro plugin manual and installed shell components.
- `kite-tui` as a reference for defensive fetching, while this plugin uses the newer JSON API.

## Product Principles

- A complete briefing, never an endless feed.
- Category choice is explicit, searchable, and persistent.
- Native Omarchy behavior and keyboard access come before ornamental fidelity.
- Remote content cannot become executable or rich-rendered content.
- Failure leaves the last useful state visible and explains the recovery action.

## Accessibility & Inclusion

All content remains available without color alone, remote text renders as plain text, and primary navigation supports keyboard and pointer input.
