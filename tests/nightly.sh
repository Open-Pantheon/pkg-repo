#!/usr/bin/env bash
# Offline regression test for the rolling release and channel selection.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export fixture=$tmp/release.json
v=0.8.1+20261230010203.abc1234
jq -n --arg v "$v" '{
  tag_name:"nightly", draft:false, prerelease:true, name:"Hermes nightly (v\($v))",
  assets: [($v,"0.8.1+20261229010203.fffffff") as $version |
    ("hermes-streaming-\($version)-1-x86_64.pkg.tar.zst",
     "hermes-\($version)-1.fc\(43,44,45).x86_64.rpm",
     "hermes_\($version)_ubuntu\("24.04","26.04")_amd64.deb",
     "hermes-streaming-debug-\($version)-1-x86_64.pkg.tar.zst")
    | {name:.,digest:("sha256:" + ("a"*64))}]
}' > "$tmp/full"
gh() {
  case "$2" in
    */releases/tags/nightly) cat "$fixture" ;;
    *'releases?per_page=50') echo v2 ;;
    *) printf '{"tag_name":"%s","assets":[{"name":"sample.deb","digest":"sha256:%064d"}]}\n' "${2##*/}" 1 ;;
  esac
}
export -f gh
cp "$tmp/full" "$fixture"
bash fetch-packages.sh list > "$tmp/list"
grep '^nightly Open-Pantheon/Hermes nightly ' "$tmp/list" > "$tmp/selected"
test "$(grep -Fc "$v" "$tmp/selected")" = 6
test "$(wc -l < "$tmp/selected")" = 6
grep -q '^stable Open-Pantheon/Hermes latest ' "$tmp/list"
grep -q '^testing Open-Pantheon/Hermes v2 ' "$tmp/list"
grep -q '^nightly Open-Pantheon/Hermes-KMS latest ' "$tmp/list"
for change in 'del(.assets[0])' '.assets += [.assets[0]]' '.draft=true' \
              '.assets[0].digest=null' '.name="Hermes nightly (v0.8.1+abc1234)"'; do
  jq "$change" "$tmp/full" > "$fixture"
  if bash fetch-packages.sh list > /dev/null 2>&1; then
    echo "accepted invalid nightly: $change" >&2
    exit 1
  fi
done
