#!/usr/bin/env bash
# Generate the stable fork manifest only from an already published canonical
# release, on the same authorized main dispatch. No GitHub writes here.
set -euo pipefail

die() { printf 'stable-manifest: %s\n' "$*" >&2; exit 1; }
[ "$#" -eq 1 ] || die 'usage: generate-stable-manifest.sh vX.Y.Z'
tag=$1
[ "${GITHUB_EVENT_NAME:-}" = workflow_dispatch ] &&
  [ "${RUN_MODE:-}" = stable-release ] &&
  [ "${GITHUB_REF:-}" = refs/heads/main ] ||
  die 'stable manifest requires stable-release dispatch on main'
[[ "$tag" =~ ^v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)$ ]] ||
  die 'canonical stable tag required'
[[ "${GITHUB_SHA:-}" =~ ^[0-9a-f]{40}$ ]] &&
  [[ "${GITHUB_REPOSITORY:-}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] ||
  die 'missing release dispatch identity'
repo_api="repos/$GITHUB_REPOSITORY"
repo_url="https://github.com/$GITHUB_REPOSITORY"
release_page="$repo_url/releases/tag/$tag"
download="$repo_url/releases/download/$tag"

# The publishing script creates a lightweight tag at the exact dispatch SHA.
ref_json="$(gh api "$repo_api/git/ref/tags/$tag")"
jq -e --arg sha "$GITHUB_SHA" --arg ref "refs/tags/$tag" \
  '.ref == $ref and .object.type == "commit" and .object.sha == $sha' \
  <<< "$ref_json" >/dev/null || die 'published tag does not match dispatch commit'

# Verify Latest itself has the complete, non-draft stable release; no inherited
# upstream manifest or candidate response can write this file.
release="$(gh api "$repo_api/releases/latest")"
jq -e --arg tag "$tag" --arg url "$release_page" --arg download "$download" '
  .tag_name == $tag and .draft == false and .prerelease == false and .html_url == $url
  and (.published_at | type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"))
  and ([.assets[].name] | sort) == (["checksums.txt",
      ("LxBox-" + $tag + "-arm64-v8a.apk"),
      ("LxBox-" + $tag + "-armeabi-v7a.apk"),
      ("LxBox-" + $tag + "-x86_64.apk"),
      ("LxBox-" + $tag + "-universal.apk")] | sort)
  and all(.assets[]; .state == "uploaded"
      and (.size | type == "number") and .size > 0
      and .browser_download_url == ($download + "/" + .name)
      and (if .name == "checksums.txt" then .size <= 65536 else .size <= 314572800 end))
' <<< "$release" >/dev/null || die 'Latest does not contain the verified complete stable release'
published="$(jq -er '.published_at' <<< "$release")"

# Only this point can update the local manifest; the workflow commits it
# separately on main via a non-force push after the publication job succeeded.
mkdir -p docs
tmp="$(mktemp docs/latest.json.XXXXXX)"
trap 'rm -f -- "$tmp"' EXIT
jq -n --arg repo "$repo_url" --arg tag "$tag" --arg published "$published" \
  --arg page "$release_page" --arg download "$download" '
   {"$schema": ($repo + "/blob/main/docs/latest.json"),
    tag: $tag,
    name: ("MonetBox " + $tag),
    published_at: $published,
    html_url: $page,
    apk_url: ($download + "/LxBox-" + $tag + "-universal.apk"),
    apk_urls: {
      "arm64-v8a": ($download + "/LxBox-" + $tag + "-arm64-v8a.apk"),
      "armeabi-v7a": ($download + "/LxBox-" + $tag + "-armeabi-v7a.apk"),
      "x86_64": ($download + "/LxBox-" + $tag + "-x86_64.apk"),
      universal: ($download + "/LxBox-" + $tag + "-universal.apk")},
    min_supported: "1.0.0",
    _comment: "Generated after a verified stable MonetBox GitHub release. The fallback describes status and release page; fresh GitHub API metadata is required for verified OTA."}
  ' > "$tmp"
mv -- "$tmp" docs/latest.json
