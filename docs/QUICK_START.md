# Getting started with MonetBox

**English** · [Русский](QUICK_START.ru.md) · [简体中文](QUICK_START.zh-CN.md)

MonetBox is a VPN and proxy client, not a subscription provider. To connect, you need a compatible server or a subscription from a provider you trust.

## 1. Install

- Download an APK for your device from [MonetBox releases](https://github.com/quiitar/MonetBox/releases). Choose stable for everyday use or a prerelease to test upcoming changes.
- If Android reports an incompatible signature, do not delete the old app before exporting your settings and subscriptions and saving your HWID profile if needed.
- Allow installation from the source only when you trust the APK.

## 2. First launch and connection

1. Choose your preferred appearance during setup. You can change appearance and language later in **Settings → Appearance**.
2. Add a subscription or server using the link, clipboard, QR code or an appropriate local file. Review the source before saving. Keep the link private: it may contain an access token.
3. Choose a server or automatic selection, then connect from **Home**. Confirm Android's VPN permission prompt.
4. Check the connection status and latency. Importing a subscription is not proof that its servers can connect.

## 3. Subscription adapters and device profile

If a provider uses a special subscription format, look under **Settings → Community adapters** or check [community-payloads](https://github.com/quiitar/community-payloads). Adapters are provider-specific; they do not supply a subscription.

In **Settings → Device profile (HWID)**, review the profile and the option to send HWID before enabling it. An account-linked subscription may require the same device identity when migrating. Only share the profile with a destination you trust.

## 4. Appearance and connection settings

Choose system, light, dark or AMOLED appearance, dynamic Android colors or a built-in palette. The app respects Android's reduced-motion preference.

The **Settings** tab also provides routing, per-app split tunneling, DNS and advanced tools. Change only settings you understand, and keep a backup before experimenting.

The [community themes repository](https://github.com/quiitar/community-themes) is a preview of the planned portable theme format; the current stable app does not import these packages yet.

## 5. Updates and backup

- In **Settings → Updates**, check for a new version. GitHub installations can opt into beta updates; switching channels does not downgrade an installed app.
- A download does not install automatically. Confirm the Android installer after the app verifies the update. Store installations use their own update channel.
- Use **Backup & restore** to export selected settings. Store the file securely outside the app; it may contain private configuration.

## 6. Troubleshooting and help

- No servers after import: check that the subscription is valid, your adapter matches the provider and the device profile is correct.
- A server does not connect: test a different node, check latency and review routing settings.
- Updates unavailable: confirm the selected channel and installation source, or check [GitHub releases](https://github.com/quiitar/MonetBox/releases).
- For help, search [issues](https://github.com/quiitar/MonetBox/issues) and include the app version, Android version and reproduction steps. Remove real subscription links, credentials, device IDs and private logs from screenshots.

[Detailed guide (English)](USER_GUIDE.md) · [Русское подробное руководство](USER_GUIDE.ru.md) · [Contributing](../CONTRIBUTING.md)
