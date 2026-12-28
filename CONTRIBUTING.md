# Contributing

Thanks for helping improve Kagi News for Omarchy.

## Development setup

1. Use a current Omarchy Quattro installation.
2. Fork and clone the repository.
3. Link the checkout without replacing an existing plugin installation:

   ```bash
   ln -s "$PWD" ~/.config/omarchy/plugins/codefriendly.kagi-news
   omarchy-shell shell rescanPlugins
   omarchy plugin enable codefriendly.kagi-news
   ```

   If that target already exists, inspect it and preserve it instead of overwriting it.

4. The shell does not pick up code changes through the symlink. After editing, restart it:

   ```bash
   omarchy restart shell
   ```

Use `Commons.Color` for theme colors, not bare `Color`: Qt 6.12 has its own `Color` type that hides Omarchy's, and `qmllint` does not catch it.

## Validate changes

```bash
omarchy plugin validate .
node tests/test-news-model.mjs
qs_root=$(mktemp -d)
ln -s "${OMARCHY_PATH:-/usr/share/omarchy}/shell" "$qs_root/qs"
qmllint -I "$qs_root" ./*.qml
qmltestrunner -input tests -import "${OMARCHY_PATH:-/usr/share/omarchy}/shell"
git diff --check
```

Report unavailable or skipped checks rather than treating them as passed. Manually exercise loading, empty, offline, malformed-response, long-content, keyboard, restart, persistence, and recovery states relevant to the change.

## Security requirements

Plugins execute unsandboxed in the long-running Omarchy shell.

- Keep network origins fixed and HTTPS-only.
- Pass process commands as argument arrays; do not introduce a shell.
- Bound network time, response size, parsed collection sizes, and retries.
- Treat remote values as untrusted and render them with `Text.PlainText`.
- Validate values before they affect URLs, processes, paths, persistence, or resource loading.
- Do not add remote images, rich text, runtime downloads, or new host capabilities without documenting and reviewing the trust-boundary change.
- Prevent overlapping or stale asynchronous responses from replacing current state.
- Add regression tests for concrete parser and trust-boundary bugs.

Report vulnerabilities privately through GitHub private vulnerability reporting, not a public issue.

## Data licensing

Kagi News API data is CC BY-NC 4.0. Preserve the attribution in `README.md`, `THIRD_PARTY_NOTICES.md`, and the in-product “Powered by Kagi News” link. Do not use or distribute Kagi News data commercially without an appropriate license from Kagi.

## Pull requests

Keep changes focused, explain user-visible behavior and security-boundary changes, and include validation and manual-test results. Do not commit private screenshots, local state, API responses, credentials, or generated QML caches.
