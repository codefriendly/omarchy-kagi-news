# Security policy

## Supported versions

Security fixes are provided for the latest release on the default branch.

## Report a vulnerability

Please use GitHub private vulnerability reporting for this repository. Do not include credentials, private news preferences, exploit details, or other sensitive information in a public issue.

Include the affected plugin version or commit, relevant Omarchy version, observed behavior, and safe reproduction steps.

## Security boundaries

This plugin runs unsandboxed inside the long-lived Omarchy shell. It fetches public JSON from a fixed Kagi HTTPS origin and can open validated HTTPS publisher links in the user's default browser. It writes one local state file holding the IDs of read stories, which is read with a 64 KB limit and validated when loaded. It does not request credentials, invoke privileged commands, load remote code, or render remote HTML or images. Remote prose is escaped before the plugin inserts its own bounded citation-link markup. Citation markup contains only a local numbered reference; validated publisher URLs remain in the structured source model and are resolved when activated.
