#!/usr/bin/env bash
# Draws a pull request and puts the drawing in one comment on it. Reads the pull request's commits
# as data: nothing in them is checked out or run.
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
server=${GITHUB_SERVER_URL:-https://github.com}
repo=$GITHUB_REPOSITORY
pr=$WARMFRONT_PR
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/warmfront.XXXXXX")
trap 'rm -rf "$work"' EXIT

stop() { echo "::error title=warmfront::$1"; exit 1; }
leave() { echo "::notice title=warmfront::$1"; exit 0; }

[[ $pr =~ ^[0-9]+$ ]] || stop "There is no pull request to draw. Run this on pull_request, or set pull-request."

warmfront=$WARMFRONT_BINARY
if [[ -z $warmfront ]]; then
  case "$(uname -sm)" in
    "Linux x86_64") arch=x64 ;;
    "Linux aarch64") arch=arm64 ;;
    *) stop "warmfront is released for Linux only, not $(uname -sm)." ;;
  esac
  version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' "$here/package.blood")
  warmfront=$work/warmfront
  archive=warmfront-linux-$arch.tar.gz
  gh release download "v$version" -R "$WARMFRONT_HOME" -p "$archive" -D "$work"
  gh attestation verify "$work/$archive" -R "$WARMFRONT_HOME" > /dev/null || stop "The downloaded warmfront was not built by $WARMFRONT_HOME."
  tar xzf "$work/$archive" -C "$work" warmfront
fi

gh api "repos/$repo/pulls/$pr" > "$work/pr.json"
head=$(jq -r .head.sha "$work/pr.json")
base=$(gh api "repos/$repo/compare/$(jq -r .base.sha "$work/pr.json")...$head?per_page=1" -q .merge_base_commit.sha)
title=$(jq -r '"\(.title) · #\(.number)"' "$work/pr.json")

# only the two commits compared; the token goes by environment, to stay out of the process list
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="http.$server/.extraheader"
GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')"
export GIT_CONFIG_VALUE_0
git init -q --bare "$work/repo"
git -C "$work/repo" fetch -q --no-tags --depth=1 "$server/$repo" "$head" "$base"

git -C "$work/repo" show "$head:$WARMFRONT_MAP" > "$work/map.json" 2> /dev/null ||
  leave "There is no map at $WARMFRONT_MAP yet. Run warmfront survey and have an agent draw one."

"$warmfront" render --repo "$work/repo" --base "$base" --head "$head" --map "$work/map.json" \
  --title "$title" --site "$server/$repo" --pull "$pr" --images "@images@" --out "$work/out"

# The drawings live in a commit of their own under refs/warmfront, which clones do not fetch. Each
# push replaces the last one.
blob() { jq -n --rawfile c "$work/out/$1" '{content: $c, encoding: "utf-8"}' | gh api "repos/$repo/git/blobs" --input - -q .sha; }
publish() {
  local light dark live tree commit
  light=$(blob light.svg) && dark=$(blob dark.svg) && live=$(blob live.svg) || return 1
  tree=$(jq -n --arg light "$light" --arg dark "$dark" --arg live "$live" \
    '{tree: ({"light.svg": $light, "dark.svg": $dark, "live.svg": $live} | to_entries | map({path: .key, mode: "100644", type: "blob", sha: .value}))}' |
    gh api "repos/$repo/git/trees" --input - -q .sha) || return 1
  commit=$(jq -n --arg tree "$tree" --arg m "warmfront: pull request $pr at $head" '{message: $m, tree: $tree, parents: []}' |
    gh api "repos/$repo/git/commits" --input - -q .sha) || return 1
  gh api -X PATCH "repos/$repo/git/refs/warmfront/pr-$pr" -f sha="$commit" -F force=true > /dev/null 2>&1 ||
    gh api "repos/$repo/git/refs" -f ref="refs/warmfront/pr-$pr" -f sha="$commit" > /dev/null || return 1
  echo "$commit"
}
if ! commit=$(publish 2> "$work/why"); then
  cat "$work/why" >&2
  # GitHub gives pull requests from forks a token that can only read
  if [[ $(jq -r '.head.repo.full_name // ""' "$work/pr.json") != "$repo" ]]; then leave "This pull request comes from a fork, whose token cannot post. See the README on forks."; fi
  stop "Could not store the drawings. The job needs contents: write and pull-requests: write."
fi

sed "s|@images@|$server/$repo/raw/$commit|g" "$work/out/comment.md" > "$work/body.md"

# one comment, ours, however often the pull request is pushed to
mine=$(gh api graphql --paginate -F number="$pr" -f owner="${repo%/*}" -f name="${repo#*/}" -f query='
  query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
    repository(owner: $owner, name: $name) { issueOrPullRequest(number: $number) { ... on PullRequest {
      comments(first: 100, after: $endCursor) { pageInfo { hasNextPage endCursor } nodes { databaseId viewerDidAuthor body } }
    } } } }' \
  -q '.data.repository.issueOrPullRequest.comments.nodes[] | select(.viewerDidAuthor and (.body | startswith("<!-- warmfront -->"))) | .databaseId' | head -n 1)
if [[ -n $mine ]]; then
  url=$(jq -n --rawfile body "$work/body.md" '{body: $body}' | gh api -X PATCH "repos/$repo/issues/comments/$mine" --input - -q .html_url)
else
  url=$(jq -n --rawfile body "$work/body.md" '{body: $body}' | gh api "repos/$repo/issues/$pr/comments" --input - -q .html_url)
fi
echo "Posted $url"
