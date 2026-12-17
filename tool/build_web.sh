#!/usr/bin/env bash
set -euo pipefail
if ! command -v flutter >/dev/null; then
  sdk="$(mktemp -d)/flutter"
  git clone --depth 1 --branch "${FLUTTER_REF:-stable}" https://github.com/flutter/flutter.git "$sdk"
  export PATH="$sdk/bin:$PATH"
fi
export CI=true
flutter --version
flutter pub get
flutter build web --release --no-web-resources-cdn
node tool/offline.cjs
