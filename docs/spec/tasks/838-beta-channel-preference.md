# 838 — Explicit GitHub beta update preference

A stable GitHub installation defaults to stable updates, and an RC installation
defaults to the beta feed. Both can explicitly switch in the shared Updates
panel (Settings, General or About). Persist the choice as `ota_receive_beta`;
absent retains the version-derived default. Play and F-Droid must ignore it.

The selected feed controls checking, cached status, throttling and version
comparison. An opted-in stable/hotfix installation can only be offered an RC
with a strictly newer base version; same-base RCs never downgrade a stable
APK. An opted-out RC can receive a same-base final stable version. Existing
canonical metadata checks, compatible ABI selection, SHA-256 integrity and
Android signer/version checks are unchanged. Changing channel is a local
operation, not an implicit network request. Invalidate previous channel HTTP
results; preserve separate feed caches and dismissals. Disable the selector
while downloading, verifying or installing an APK; never cancel an ongoing
installation. Store and dev defaults must not unexpectedly switch.
