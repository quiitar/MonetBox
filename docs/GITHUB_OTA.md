# GitHub updates for Android sideloads

**User flow:** Settings → Updates (also reachable from an update notification) or About → **Check now** → **Download APK** →
**Install update**. On Android 8+, Android may require the user to allow this
source in **Android settings** first. Then tap **Install update** again and
confirm in Android's installer. A download never installs automatically. The
GitHub release page is always available as a manual fallback. Play and F-Droid
installations keep opening their respective store pages.

## Publishing the first compatible release

The update feed is the public `quiitar/MonetBox` repository. A fork's inherited git
tags and `docs/latest.json` are not releases of the fork. The in-app check
reports that no release exists for the selected channel until a compatible GitHub Release is
published. Stable GitHub installs default to the stable feed; signed release
candidates (`vX.Y.Z-rc.N`, RC 1–49) default to a combined stable and beta feed. In Settings →
Updates, **Receive beta updates** includes both stable releases and RCs, selecting the newest eligible verified APK, and remembers
the selection. Beta is an explicit opt-in on stable installations, not a
downgrade. Turning it off on RC permits updating to a later stable release.
Changing the preference does not trigger a network check. Store installations
ignore it; dev Actions artifacts are not OTA releases. The updater never uses releases or APKs from `Leadaxe/LxBox` for
GitHub installs of this fork.

1. Configure the repository's existing `ANDROID_KEYSTORE_*` secrets with the
   release signing key used for the APK already on the device. CI requires a
   stable keystore for published releases; debug-signed development APKs and
   store-signed APKs generally cannot be updated in place by this feed. Back up
   settings before moving to the first consistently signed beta APK if the
   installed debug APK has a different signing certificate.
2. Follow [the release protocol](RELEASE_PROCESS.md) when authorized to publish.
   For beta, use the explicit `beta-release` workflow mode on `beta` with an
   unused, newer RC tag. This creates a GitHub prerelease only, not a Play
   release or stable-feed manifest. The workflow uploads `LxBox-<tag>-<abi>.apk` for `arm64-v8a`,
   `armeabi-v7a`, `x86_64` and `universal`, with `checksums.txt`. The artifact
   must have the tag's Android `versionName`, a greater `versionCode`, and the
   same current signing certificates as the installed app. Drafts are never
   offered; beta releases are excluded from the stable-only feed.
3. Test an upgrade on an Android device. Install the previous signed APK,
   check for updates, interrupt a download and retry, then confirm the next
   APK in Android's installer. Also verify the release page still opens when
   the device does not allow installation by the app.

The release API is the only source of in-app binary metadata. Its SHA-256
asset digest takes precedence over the release's `checksums.txt`; both use the
same GitHub repository and tag. Only compatible CI APK names and GitHub's HTTPS
asset hosts are accepted. Downloads stream into a private app cache, with
incomplete or rejected files deleted. Before the system installer opens,
Android independently checks the APK archive's package, version and signing
identity against the installed package. The browser fallback does not go
through the app's byte verification and is always an explicit action.

A store-defined production build (`LXBOX_DISTRIBUTION=play` or `fdroid`)
removes the APK-install permission and provider from the manifest. The same
APK used by GitHub and reproducible F-Droid builds cannot carry two manifests;
for that shared APK, F-Droid installations are blocked by installation-source
checks in both Dart and Android. The OTA feature does not touch the VPN core,
subscription payloads, HWID, or deep-link handling.

The combined feed follows the Materialless updater's stable-plus-beta
selection model (bodyaga1/materialless, revision 3e2990d8cf907a710d6268c26255e4b0741ceba1).
MonetBox uses its own numeric version-code ordering and verified APK policy.
A changed workspace, channel or refreshed offer invalidates old downloadable
metadata and staged APKs; an Android installation already started is not
interrupted. The check result also shows the actual checked release tag.
