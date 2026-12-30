#!/usr/bin/env bash
# Prints the licences of what a released warmfront contains besides its own code.
set -euo pipefail
cd "$(dirname "$0")/.."
blood=$(dirname "$(find "${BLOOD_HOME:-$HOME/.blood}/toolchains" "${LOCALAPPDATA:-/none}/Programs/Blood" -name THIRD-PARTY-NOTICES.md 2> /dev/null | head -n 1)")
for f in vendor/tree-sitter/LICENSE vendor/tree-sitter/src/unicode/LICENSE vendor/tree-sitter-typescript/LICENSE vendor/tree-sitter-c-sharp/LICENSE \
  "$blood/LICENSE" "$blood/THIRD-PARTY-NOTICES.md" "$blood/UNICODE-LICENSE.txt" /usr/share/doc/musl-dev/copyright; do
  [[ -f $f ]] || { [[ $f == /usr/* ]] && continue; echo "no licence at $f" >&2; exit 1; }
  name=${f#"$blood"/}; [[ $name == "$f" ]] || name="Blood: $name"
  printf '==== %s\n\n' "${name#vendor/}"; cat "$f"; printf '\n\n'
done
