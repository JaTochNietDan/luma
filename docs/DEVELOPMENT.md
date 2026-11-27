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

The app bundle is `dist/Luma.app`. Local builds are ad-hoc signed. Set `LUMA_SIGN_IDENTITY` to a Developer ID signing identity to build a distributable application. Accessibility permission is tied to the app’s identity/location, so keep a stable install in Applications.

## Architecture

- `rust/lib.rs`: normalized command index, fuzzy/token scoring, normalized float32 vectors, cosine similarity, favorites/recents ranking, bounded C ABI.
- `Sources/LumaCore`: Apple Natural Language embedding adapter, bounded text-to-vector cache, and Swift/Rust bridge. Embeddings stay in process.
- `Sources/Luma`: native SwiftUI/AppKit presentation, Accessibility access, hotkeys, and Apple service integration.
- `scripts`: packaging, icon generation, signing, notarization, and signed Sparkle appcast generation.

The Swift layer owns the native Apple objects; Rust owns the searchable index and ranking. This is a mixed-language native application, not an all-Rust UI. The C bridge has one serial worker owner and explicit string ownership. No webview runtime is embedded.

Menus are scanned only on palette invocation/refresh, with a depth limit, command cap, per-app AX messaging timeout, and scan deadline. No timer scans apps. Search is coalesced over 40 ms and outdated results cannot replace current ones. Apple embeddings are cached by command text (at most about 6,000 entries before pruning); normalized vectors and text are cached in Rust until the next index. Sparkle independently performs its periodic update checks.

## Verification

`mise run test` runs Rust tests plus Swift integration tests, including real Apple sentence embeddings when available. Rust tests cover fuzzy ranking, Unicode normalization, multi-token queries, vector dimension mismatch, semantic retrieval, index replacement, favorites, and malformed C bridge input.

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
