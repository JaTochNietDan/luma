# Verification record — 0.1.3 preview

Verified on the development Mac:

- 20 automated tests pass: seven Rust, five search/cache integration, and eight native application tests. Real Apple sentence embeddings ran successfully.
- Native regression tests cover Return while search is pending, repeated TextField commit values, preserving displayed rows during search, disabled commands, and Cmd+A selection in an actual AppKit text editor.
- A 5,000-command test deliberately stalls the embedding factory for two seconds. Text indexing/results are required within one second, and a typed `new tab` query within 500 ms. Locally the fixture completed in about 39 ms and the query emitted its result in about 0.3 ms. These measurements exclude real Accessibility scanning and SwiftUI rendering; they establish that text search does not wait for NLP.
- Refresh never publishes an empty result list; a regression test checks the published updates. Loading shows one early snapshot and the final scan, avoiding per-batch dimming and reordering.
- Cached reopen shows rows synchronously without a second menu scan. A fresh embedding provider reads persisted vectors without regenerating them. Incremental vector updates preserve text search.
- `cargo clippy --all-targets -- -D warnings`, formatting, and whitespace checks pass.
- The signed bundle passes its new `--check-updater` startup validation. This caught and prevents recurrence of the missing Sparkle archive-verification setting.
- Developer ID signing uses hardened runtime. The 0.1.3 bundle passed Apple notarization, stapling/validation, and Gatekeeper assessment.
- The rendered native preview was reviewed after the app-picker change. It uses sample commands rather than private app menus.

Live checks completed on November 27, 2026:

- Accessibility onboarding displayed correctly. The user approved permission and authenticated the macOS prompt; System Settings showed Luma enabled.
- Luma read real app menus. The user confirmed the physical Control + Option + Space shortcut opened the correct TextEdit context.
- Initial live testing found Return and Cmd+A bugs. After the fixes, the user confirmed both Cmd+A selection and Return opening About TextEdit worked.
- The large Safari menu exposed slow eager embedding generation and a separate SwiftUI identity bug that retained stale rows. After separating queues, caching vectors, and using command identity consistently for list rows and scrolling, live Safari searches over more than 1,100 commands showed New Tab first for `new tab` and Show Downloads first after replacing the query with `downloads`. This is a functional live check, not a measured end-to-end latency benchmark.

The final 0.1.3 build also passed a live Brave search/refresh check: Refresh updated the result count while retaining the same visible row elements.

Remaining preview checks:

- Precisely measured cold-open and cached-reopen latency in Safari.
- Broader VoiceOver, Spaces/displays, and application compatibility coverage.
- Interactive-session idle CPU measurement for the latest build and full Sparkle installation from an older working version. Version 0.1.0 has a broken updater and requires a manual download.

Historical measurements for 0.1.0: Rust ranking averaged about 0.71 ms over 2,000 commands × 512 dimensions; a 15-second locked-session demo idle sample reported 0.0% CPU with unchanged cumulative CPU time. These are limited measurements, not guarantees for the latest version or every app.
