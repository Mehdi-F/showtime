#!/usr/bin/env bash
# Turns the two signing secrets into a keystore file for Gradle.
# Tolerates what copy-pasting from a phone tends to add: spaces, line breaks,
# or some of the text around the value. Never prints the secrets, only what
# is wrong with them.
set -euo pipefail

out="$1"
expected=5756

if [ -z "${KEYSTORE_B64:-}" ] || [ -z "${KEYSTORE_PASSWORD:-}" ]; then
  echo "::error title=Signing key missing::Add the SHOWTIME_KEYSTORE_B64 and SHOWTIME_KEYSTORE_PASSWORD repository secrets, then re-run this workflow."
  exit 1
fi

squeezed=$(printf '%s' "$KEYSTORE_B64" | tr -d '[:space:]')
# The key itself is the long run of base64 characters.
key=$(printf '%s' "$squeezed" | grep -oE '[A-Za-z0-9+/]{1000,}={0,2}' | head -1 || true)
if [ "${#key}" -ne "$expected" ]; then
  echo "::error title=SHOWTIME_KEYSTORE_B64 incomplete::Expected $expected characters, found ${#key} (value pasted: ${#squeezed} characters)."
  exit 1
fi
printf '%s' "$key" | base64 -d > "$out"

password=$(printf '%s' "$KEYSTORE_PASSWORD" | tr -d '[:space:]')
echo "::add-mask::$password"
if ! STOREPASS="$password" keytool -list -keystore "$out" -storepass:env STOREPASS -alias showtime > /dev/null 2>&1; then
  echo "::error title=SHOWTIME_KEYSTORE_PASSWORD wrong::The key was read, but this password does not open it (${#password} characters pasted, 28 expected)."
  exit 1
fi

{
  echo "SHOWTIME_KEYSTORE=$out"
  echo "SHOWTIME_KEYSTORE_PASSWORD=$password"
} >> "$GITHUB_ENV"
echo "Signing key OK"
