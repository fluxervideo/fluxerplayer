#!/usr/bin/env bash
# Del APK completo, uno por procesador (menos de la mitad de tamaño), para las
# actualizaciones desde la app. Mismo contenido y número de versión: solo se
# quitan las librerías de los demás procesadores y se vuelve a firmar.
#
# Acaban en .update y no en .apk a propósito: las versiones anteriores cogen el
# primer .apk que encuentran, y tiene que ser el completo.
#
# Uso: KS, KS_TYPE, KS_ALIAS, KS_PASS y KEY_PASS con la clave;
#      split_apk.sh FluxerPlayer_Android.apk <carpeta de salida>
set -euo pipefail
apk="$(realpath "$1")"
out="$(realpath "$2")"
tools="$(ls -d "${ANDROID_HOME:?}"/build-tools/* | sort -V | tail -1)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
signer() { "$tools/apksigner" verify --print-certs "$1" | grep -m1 -i 'certificate SHA-256'; }
badging() { "$tools/aapt2" dump badging "$1" | grep -m1 '^package:'; }

abis="$(unzip -Z1 "$apk" 'lib/*' | cut -d/ -f2 | sort -u)"
for abi in arm64-v8a armeabi-v7a; do
  grep -qx "$abi" <<<"$abis" || { echo "El APK no trae $abi"; exit 1; }
  cp "$apk" "$tmp/$abi.apk"
  others=()
  for other in $abis; do [ "$other" = "$abi" ] || others+=("lib/$other/*"); done
  [ ${#others[@]} -eq 0 ] || zip -q -d "$tmp/$abi.apk" "${others[@]}"
  "$tools/zipalign" -f 4 "$tmp/$abi.apk" "$tmp/$abi-aligned.apk"
  file="$out/FluxerPlayer_Android_$abi.update"
  "$tools/apksigner" sign --ks "$KS" --ks-type "${KS_TYPE:-PKCS12}" --ks-key-alias "$KS_ALIAS" \
    --ks-pass env:KS_PASS --key-pass env:KEY_PASS --v3-signing-enabled false --v4-signing-enabled false \
    --out "$file" "$tmp/$abi-aligned.apk"
  # Misma clave y misma versión que el completo, o Android no actualizaría.
  [ "$(signer "$file")" = "$(signer "$apk")" ] || { echo "$abi: otra firma"; exit 1; }
  [ "$(badging "$file")" = "$(badging "$apk")" ] || { echo "$abi: otra versión"; exit 1; }
  ls -l "$file"
done
