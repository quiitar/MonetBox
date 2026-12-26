# Community Payloads

Add a bounded, declarative catalog and per-subscription request policy. Import,
manual refresh, and headless refresh share the same HTTP implementation.
Interactive requests can approve an HTTPS redirect origin for this subscription.
Headless requests stop at an unapproved origin and preserve the cached subscription.

Acceptance covers offline catalog import, lossless device profile transfer, encoded
Happ links, blocked redirects, and unchanged node credentials. The Flutter redesign
is tracked separately.

The APK asset is a validated snapshot of the community catalog. To update the
snapshot from adjacent repositories, run this from `community-payloads`.

```bash
python3 scripts/build_index.py --output ../LxBox/app/assets/community_payloads.json
```

Adapter IDs and redirect approvals are local settings. The device profile can
be transferred separately using the copy and import controls.
