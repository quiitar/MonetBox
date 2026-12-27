<p align="center">
  <img src="docs/branding/monetbox-icon.png" width="104" height="104" alt="MonetBox">
</p>

<h1 align="center">MonetBox</h1>
<p align="center"><strong>Android VPN &amp; proxy client</strong></p>
<p align="center">Manage VPN connections and subscriptions, configure routing and personalize the interface. Powered by sing-box-lx.</p>

<p align="center">
  <a href="docs/BUILD.md"><img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white" alt="Android 7.0+"></a>
  <img src="https://img.shields.io/badge/Material_3-Expressive-FFBDA5?style=flat-square&amp;labelColor=301A13&amp;color=FFBDA5" alt="Material 3 Expressive">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-8A4B31?style=flat-square" alt="GPL-3.0"></a>
</p>

<p align="center"><b>English</b> · <a href="README.ru.md">Русский</a> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center"><strong><a href="https://github.com/quiitar/MonetBox/releases">Releases &amp; APKs</a></strong> · <a href="docs/USER_GUIDE.md">User guide</a> · <a href="https://github.com/quiitar/community-payloads">Community payloads</a></p>

<p align="center">
  <img src="docs/screenshots/beta/home.png" width="30%" alt="VPN home screen">
  <img src="docs/screenshots/beta/servers.png" width="30%" alt="Servers and subscriptions">
  <img src="docs/screenshots/beta/settings.png" width="30%" alt="Appearance and settings">
</p>

## What you can do

- **Connect in one tap.** Choose a server or use automatic selection, with connection status, latency and live traffic at a glance.
- **Manage subscriptions.** Import compatible links, refresh subscriptions, and track traffic quotas and expiry dates.
- **Make it yours.** A guided first launch, Material 3 Expressive, Android dynamic colors, six accent palettes, light, dark and true-black AMOLED themes.
- **Control your connection.** Per-app split tunneling, rule-based routing, DNS, multi-hop chains, load balancing and diagnostics.
- **Use community adapters.** Find or contribute subscription adapters in the [community-payloads catalog](https://github.com/quiitar/community-payloads), including Forward VPN and Happ. Portable HWID profiles are available in settings.
- **Connect your way.** VLESS (REALITY and XHTTP), WireGuard, AmneziaWG, Tailscale, Cloudflare WARP, Shadowsocks and [more protocols](docs/PROTOCOLS.md).

Available in English, Russian and Simplified Chinese, with support for Android's reduced-motion preference.

## Interface in motion

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="46%" alt="Navigation dock animation">
  <img src="docs/screenshots/beta/connection.gif" width="46%" alt="VPN connection animation">
</p>

*Interface previews use demonstration data.*

## Installation and updates

1. Open [GitHub Releases](https://github.com/quiitar/MonetBox/releases) and choose an available APK for your device.
2. Use a stable release for day-to-day use, or a prerelease to try new features.
3. In **Settings → Updates**, check for updates. On supported GitHub builds, enable or disable beta updates to choose your channel.

The GitHub updater verifies the APK's SHA-256 digest, Android package, version and signing identity before handing off to Android. Installation requires your confirmation. If you have an older APK signed with a different key, back up your settings, subscriptions and any needed HWID profile outside the app before replacing it.

[Update guide](docs/GITHUB_OTA.md)

## Documentation and contributions

| Users | Developers |
| --- | --- |
| [User guide](docs/USER_GUIDE.md) | [Build instructions](docs/BUILD.md) |
| [Advanced guide](docs/ADVANCED_USER_GUIDE.md) | [Development guide](docs/DEVELOPMENT_GUIDE.md) |
| [Network diagnostics](docs/DIAGNOSTICS.md) | [Architecture](docs/ARCHITECTURE.md) |
| [Security model](docs/SECURITY.md) | [Contributing](CONTRIBUTING.md) |
| [Migration guide](docs/MIGRATION.md) | [Build and test results](https://github.com/quiitar/MonetBox/actions) |

Follow the [beta branch](https://github.com/quiitar/MonetBox/tree/beta) for preview development.

## Credits and license

MonetBox is based on [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox) and the [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) core. Thanks to their authors and contributors.

Distributed under the [GNU General Public License v3.0](LICENSE). Third-party licenses and attribution: [LICENSING.md](LICENSING.md).
