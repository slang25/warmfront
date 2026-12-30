#!/usr/bin/env bash
# Runs draw.sh against a repository on disk and a stand-in for `gh`, and checks what it would post.
# Usage: action/test.sh path/to/warmfront
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
binary=$(realpath "$1")
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail() { echo "FAIL $1"; cat "$t/log"; exit 1; }

# a pull request of one commit, on a base that has moved on since
g() { git -C "$t/server/o/r" -c user.name=t -c user.email=t@example.com "$@"; }
mkdir -p "$t/server/o/r/src" "$t/bin" "$t/tmp"
g init -q -b main && g config uploadpack.allowAnySHA1InWant true
mkdir "$t/server/o/r/.warmfront"
echo '{"version":1,"repo":"r","layers":[{"id":"app","name":"App"}],"regions":[{"id":"src","name":"Source","layer":"app","blurb":"All of it.","paths":["**"]}]}' > "$t/server/o/r/.warmfront/map.json"
echo 'export function load() { return 1 }' > "$t/server/o/r/src/a.ts"
printf "import { load } from './a'\nload()\n" > "$t/server/o/r/src/b.ts"
g add -A && g commit -qm base && fork=$(g rev-parse HEAD)
g switch -qc change && echo 'export function load() { return 2 }' > "$t/server/o/r/src/a.ts" && g commit -qam change && head=$(g rev-parse HEAD)
g switch -q main && echo 1 > "$t/server/o/r/src/c.txt" && g add -A && g commit -qm later && base=$(g rev-parse HEAD)

cat > "$t/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" | tr '\n' ' ' >> "$T/log"; echo >> "$T/log"
case "$*" in
  *"/pulls/7") echo "{\"number\":7,\"title\":\"Fix <it>\",\"head\":{\"sha\":\"$HEAD\",\"repo\":{\"full_name\":\"$FROM\"}},\"base\":{\"sha\":\"$BASE\"}}" ;;
  *"/compare/"*) echo "$FORK" ;;
  *"/git/blobs"*) [[ $FROM == o/r ]] || { echo "HTTP 403" >&2; exit 1; }; cat > "$T/blob"; echo b10b ;;
  *"/git/trees"*) cat > "$T/tree"; echo 73ee ;;
  *"/git/commits"*) cat > /dev/null; echo c0de ;;
  *"PATCH"*"/git/refs/"*) [[ -n $MINE ]] ;;
  *"/git/refs"*) ;;
  *"graphql"*) echo "$MINE" ;;
  *"/comments"*) jq -r .body > "$T/body"; echo "https://example.com/c" ;;
  *) echo "unexpected: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$t/bin/gh"

draw() { # from, our comment's id
  : > "$t/log"; rm -f "$t/body"
  env PATH="$t/bin:$PATH" T="$t" HEAD="$head" BASE="$base" FORK="$fork" FROM="$1" MINE="$2" GH_TOKEN=secret RUNNER_TEMP="$t/tmp" \
    GITHUB_SERVER_URL="file://$t/server" GITHUB_REPOSITORY=o/r WARMFRONT_PR=7 WARMFRONT_MAP=.warmfront/map.json WARMFRONT_BINARY="$binary" WARMFRONT_HOME=x/y \
    "$here/draw.sh" > "$t/out" 2>&1 || { cat "$t/out"; fail "draw.sh stopped"; }
}

draw o/r ""
grep -q "/raw/c0de/live.svg" "$t/body" || fail "the drawings are not linked"
grep -q "/o/r/pull/7/files#diff-072fc23b941d05af2383888f292b78e406e0e82a4a3f8ee698113dd9bcc79e5f" "$t/blob" || fail "the changed file does not open its diff"
grep -q "1 file changed" "$t/body" || fail "the change is counted from the wrong commit"
grep -q "src/b.ts" "$t/body" || fail "the file that uses the change is not listed"
grep -q "^api repos/o/r/issues/7/comments" "$t/log" || fail "no comment was made"
draw o/r 42
grep -q -- "-X PATCH repos/o/r/issues/comments/42" "$t/log" || fail "the comment was not updated"
draw someone/r ""
grep -q "comes from a fork" "$t/out" || fail "a fork is not explained"
grep -q secret "$t/log" && fail "the token was passed as an argument"
[[ -z $(ls -A "$t/tmp") ]] || fail "work was left behind"
echo "ok action"
