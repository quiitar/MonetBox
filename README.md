<p align="center">
  <img src="docs/branding/monetbox-icon.png" width="112" height="112" alt="MonetBox app icon">
</p>

<h1 align="center">MonetBox</h1>
<p align="center"><strong>Android VPN &amp; proxy client</strong></p>
<p align="center">An open-source client for connections, subscriptions and routing, powered by <a href="https://github.com/Leadaxe/sing-box-lx">sing-box-lx</a>.</p>

<p align="center">
  <a href="docs/BUILD.md"><img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white" alt="Android 7.0+"></a>
  <img src="https://img.shields.io/badge/Material_3-Expressive-FFBDA5?style=flat-square&amp;labelColor=301A13&amp;color=FFBDA5" alt="Material 3 Expressive">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-8A4B31?style=flat-square" alt="GPL-3.0"></a>
  <a href="https://github.com/quiitar/MonetBox/tree/beta"><img src="https://img.shields.io/badge/Channel-beta_source-8A4B31?style=flat-square" alt="Beta source"></a>
</p>

<p align="center"><b>English</b> · <a href="README.ru.md">Русский</a> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center"><a href="https://github.com/quiitar/MonetBox/tree/beta">Beta source</a> · <a href="https://github.com/quiitar/MonetBox/releases">Releases</a> · <a href="docs/USER_GUIDE.md">User guide</a></p>

> **Beta source.** MonetBox, formerly L×Box, is an independent fork of [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox). The repository is now [quiitar/MonetBox](https://github.com/quiitar/MonetBox). No APK release has been published by this fork yet. Upstream releases and store listings are separate. The new implementation is on the [beta branch](https://github.com/quiitar/MonetBox/tree/beta); the default branch is not a new binary release.

<p align="center">
  <img src="docs/screenshots/beta/home.png" width="245" alt="Home: VPN connection status, traffic and current route">
  <img src="docs/screenshots/beta/servers.png" width="245" alt="Servers: subscriptions, traffic limits, automatic selection and latency">
  <img src="docs/screenshots/beta/settings.png" width="245" alt="Settings: appearance, device identity, adapters and routing">
</p>

## A clearer interface

- **Home.** Connect or disconnect, see your current route and traffic, and select another server without leaving the main screen.
- **Servers.** Import subscriptions, refresh them, track available quotas and expiry dates, and choose a server manually or automatically.
- **Settings.** Choose system, light, dark or AMOLED appearance. Configure your device profile, community adapters, split tunneling and routing. Advanced tools remain available.

The beta redesign uses Material 3 Expressive styling, Android dynamic colors, responsive layouts and interruptible motion. System reduced-motion preferences are respected. The interface supports English, Russian and Simplified Chinese.

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="280" alt="Switching between the three tabs with the new navigation dock">
  <img src="docs/screenshots/beta/connection.gif" width="280" alt="VPN button motion through disconnected, connecting and connected states">
</p>

*Screenshots and animations are rendered from the actual Flutter widgets with simulated connections, servers, traffic and latency. They are not recordings of an Android device or network performance tests.*

## Features

- Protocol support inherited from upstream, including VLESS (REALITY and XHTTP), WireGuard, AmneziaWG, Tailscale, Cloudflare WARP, Shadowsocks and more.
- Subscriptions and server management, community adapters such as Forward VPN and Happ, and transferable HWID profiles.
- Per-app and rule-based routing, DNS configuration, multi-hop chains, load balancing, diagnostics and the JSON configuration editor.

See the [protocol documentation](docs/PROTOCOLS.md) and [advanced user guide](docs/ADVANCED_USER_GUIDE.md) for the full capabilities inherited from upstream.

## Installation and updates

When a fork APK is published, download it from [this repository's GitHub Releases](https://github.com/quiitar/MonetBox/releases). Until then, this beta is available as source; follow the [build guide](docs/BUILD.md) to try it.

The in-app GitHub updater checks this fork for compatible releases: stable installations stay on stable, and official RC/beta installations check published beta releases. It verifies the APK's SHA-256 digest and Android package, version and signing identity before handing off to the system installer. Installation still requires your confirmation. A differently signed APK cannot update an existing installation in place.

[How GitHub updates work](https://github.com/quiitar/MonetBox/blob/beta/docs/GITHUB_OTA.md)

## Documentation

| Get started | Develop and investigate |
| --- | --- |
| [User guide](docs/USER_GUIDE.md) | [Build instructions](docs/BUILD.md) |
| [Advanced user guide](docs/ADVANCED_USER_GUIDE.md) | [Development guide](docs/DEVELOPMENT_GUIDE.md) |
| [Network diagnostics](docs/DIAGNOSTICS.md) | [Architecture](docs/ARCHITECTURE.md) |
| [Protocols](docs/PROTOCOLS.md) | [Security model](docs/SECURITY.md) |
| [Icon & visual identity](https://github.com/quiitar/MonetBox/blob/beta/docs/branding/README.md) | [Contributing](CONTRIBUTING.md) |

The [upstream project](https://github.com/Leadaxe/LxBox) maintains the original client and broader engineering documentation. The [previous detailed README](https://github.com/quiitar/MonetBox/blob/04e56e5128663e58bb2d1d1ceb51c95a303e147a/README.md) is preserved in the fork's history; its interface screenshots and distribution links describe the upstream project, not the current beta.

## Beta validation

The final MonetBox source passed `flutter analyze`, the targeted regression run (209 passed, 3 skipped) and a final 71/71 focused run. The full Flutter suite recorded 11,671 passed, 62 skipped and one pre-existing failure concerning the debug record-fields API and `payload_id`, reproduced on the unchanged base.

Layouts and motion were checked at 400 dp and at 320 dp with 1.7× text scaling, including reduced motion. A fresh Android APK has not been installed or performance-tested on a physical device for this checkpoint. See the [verification record](https://github.com/quiitar/MonetBox/blob/beta/docs/spec/tasks/827-motion-dock-refinement.md).

## Credits and license

Based on [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox) and the [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) core, with thanks to the upstream authors and contributors.

MonetBox is distributed under the [GNU General Public License v3.0](LICENSE). Third-party licenses and attribution are documented in [LICENSING.md](https://github.com/quiitar/MonetBox/blob/beta/LICENSING.md).
