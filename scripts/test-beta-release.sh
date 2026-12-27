#!/usr/bin/env bash
# Offline checks of both GitHub release policies, publication and manifest. Never uses the
# real GitHub CLI, HTTP client or repository remotes for publication tests.
set -euo pipefail

root=$(git rev-parse --show-toplevel)
validate="$root/scripts/validate-beta-release.sh"
export GITHUB_EVENT_NAME=workflow_dispatch
export RUN_MODE=beta-release
export GITHUB_REF=refs/heads/beta
export TEST_PATH='' TEST_NAME='' CORE_RUN=''

ok() {
  local tag=$1 expected=$2 existing=${3:-}
  local actual
  actual=$(printf '%s\n' "$existing" | bash "$validate" "$tag")
  [ "$actual" = "$expected" ] || { echo "unexpected code: $actual"; exit 1; }
}
bad() {
  local tag=$1 existing=${2:-}
  if printf '%s\n' "$existing" | bash "$validate" "$tag" >/dev/null 2>&1; then
    echo "expected rejection: $tag"; exit 1
  fi
}

ok v2.27.3-rc.1 22703010 $'v2.27.2\nv2.27.2-hotfix8\nv2.27.1'
ok v2.27.3-rc.2 22703020 $'v2.27.3-rc.1\nv2.27.2'
ok v2.27.3-rc.49 22703490 $'v2.27.3-rc.48\nnot-a-version\nv214.1.1'
bad v2.27.3-rc.1 v2.27.3-rc.1
bad v2.27.3-rc.1 v2.27.3-rc.2
bad v2.27.3-rc.49 v2.27.3
bad v2.27.3-rc.49 v2.27.4-rc.1
for tag in '' v2.27.3 v2.27.3-hotfix1 v2.27.3-rc.0 v2.27.3-rc.50 \
  v2.27.3-rc.01 v2.027.3-rc.1 v2.100.3-rc.1 v214.0.0-rc.1 \
  'v2.27.3-rc.1$(echo bad)' $'v2.27.3-rc.1\nwrong'; do
  bad "$tag"
done
(GITHUB_REF=refs/heads/main; bad v2.27.3-rc.1)
(GITHUB_REF=refs/tags/v2.27.3-rc.1; bad v2.27.3-rc.1)
(GITHUB_EVENT_NAME=push; bad v2.27.3-rc.1)
(RUN_MODE=build-fast; bad v2.27.3-rc.1)
(TEST_PATH=test/foo.dart; bad v2.27.3-rc.1)
(TEST_NAME=filter; bad v2.27.3-rc.1)
(CORE_RUN=123; bad v2.27.3-rc.1)

# Stable requires the main branch and a final version strictly newer than
# all published release/RC/hotfix codes.
(
  validate="$root/scripts/validate-github-release.sh"
  RUN_MODE=stable-release
  GITHUB_REF=refs/heads/main
  ok v2.27.3 22703500 $'v2.27.2\nv2.27.3-rc.49'
  bad v2.27.3 v2.27.3
  bad v2.27.3 v2.27.3-hotfix1
  bad v2.27.3 v2.27.4-rc.1
  for tag in '' v2.27.3-rc.1 v2.27.3-hotfix1 v2.027.3 v2.27.03 v214.0.0 'v2.27.3$(bad)'; do
    bad "$tag"
  done
  (GITHUB_REF=refs/heads/beta; bad v2.27.3)
  (GITHUB_REF=refs/tags/v2.27.3; bad v2.27.3)
  (GITHUB_EVENT_NAME=push; bad v2.27.3)
  (TEST_PATH=test/foo.dart; bad v2.27.3)
  (TEST_NAME=filter; bad v2.27.3)
  (CORE_RUN=123; bad v2.27.3)
)

# Isolated fixture: git, gh and curl are replaced by strict argument-checking
# executables. No calls can reach the real GitHub endpoint.
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/repo/scripts"
cp "$root/scripts/"{version-code,validate-beta-release,publish-beta-release,validate-github-release,publish-github-release,generate-stable-manifest}.sh "$tmp/repo/scripts/"
export MOCK_ROOT="$tmp/repo" MOCK_LOG="$tmp/actions.log"
export GITHUB_SHA=1111111111111111111111111111111111111111
export GITHUB_REPOSITORY=example/fixture
export MOCK_TAG=v2.27.3-rc.1 MOCK_PRE=true MOCK_LATEST=false
cat > "$tmp/bin/git" <<'GIT'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  'rev-parse --show-toplevel') printf '%s\n' "$MOCK_ROOT" ;;
  'rev-parse HEAD') printf '%s\n' "${MOCK_HEAD:-$GITHUB_SHA}" ;;
  'tag --list v*') printf '%s\n' "${MOCK_LOCAL_TAGS:-v2.27.2}" ;;
  'fetch --tags origin') printf 'fetch\n' >> "$MOCK_LOG" ;;
  *) exit 91 ;;
esac
GIT
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  "api --paginate repos/$GITHUB_REPOSITORY/releases?per_page=100 --jq .[].tag_name")
    printf 'list\n' >> "$MOCK_LOG"
    [ "${MOCK_LIST_FAIL:-0}" = 0 ] || exit 92
    printf '%s\n' "${MOCK_REMOTE_TAGS:-v2.27.2}"
    ;;
  "api --method POST repos/$GITHUB_REPOSITORY/git/refs -f ref=refs/tags/$MOCK_TAG -f sha=$GITHUB_SHA --silent")
    printf 'create-ref\n' >> "$MOCK_LOG"
    [ "${MOCK_REF_FAIL:-0}" = 0 ] || exit 93
    ;;
  "api --method POST repos/$GITHUB_REPOSITORY/releases -f tag_name=$MOCK_TAG -f target_commitish=$GITHUB_SHA -f name=MonetBox $MOCK_TAG -F body=@RELEASE_NOTES.md -F draft=true -F prerelease=$MOCK_PRE -f make_latest=false --jq .id")
    printf 'create-draft\n' >> "$MOCK_LOG"
    [ "${MOCK_DRAFT_FAIL:-0}" = 0 ] || exit 94
    printf '123\n'
    ;;
  "api --paginate repos/$GITHUB_REPOSITORY/releases/123/assets?per_page=100 --jq .[].name")
    printf 'verify-assets\n' >> "$MOCK_LOG"
    for variant in arm64-v8a armeabi-v7a x86_64 universal; do
      printf 'LxBox-%s-%s.apk\n' "$MOCK_TAG" "$variant"
    done
    [ "${MOCK_MISSING_ASSET:-0}" = 0 ] || exit 0
    printf 'checksums.txt\n'
    ;;
  "api --method PATCH repos/$GITHUB_REPOSITORY/releases/123 -F draft=false -F prerelease=$MOCK_PRE -f make_latest=$MOCK_LATEST")
    printf 'publish\n' >> "$MOCK_LOG"
    printf '{"id":123,"tag_name":"%s","draft":%s,"prerelease":%s,"html_url":"https://github.com/%s/releases/tag/%s","published_at":"2026-12-27T00:00:00Z"}\n' \
      "$MOCK_TAG" "${MOCK_BAD_PUBLICATION:-false}" "$MOCK_PRE" "$GITHUB_REPOSITORY" "$MOCK_TAG"
    ;;
  "api repos/$GITHUB_REPOSITORY/git/ref/tags/$MOCK_TAG")
    printf 'manifest-ref\n' >> "$MOCK_LOG"
    printf '{"ref":"refs/tags/%s","object":{"type":"commit","sha":"%s"}}\n' \
      "$MOCK_TAG" "${MOCK_MANIFEST_SHA:-$GITHUB_SHA}"
    ;;
  "api repos/$GITHUB_REPOSITORY/releases/latest")
    printf 'manifest-latest\n' >> "$MOCK_LOG"
    jq -n --arg tag "${MOCK_MANIFEST_TAG:-$MOCK_TAG}" --arg repo "$GITHUB_REPOSITORY" \
      --argjson pre "${MOCK_MANIFEST_PRE:-false}" --argjson draft "${MOCK_MANIFEST_DRAFT:-false}" \
      --argjson missing "${MOCK_MANIFEST_MISSING:-false}" --argjson badurl "${MOCK_MANIFEST_BADURL:-false}" '
        {tag_name:$tag,draft:$draft,prerelease:$pre,
         html_url:("https://github.com/"+$repo+"/releases/tag/"+$tag),
         published_at:"2026-12-27T00:00:00Z",
         assets:(["checksums.txt","LxBox-"+$tag+"-arm64-v8a.apk",
                  "LxBox-"+$tag+"-armeabi-v7a.apk","LxBox-"+$tag+"-x86_64.apk",
                  "LxBox-"+$tag+"-universal.apk"] |
                  if $missing then .[:-1] else . end |
                  map(. as $asset | {name:$asset,state:"uploaded",size:9,
                    browser_download_url:((if $badurl then "https://example.invalid"
                    else "https://github.com/"+$repo+"/releases/download/"+$tag end)+"/"+$asset)}))}
      '
    ;;
  *) echo "unexpected mock gh call: $*" >&2; exit 96 ;;
esac
GH
cat > "$tmp/bin/curl" <<'CURL'
#!/usr/bin/env bash
set -euo pipefail
url="${@: -1}"
asset="${url##*=}"
case "$asset" in
  "LxBox-$MOCK_TAG-arm64-v8a.apk"|"LxBox-$MOCK_TAG-armeabi-v7a.apk"|"LxBox-$MOCK_TAG-x86_64.apk"|"LxBox-$MOCK_TAG-universal.apk"|checksums.txt) ;;
  *) exit 97 ;;
esac
[ "$*" = "-q --config - --silent --show-error --fail --proto =https --request POST --header Accept: application/vnd.github+json --header Content-Type: application/octet-stream --data-binary @$asset https://uploads.github.com/repos/$GITHUB_REPOSITORY/releases/123/assets?name=$asset" ]
IFS= read -r config
[ "$config" = 'header = "Authorization: Bearer offline-fixture"' ]
! IFS= read -r extra
printf 'upload:%s\n' "$asset" >> "$MOCK_LOG"
[ "${MOCK_UPLOAD_FAIL:-0}" = 0 ] || exit 95
size="$(stat -c '%s' "$asset")"
digest="sha256:$(sha256sum "$asset" | cut -d' ' -f1)"
if [ "${MOCK_BAD_SIZE:-0}" = 1 ]; then size=$((size + 1)); fi
if [ "${MOCK_BAD_DIGEST:-0}" = 1 ]; then digest=sha256:wrong; fi
printf '{"name":"%s","state":"uploaded","size":%s,"digest":"%s"}\n' "$asset" "$size" "$digest"
CURL
chmod +x "$tmp/bin/git" "$tmp/bin/gh" "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"
# Confirm the executable resolution and prevent any real credential use.
[ "$(command -v git)" = "$tmp/bin/git" ]
[ "$(command -v gh)" = "$tmp/bin/gh" ]
[ "$(command -v curl)" = "$tmp/bin/curl" ]
export GH_TOKEN=offline-fixture GITHUB_TOKEN=offline-fixture
cd "$MOCK_ROOT"
for variant in arm64-v8a armeabi-v7a x86_64 universal; do
  printf '%s\n' "$variant" > "LxBox-$MOCK_TAG-$variant.apk"
done
sha256sum LxBox-*.apk > checksums.txt
printf 'Fixture release notes\n' > RELEASE_NOTES.md

pub() { bash scripts/publish-github-release.sh "$MOCK_TAG" >/dev/null 2>&1; }
expect_failure() {
  : > "$MOCK_LOG"
  if pub; then
    echo "unexpected publish success"; exit 1
  fi
  if grep -qx publish "$MOCK_LOG"; then
    echo "failure path published"; exit 1
  fi
}
expect_log() {
  [ "$(cat "$MOCK_LOG")" = "$1" ] ||
    { echo "unexpected publication sequence"; cat "$MOCK_LOG"; exit 1; }
}

: > "$MOCK_LOG"
pub
uploaded_log=$'fetch\nlist\ncreate-ref\ncreate-draft'
for asset in "LxBox-$MOCK_TAG-arm64-v8a.apk" "LxBox-$MOCK_TAG-armeabi-v7a.apk" \
  "LxBox-$MOCK_TAG-x86_64.apk" "LxBox-$MOCK_TAG-universal.apk" checksums.txt; do
  uploaded_log+=$'\n'"upload:$asset"
done
first_upload=$'fetch\nlist\ncreate-ref\ncreate-draft\n'"upload:LxBox-$MOCK_TAG-arm64-v8a.apk"
expect_log "$uploaded_log"$'\nverify-assets\npublish'
(MOCK_HEAD=2222222222222222222222222222222222222222; export MOCK_HEAD
 expect_failure; expect_log '')
(MOCK_LOCAL_TAGS=$MOCK_TAG; export MOCK_LOCAL_TAGS
 expect_failure; expect_log '')
(MOCK_REMOTE_TAGS=$MOCK_TAG; export MOCK_REMOTE_TAGS
 expect_failure; expect_log $'fetch\nlist')
(MOCK_REMOTE_TAGS=v2.27.4; export MOCK_REMOTE_TAGS
 expect_failure; expect_log $'fetch\nlist')
(MOCK_LIST_FAIL=1; export MOCK_LIST_FAIL
 expect_failure; expect_log $'fetch\nlist')
(MOCK_REF_FAIL=1; export MOCK_REF_FAIL
 expect_failure; expect_log $'fetch\nlist\ncreate-ref')
(MOCK_DRAFT_FAIL=1; export MOCK_DRAFT_FAIL
 expect_failure; expect_log $'fetch\nlist\ncreate-ref\ncreate-draft')
(MOCK_UPLOAD_FAIL=1; export MOCK_UPLOAD_FAIL
 expect_failure; expect_log "$first_upload")
(MOCK_BAD_SIZE=1; export MOCK_BAD_SIZE
 expect_failure; expect_log "$first_upload")
(MOCK_BAD_DIGEST=1; export MOCK_BAD_DIGEST
 expect_failure; expect_log "$first_upload")
(MOCK_MISSING_ASSET=1; export MOCK_MISSING_ASSET
 expect_failure; expect_log "$uploaded_log"$'\nverify-assets')
printf 'tampered\n' >> "LxBox-$MOCK_TAG-arm64-v8a.apk"
expect_failure; expect_log ''

# Full stable publication uses the same immutable path but different release flags.
(
  export RUN_MODE=stable-release GITHUB_REF=refs/heads/main
  export MOCK_TAG=v2.27.3 MOCK_PRE=false MOCK_LATEST=true
  for variant in arm64-v8a armeabi-v7a x86_64 universal; do
    printf '%s\n' "$variant" > "LxBox-$MOCK_TAG-$variant.apk"
  done
  # Stable glob would also match the earlier RC fixture; list exact ABI assets.
  sha256sum "LxBox-$MOCK_TAG-"{arm64-v8a,armeabi-v7a,x86_64,universal}.apk > checksums.txt
  : > "$MOCK_LOG"
  pub
  uploaded_log=$'fetch\nlist\ncreate-ref\ncreate-draft'
  for asset in "LxBox-$MOCK_TAG-arm64-v8a.apk" "LxBox-$MOCK_TAG-armeabi-v7a.apk" \
    "LxBox-$MOCK_TAG-x86_64.apk" "LxBox-$MOCK_TAG-universal.apk" checksums.txt; do
    uploaded_log+=$'\n'"upload:$asset"
  done
  expect_log "$uploaded_log"$'\nverify-assets\npublish'
  (MOCK_REMOTE_TAGS=$MOCK_TAG; export MOCK_REMOTE_TAGS
   expect_failure; expect_log $'fetch\nlist')
  (MOCK_REMOTE_TAGS=v2.27.4-rc.1; export MOCK_REMOTE_TAGS
   expect_failure; expect_log $'fetch\nlist')
  (MOCK_BAD_PUBLICATION=true; export MOCK_BAD_PUBLICATION
   : > "$MOCK_LOG"
   if pub; then echo 'unverified publication accepted'; exit 1; fi
   expect_log "$uploaded_log"$'\nverify-assets\npublish')

  # Manifest is only generated from exact tag SHA and a complete Latest.
  mkdir -p docs
  printf 'inherited manifest\n' > docs/latest.json
  manifest() { bash scripts/generate-stable-manifest.sh "$MOCK_TAG" >/dev/null 2>&1; }
  unchanged_manifest() {
    printf 'inherited manifest\n' > docs/latest.json
    if manifest; then echo 'invalid stable manifest generated'; exit 1; fi
    [ "$(cat docs/latest.json)" = 'inherited manifest' ]
  }
  (MOCK_MANIFEST_SHA=2222222222222222222222222222222222222222; export MOCK_MANIFEST_SHA; unchanged_manifest)
  (MOCK_MANIFEST_TAG=v2.27.2; export MOCK_MANIFEST_TAG; unchanged_manifest)
  (MOCK_MANIFEST_PRE=true; export MOCK_MANIFEST_PRE; unchanged_manifest)
  (MOCK_MANIFEST_DRAFT=true; export MOCK_MANIFEST_DRAFT; unchanged_manifest)
  (MOCK_MANIFEST_MISSING=true; export MOCK_MANIFEST_MISSING; unchanged_manifest)
  (MOCK_MANIFEST_BADURL=true; export MOCK_MANIFEST_BADURL; unchanged_manifest)
  (RUN_MODE=beta-release; GITHUB_REF=refs/heads/beta; unchanged_manifest)
  : > "$MOCK_LOG"
  manifest
  expect_log $'manifest-ref\nmanifest-latest'
  jq -e --arg tag "$MOCK_TAG" --arg repo "$GITHUB_REPOSITORY" '
    .tag == $tag and .name == ("MonetBox "+$tag)
    and .html_url == ("https://github.com/"+$repo+"/releases/tag/"+$tag)
    and .published_at == "2026-12-27T00:00:00Z"
    and .apk_urls.universal == ("https://github.com/"+$repo+"/releases/download/"+$tag+"/LxBox-"+$tag+"-universal.apk")
  ' docs/latest.json >/dev/null
)

echo "beta/stable release policy and offline publication/manifest tests passed"
