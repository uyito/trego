#!/usr/bin/env bash
# Build command for the QA preview static site on Render (free tier).
# Render has no Flutter, so fetch the pinned SDK, then build the QA entry.
set -euo pipefail
FLUTTER_DIR="${HOME}/flutter-3.38.9"
if [ ! -x "${FLUTTER_DIR}/bin/flutter" ]; then
  git clone --depth 1 --branch 3.38.9 https://github.com/flutter/flutter.git "${FLUTTER_DIR}"
fi
export PATH="${FLUTTER_DIR}/bin:${PATH}"
flutter config --no-analytics >/dev/null
flutter --disable-analytics >/dev/null 2>&1 || true
flutter pub get
flutter build web --release -t tool/qa_preview/main.dart
# Not for search engines: this is a test copy.
printf 'User-agent: *\nDisallow: /\n' > build/web/robots.txt
sed -i 's#<head>#<head><meta name="robots" content="noindex, nofollow">#' build/web/index.html
