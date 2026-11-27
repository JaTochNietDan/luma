# Developing Luma

## Scope

The first release is a macOS menu-bar command palette: global hotkey, active-app Accessibility menu discovery, exact/fuzzy/semantic search, shortcuts, favorites, recents, keyboard navigation, permission onboarding, launch at login, and Sparkle updates. The design prioritizes a native interface and event-driven operation.

The initial release targets Apple silicon and macOS 13+. Arbitrary shortcut recording, per-app exclusions, multilingual semantic models, universal binaries, and dynamic submenu opening are follow-up work. Luma never opens a submenu automatically to trigger lazy population, because opening menus can change an app’s state.

## Build

Install mise and Xcode using your preferred approved setup. This project uses the existing Xcode Swift toolchain and pins Rust, GitHub CLI, and Sparkle through `mise.toml`. It does not use rustup auto-installation or Homebrew.

```sh
mise trust
mise install
mise run test
mise run bundle
mise run run
```

The app bundle is `dist/Luma.app`. Local builds are ad-hoc signed. Every bundle also runs `Luma --check-updater` to validate Sparkle startup configuration. Set `LUMA_SIGN_IDENTITY` to a Developer ID signing identity to build a distributable application. Accessibility permission is tied to the app’s identity/location, so keep a stable install in Applications.

## Architecture

- `rust/lib.rs`: normalized command index, fuzzy/token scoring, normalized float32 vectors, cosine similarity, favorites/recents ranking, bounded C ABI.
- `Sources/LumaCore`: Apple Natural Language embedding adapter, persistent binary float32 vector cache, and Swift/Rust bridge. Embeddings stay in process.
- `Sources/Luma`: native SwiftUI/AppKit presentation, Accessibility access, hotkeys, and Apple service integration.
- `scripts`: packaging, icon generation, signing, notarization, and signed Sparkle appcast generation.

The Swift layer owns the native Apple objects; Rust owns the searchable index and ranking. This is a mixed-language native application, not an all-Rust UI. Each Rust index has one serial search-queue owner and explicit string ownership. Vector batches cross the C bridge as float buffers rather than JSON. No webview runtime is embedded.

Menus are read on a separate Accessibility queue with breadth-first traversal, a depth limit, a 5,000-command cap, per-call messaging timeouts, and a five-second scan deadline. Partial text indexes reach the UI during scanning, so ordinary File/Edit/View commands appear ahead of deep history trees. Six in-memory app snapshots are cached for 30 seconds; Refresh bypasses the cache. Accessibility references are revalidated for title and enabled state before execution.

Text search has no debounce and no embedding/model initialization on its queue. The UI displays up to 200 results while Rust ranks the full indexed menu. A separate utility queue generates missing vectors in batches of eight, giving query embeddings a chance to run between batches. Semantic query refinement is coalesced over 80 ms and preserves the selected command. Background indexing triggers refinement only when the full index finishes, avoiding repeated row reordering. Menu scanning displays one early snapshot followed by the finished scan; refresh retains existing rows. A maximum of 8,192 command vectors are cached locally as binary float32 data under SHA-256 keys, partitioned by Apple's model revision and dimension. Search-query vectors are memory-only. Closing/deactivating the palette cancels outstanding menu and vector work and flushes changed vectors to disk. There is no background polling; Sparkle independently performs its periodic update checks.

## Verification

`mise run test` runs Rust tests plus Swift integration tests, including real Apple sentence embeddings when available. Tests cover fuzzy ranking, Unicode normalization, multi-token queries, vector dimension mismatch, incremental semantic indexing, cache persistence, index replacement, favorites, and malformed C bridge input. Native app regressions cover Return submission, text-binding commits, Cmd+A, disabled commands, and cached reopen. A 5,000-command test intentionally stalls the embedding factory for two seconds and requires text results before that stall ends.

```sh
mise exec -- cargo test --release benchmark_two_thousand_commands -- --nocapture
```

The initial local measurement was about 0.71 ms per Rust search over 2,000 synthetic commands with 512-dimensional vectors. This excludes AX discovery, sentence embedding generation, C-bridge serialization, and UI updates. It is not an end-to-end latency or idle CPU guarantee.

Render the actual SwiftUI preview without opening another app:

```sh
dist/Luma.app/Contents/MacOS/Luma --render-preview assets/preview.png
```

Manual acceptance checks before a stable release:

- Grant Accessibility to the signed app, then test Finder, TextEdit, Safari, and an Electron app.
- Open the palette by both shortcuts, type, navigate, execute a harmless command, and verify focus returns to the target app.
- Verify disabled commands cannot run, Escape dismisses, and reopening focuses search.
- Test revoked permissions, an app exiting, changed menus, and an app with no exposed commands.
- Verify VoiceOver navigation, light/dark appearance, reduced transparency, and multiple displays/Spaces.
- Measure idle CPU with the palette hidden and compare first/warm palette opens.
- Verify Sparkle’s check-for-updates UI and a full upgrade from a previous signed version.

## Release

See `scripts/release.sh`. It requires a Developer ID identity already in Keychain, an App Store Connect API key for notarization, and the private Sparkle Ed25519 key. Secrets stay outside the repository. The public verification key is bundled in Info.plist; feeds and archives are signed with its corresponding private key.

The appcast URL is `https://raw.githubusercontent.com/JaTochNietDan/luma/main/appcast.xml`. Release assets live on GitHub Releases. The appcast must not point at an asset until that asset is published. Commit the generated appcast only after release upload. Changing the Sparkle public key requires an intentional key-rotation plan.
