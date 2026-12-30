#!/usr/bin/env bash
# Finds the packages that sources.conf asks for and downloads them.
#
#   fetch-packages.sh list             one line per package: channel repo tag name sha256
#   fetch-packages.sh download <dir>   the same list on stdin; into <dir>/<channel>
#
# Needs jq and gh, with GH_TOKEN set or a login.
set -euo pipefail
cd "$(dirname "$0")"

release_path() {
  local repo=$1 wanted=$2
  case "$wanted" in
    latest) echo "repos/$repo/releases/latest" ;;
    newest)
      local tag
      tag=$(gh api "repos/$repo/releases?per_page=50" \
        --jq '[.[] | select(.draft | not) | select(.tag_name | test("^v[0-9]"))][0].tag_name // ""')
      [ -n "$tag" ] || { echo "no v* release in $repo" >&2; return 1; }
      echo "repos/$repo/releases/tags/$tag"
      ;;
    *) echo "repos/$repo/releases/tags/$wanted" ;;
  esac
}

list() {
  local channel repo wanted path
  while read -r channel repo wanted; do
    case "$channel" in '' | '#'*) continue ;; esac
    path=$(release_path "$repo" "$wanted")
    # Drafts have no public files, and a file without a digest cannot be checked.
    if [[ $repo == Open-Pantheon/Hermes && $wanted == nightly ]]; then
      gh api "$path" | jq -e -f nightly.jq
    else
      gh api "$path"
    fi | jq -r '
      if .draft then error("the release is a draft") else . end
      | .tag_name as $tag | .assets[]
      | select(.name | test("[.](pkg[.]tar[.]zst|rpm|deb)$"))
      | select(.name | test("debug|[.]src[.]rpm$") | not)
      | if (.digest // "" | startswith("sha256:")) then . else error("no sha256 for " + .name) end
      | "'"$channel $repo"' \($tag) \(.name) \(.digest[7:])"'
  done < sources.conf | LC_ALL=C sort
}

download() {
  local dir=$1 channel repo tag name sha256
  while read -r channel repo tag name sha256; do
    mkdir -p "$dir/$channel"
    # The same release may serve multiple channels.
    local cached=$dir/.cache/$sha256
    if [ ! -f "$cached" ]; then
      mkdir -p "$dir/.cache"
      gh release download "$tag" --repo "$repo" --pattern "$name" --output "$cached.part"
      echo "$sha256  $cached.part" | sha256sum --check --quiet
      mv "$cached.part" "$cached"
    fi
    [ ! -e "$dir/$channel/$name" ] || { echo "$name is in two releases of $channel" >&2; return 1; }
    ln "$cached" "$dir/$channel/$name"
    echo "$channel: $name"
  done
}

case "${1:-}" in
  list) list ;;
  download) download "${2:?a folder}" ;;
  *) sed -n '2,7s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
