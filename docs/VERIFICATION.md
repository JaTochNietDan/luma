# Verification record — 0.1.0 preview

Verified locally on an Apple silicon Mac:

- Six Rust tests and four Swift integration tests pass. The real Apple sentence-embedding test ran and passed, rather than being skipped.
- `cargo clippy --all-targets -- -D warnings` and formatting checks pass.
- Release app builds, links the Rust static library and Sparkle 2.10.0, and contains its native dependencies.
- Native SwiftUI preview rendered through an offscreen NSHostingView and was visually reviewed. The checked-in preview uses example commands, not menus read from a user's apps.
- Developer ID signing with hardened runtime passes deep/strict verification.
- Apple notarization accepted; ticket stapled and validated. Gatekeeper assessment reports Notarized Developer ID.
- Sparkle appcast and update archive generated with the matching private Ed25519 key. Signed feed verified with Sparkle's verification tool.
- A 15-second idle sample of the signed preview process, after a five-second warm-up, reported 0.0% CPU and unchanged cumulative CPU time (0.32 seconds). This was in a locked desktop session with demo mode, not a real-app workload; it is a limited sanity check.
- Synthetic Rust ranking benchmark: approximately 0.71 ms per query over 2,000 commands × 512 dimensions, averaged over 100 searches. This excludes embedding generation, menu reading, serialization, and rendering.

Still pending before calling this a stable release:

- Live UI keyboard/focus checks and executing real app commands. The Mac was locked during automated UI inspection, so these could not be verified.
- Accessibility onboarding with the final signed identity, VoiceOver, multiple Spaces/displays, and Intel builds.
- Interactive-session idle CPU measurement and first/warm menu discovery latency.
- Full Sparkle installation from an older released version; this is the first release.

The initial GitHub release is intentionally labeled a preview. The checklist in DEVELOPMENT.md describes the remaining live checks.
