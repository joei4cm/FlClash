#!/usr/bin/env bash
set -euo pipefail

repo="${SITE_REPOSITORY:-joei4cm/FlClash}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="${1:-$root/build/site}"

if ! command -v node >/dev/null; then
  echo "error: tool/render_site.mjs needs Node.js on PATH" >&2
  exit 1
fi

rm -rf "$out"
mkdir -p "$out"
cp -R "$root/site/." "$out/"
cp "$root/snapshots/preview.png" "$root/snapshots/preview-dark.png" "$out/"
cp "$root/assets_source/images/icon/glyph.svg" "$out/favicon.svg"

# Concord ships as GitHub prereleases (`vX.Y.Z-rs.N`); /releases/latest is Meta's bare tags.
if stars="$(gh api "repos/$repo" --jq '.stargazers_count' 2>/dev/null)" &&
  release="$(gh api --paginate "repos/$repo/releases?per_page=100" --jq "
    [.[] | select(.draft == false and (.tag_name | test(\"^v[0-9]+\\.[0-9]+\\.[0-9]+-rs\\.[0-9]+(\\+[0-9]+)?$\")))]
    | sort_by(.published_at) | reverse | .[0] // empty
    | if . == null then empty else .tag_name, ({
      tag: .tag_name,
      publishedAt: .published_at,
      assets: [.assets[] | {name, size, digest}],
      stars: $stars
    } | tojson) end
  " 2>/dev/null)" && [[ -n "$release" ]]; then
  { read -r tag && read -r json; } <<<"$release"
  printf '%s\n' "$json" >"$out/release.json"
else
  echo "warning: no rs release metadata from $repo; the page falls back to CHANGELOG.md" >&2
  tag=""
fi

# The changelog comes from the released tag so the notes never run ahead of the
# downloads; the working tree copy is only a fallback for local previews.
if [[ -n "$tag" ]] && ! git -C "$root" rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
  git -C "$root" fetch -q --depth=1 origin "refs/tags/$tag:refs/tags/$tag" 2>/dev/null || true
fi
if [[ -n "$tag" ]] && git -C "$root" show "$tag:CHANGELOG.md" >"$out/CHANGELOG.md" 2>/dev/null; then
  :
else
  cp "$root/CHANGELOG.md" "$out/CHANGELOG.md"
fi

node "$root/tool/render_site.mjs" "$out" "${SITE_URL:-https://joei4cm.github.io/FlClash}"

echo "site assembled in $out"
