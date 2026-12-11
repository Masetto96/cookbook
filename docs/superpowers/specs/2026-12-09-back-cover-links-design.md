# Back cover: GitHub and Ko-fi links

**Why.** The back cover ("What is this?") should say where the app's code
lives and give friends and family an easy way to leave a tip, without
losing the feedback form.

**What.** A row of two outlined buttons under the feedback form, above the
logo: "Code on GitHub" (github.com/Masetto96/cookbook) and "Buy me a coffee"
(ko-fi.com/ricettario). On a narrow phone the second wraps under the first.
Labels in en/it/es/fr. Links open in the browser through the same
`openExternalLink` the recipe pages use, so tests can swap it out.

**Approaches considered.**
- Ko-fi (picked): no platform fee on one-off tips; givers need no account.
- Buy Me a Coffee: best-known brand, but takes 5%.
- GitHub Sponsors: givers need a GitHub account, which most users lack.
- PayPal.me: direct, but shows a personal name and doesn't read as a tip jar.

**Non-goals.** A GitHub brand icon (Flutter's set has none; a plain code icon
is used rather than adding an icon package). The new blurb text for the back
cover comes in a separate change.
