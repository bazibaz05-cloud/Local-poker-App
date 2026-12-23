#!/bin/bash
# Fabrique l'AppImage dans un conteneur ubuntu:22.04 vierge (voir README).
set -euo pipefail
version=${FLUTTER_VERSION:-3.50.3}
cd "$(dirname "$0")/../.."
linux/packaging/dependencies.sh
git config --global --add safe.directory "$PWD"
git config --global --add safe.directory /opt/flutter
[[ -d /opt/flutter ]] ||
  git clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git /opt/flutter
export PATH=/opt/flutter/bin:$PATH
flutter pub get
dart run tool/build_web.dart
flutter build linux --release
linux/packaging/appimage.sh
