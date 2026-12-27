# Offline changelog

The in-app history is separate from the GitHub OTA feed. It can be opened from
Settings → Updates or About even if there is no network or no available update.
Opening or acknowledging the document does not check releases, switch channels,
download anything, or change the installed version.

The bundled `app/assets/changelog.json` is a **curated archive** of actual
documented releases: the current MonetBox stable release and recent inherited
upstream records. Each record includes its exact tag, a source path into
`docs/releases/`, an optional documented release date, its origin, and grouped
English, Russian and Simplified Chinese notes. Upstream records are explicitly
marked as such, not advertised as MonetBox publications.

When shipping a new release, add its entry to this archive in the same release
preparation change as the matching release notes. Use the exact intended tag and
facts from those notes, then verify the final tag and contents in release CI.
Do not invent entries for canceled builds, unpublished revisions, or an
`Unreleased` section. In particular the final stable release has no ordinal
revision; a real `-rc.N` or `-beta.N` is shown as `vN` on the revision chip
with the channel announced separately. Preserve the existing records and add
complete `en`, `ru`, and `zh` summaries rather than replacing earlier history.
Missing translations fall back to the English source, not arbitrary text.

Use these category identifiers: `interface`, `setup`, `servers`, `updates`,
`reliability`, `new`, `improvements`, `fixes`. Keep category IDs unique within a
release, with at least one note per category; keep version tags unique. Do not
add remote URLs or executable markup to the packaged content. The decoder
validates the schema and offers a retry if loading fails.

A build whose version is not in the archive displays the latest known MonetBox
stable notes with an explicit missing-notes message, never marks an old archive
as the installed version. The history does not modify release verification,
signing, channel choice, update checks, or any networking behavior.

Design reference: Materialless's version-and-revision selector, grouped history,
and persistent acknowledgement button. MonetBox's implementation, visual assets
and release summaries are original and do not use Materialless release data.
