#!/usr/bin/env bash
# Instala Flutter y compila la web (lo usan Render y Vercel; sus imágenes de build no traen Flutter).
# Variables: API_BASE_URL (URL del backend), FLUTTER_VERSION (opcional).
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.1}"
FLUTTER_DIR="${FLUTTER_DIR:-$HOME/flutter-$FLUTTER_VERSION}"
export PATH="$FLUTTER_DIR/bin:$PATH"

case "${1:-}" in
  install)
    if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
      git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_DIR"
    fi
    git config --global --add safe.directory "$FLUTTER_DIR"
    flutter config --no-analytics --enable-web
    flutter pub get
    ;;
  build)
    if [ -z "${API_BASE_URL:-}" ]; then
      echo "AVISO: API_BASE_URL no está definida. La app se publicará en modo sin conexión." >&2
    fi
    flutter build web --release --dart-define=API_BASE_URL="${API_BASE_URL:-}"
    ;;
  *)
    echo "Uso: $0 install|build" >&2
    exit 1
    ;;
esac
