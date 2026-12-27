#!/usr/bin/env bash
# Publish only the already-verified artifacts from this exact stable or beta dispatch.
# No retry may replace an existing tag, draft or release.
set -euo pipefail

die() { printf 'github-release: %s\n' "$*" >&2; exit 1; }
[ "$#" -eq 1 ] || die 'usage: publish-github-release.sh <new-tag>'
tag=$1
root=$(git rev-parse --show-toplevel)
cd "$root"
[[ "${GITHUB_SHA:-}" =~ ^[0-9a-f]{40}$ ]] &&
  [ "$(git rev-parse HEAD)" = "$GITHUB_SHA" ] || die 'checkout must match the dispatch commit'
[[ "${GITHUB_REPOSITORY:-}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] ||
  die 'missing GitHub repository'
# Only the built-in Actions token is supplied by the workflow. Restrict its
# alphabet so writing the Authorization header to curl's stdin is safe.
[[ "${GH_TOKEN:-}" =~ ^[A-Za-z0-9_.-]+$ ]] || die 'missing or malformed Actions token'
# Validate before using the tag in filenames or GitHub requests.
git tag --list 'v*' | bash scripts/validate-github-release.sh "$tag" >/dev/null
if [ "$RUN_MODE" = stable-release ]; then
  prerelease=false
  make_latest=true
else
  prerelease=true
  make_latest=false
fi

assets=()
for variant in arm64-v8a armeabi-v7a x86_64 universal; do
  assets+=("LxBox-$tag-$variant.apk")
done
assets+=(checksums.txt)
for asset in "${assets[@]}"; do
  [ -s "$asset" ] || die "missing or empty asset: $asset"
  size="$(stat -c '%s' "$asset")"
  limit=$((300 * 1024 * 1024))
  if [ "$asset" = checksums.txt ]; then limit=$((64 * 1024)); fi
  [ "$size" -le "$limit" ] || die "asset exceeds the OTA client size limit: $asset"
done
[ -s RELEASE_NOTES.md ] || die 'missing release notes'
sha256sum --strict --check checksums.txt
# Also confirm the manifest contains exactly the four expected APK names.
expected_apks=$(printf '%s\n' "${assets[@]:0:4}" | LC_ALL=C sort)
actual_apks=$(awk '{print $2}' checksums.txt | LC_ALL=C sort)
[ "$actual_apks" = "$expected_apks" ] || die 'unexpected checksum manifest entries'

# Refresh tags and actual releases (including drafts) immediately before the
# first write. API failure is fatal, not interpreted as an absent release.
git fetch --tags origin
repo_api="repos/$GITHUB_REPOSITORY"
release_tags=$(gh api --paginate "$repo_api/releases?per_page=100" --jq '.[].tag_name')
{ git tag --list 'v*'; printf '%s\n' "$release_tags"; } |
  bash scripts/validate-github-release.sh "$tag" >/dev/null

# POST creates a new ref atomically. Even an existing tag at the same commit
# fails instead of becoming an up-to-date/no-op push. GITHUB_TOKEN prevents a
# recursive tag-push workflow. Do not retry with a force update.
gh api --method POST "$repo_api/git/refs" \
  -f ref="refs/tags/$tag" -f sha="$GITHUB_SHA" --silent
# POST creates a new draft (never edits a previously existing release).
# Publish the exact returned release ID only after all assets are uploaded.
release_id=$(gh api --method POST "$repo_api/releases" \
  -f tag_name="$tag" -f target_commitish="$GITHUB_SHA" \
  -f name="MonetBox $tag" -F body=@RELEASE_NOTES.md \
  -F draft=true -F prerelease="$prerelease" -f make_latest=false --jq '.id')
[[ "$release_id" =~ ^[1-9][0-9]*$ ]] || die 'invalid new release ID; do not overwrite'
# The documented upload endpoint accepts the exact release ID and binary file.
# No lookup by tag, no clobber, no redirects and no token in process arguments.
# https://docs.github.com/en/rest/releases/assets#upload-a-release-asset
for asset in "${assets[@]}"; do
  receipt="$(printf 'header = "Authorization: Bearer %s"\n' "$GH_TOKEN" |
    curl -q --config - --silent --show-error --fail --proto '=https' \
      --request POST --header 'Accept: application/vnd.github+json' \
      --header 'Content-Type: application/octet-stream' --data-binary "@$asset" \
      "https://uploads.github.com/$repo_api/releases/$release_id/assets?name=$asset")"
  size="$(stat -c '%s' "$asset")"
  digest="sha256:$(sha256sum "$asset" | cut -d' ' -f1)"
  jq -e --arg name "$asset" --argjson size "$size" --arg digest "$digest" \
    '.name == $name and .state == "uploaded" and .size == $size and
     (((.digest // "") == "") or .digest == $digest)' <<< "$receipt" >/dev/null ||
    die "asset receipt mismatch: $asset"
done
expected_assets=$(printf '%s\n' "${assets[@]}" | LC_ALL=C sort)
actual_assets=$(gh api --paginate "$repo_api/releases/$release_id/assets?per_page=100" --jq '.[].name' | LC_ALL=C sort)
[ "$actual_assets" = "$expected_assets" ] || die 'draft assets incomplete; do not publish'
# Verify the response from this exact publication, not just HTTP success.
published="$(gh api --method PATCH "$repo_api/releases/$release_id" \
  -F draft=false -F prerelease="$prerelease" -f make_latest="$make_latest")"
jq -e --argjson id "$release_id" --arg tag "$tag" --argjson pre "$prerelease" \
  --arg url "https://github.com/$GITHUB_REPOSITORY/releases/tag/$tag" \
  '.id == $id and .tag_name == $tag and .draft == false and .prerelease == $pre
   and .html_url == $url and (.published_at | type == "string" and length > 0)' \
  <<< "$published" >/dev/null || die 'release publication response failed verification'
