#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Reuse the Sparkle distribution managed by mise instead of downloading a second copy.
if [[ ! -d .deps/Sparkle.xcframework ]]; then
  mkdir -p .deps
  xcodebuild -create-xcframework -framework "$(mise where github:sparkle-project/Sparkle)/Sparkle.framework" -output "$PWD/.deps/Sparkle.xcframework"
fi
