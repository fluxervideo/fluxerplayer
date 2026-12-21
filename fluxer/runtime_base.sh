#!/usr/bin/env bash
# La «base» de una compilación de Android: una huella de todo lo que no es
# código Dart ni sus archivos (la versión de Flutter, android/, las librerías
# de pubspec.lock y las partes de Android de packages/). Dos versiones con la
# misma base solo se diferencian en el código de la app, y la nueva se puede
# usar sin reinstalar el APK (android/.../org/fluxer/FluxerRuntime.kt).
#
# Ante la duda, que cambie: el único coste es que esa versión se instala como
# siempre. Se ejecuta después de apply_branding.py y de flutter pub get.
#
# Uso: FLUXER_RUNTIME_BASE="$(fluxer/runtime_base.sh)" flutter build apk ...
set -euo pipefail
cd "$(dirname "$0")/.."

native_packages=()
for p in packages/*/; do
  [ -d "${p}android" ] && native_packages+=("${p%/}")
done

{
  flutter --version --machine | python3 -c \
    'import json,sys; d=json.load(sys.stdin); print(d["frameworkVersion"], d["engineRevision"])'
  sha256sum pubspec.lock
  # El contenido de ahora (con la marca aplicada), no el de git.
  git ls-files -z android "${native_packages[@]}" \
    | grep -zvE '^packages/[^/]+/(lib|test|ios|macos|linux|windows|web|example)/' \
    | sort -z \
    | xargs -0 sha256sum
} | sha256sum | cut -c1-16 | sed 's/^/b/'
