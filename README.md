<h1 align="center"><img src="docs/branding/readme-cover.png" width="100%" alt="MonetBox"></h1>

<p align="center"><strong>A customizable Android client for VPN connections, proxy servers, and subscriptions.</strong></p>
<p align="center"><strong>English</strong> · <a href="README.ru.md">Русский</a> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center"><strong><a href="https://github.com/quiitar/MonetBox/releases/latest">Download stable APK</a></strong> · <a href="https://github.com/quiitar/MonetBox/releases">All releases</a> · <a href="docs/QUICK_START.md">Quick start</a> · <a href="https://github.com/quiitar/community-payloads">Adapter catalog</a> · <a href="https://github.com/quiitar/community-themes">Community themes (format preview)</a></p>

<p align="center">
  <img src="https://img.shields.io/badge/Android-7.0%2B-44785D?style=flat-square" alt="Android 7.0+">
  <img src="https://img.shields.io/badge/Material_3-Expressive-BE715C?style=flat-square" alt="Material 3 Expressive">
  <a href="https://github.com/quiitar/MonetBox/releases/latest"><img src="https://img.shields.io/github/v/release/quiitar/MonetBox?style=flat-square&amp;color=925A47" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-6A5147?style=flat-square" alt="GPL-3.0"></a>
</p>

## A look inside

<p align="center">
  <a href="docs/screenshots/beta/home.png"><img src="docs/screenshots/beta/home.png" width="30%" alt="Dashboard with VPN status, traffic and server selection"></a>
  <a href="docs/screenshots/beta/servers.png"><img src="docs/screenshots/beta/servers.png" width="30%" alt="Subscriptions and servers with quota and expiry details"></a>
  <a href="docs/screenshots/beta/settings.png"><img src="docs/screenshots/beta/settings.png" width="30%" alt="Appearance and application settings"></a>
</p>

*Screenshots and motion previews use demonstration data.*

<details>
<summary>See the interface in motion</summary>

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="44%" alt="Navigation dock animation">
  <img src="docs/screenshots/beta/connection.gif" width="44%" alt="VPN connection animation">
</p>

</details>

## Get started

1. Open the [latest stable release](https://github.com/quiitar/MonetBox/releases/latest) and download the APK under **Assets**. Choose `arm64-v8a` for most modern Android phones or `universal` if you are unsure.
2. Open **Servers** and add a subscription URL or a supported server link. If your provider requires a particular client profile, select a [community adapter](https://github.com/quiitar/community-payloads).
3. Return to the dashboard, tap **Start**, and confirm Android’s VPN permission request. You can select a server manually or let the app test and choose one.

[Updates and signature checks](docs/GITHUB_OTA.md) · [Migration and backups](docs/MIGRATION.md)

## What you can do

| Feature | What it gives you |
| --- | --- |
| Connection dashboard | Pick a server manually or use automatic selection. See status, latency and live traffic. |
| Subscription management | Refresh subscriptions, track usage and expiry, and use portable device profiles with compatible adapters. |
| Material 3 Expressive | Use Android dynamic colors, six accent palettes, light, dark or AMOLED themes. The app respects Android’s reduced-motion preference. |
| Network control | Set up app split tunneling, routing and DNS. Use multi-hop chains, load balancing, and diagnostics. |
| Protocol support | Use VLESS with REALITY or XHTTP, WireGuard, AmneziaWG, Tailscale, Cloudflare WARP, Shadowsocks and [more](docs/PROTOCOLS.md). |

The app is available in English, Russian, and Simplified Chinese.

## Theme Studio (development preview)

The next appearance editor is designed for personal light, dark and AMOLED themes, from colors and shapes to ordinary button labels, navigation and animations. Customize sound and vibration for supported actions, including short local audio clips, or keep the standard feedback. Preview changes before applying them; sound and vibration require separate local approval.

**Not part of the current stable APK.** Read the [Theme Studio development guide](docs/THEME_STUDIO.md) for the planned workflow, supported controls and safety limits. The [community theme gallery](https://github.com/quiitar/community-themes) currently publishes format v1 examples, not ready-to-install themes for the stable release.

## Documentation and contributing

| Use MonetBox | Work on MonetBox |
| --- | --- |
| [User guide](docs/USER_GUIDE.md) | [Build instructions](docs/BUILD.md) |
| [Advanced setup](docs/ADVANCED_USER_GUIDE.md) | [Architecture](docs/ARCHITECTURE.md) |
| [Network diagnostics](docs/DIAGNOSTICS.md) | [Contributing](CONTRIBUTING.md) |
| [Privacy policy](docs/PRIVACY_POLICY.md) | [Build and test results](https://github.com/quiitar/MonetBox/actions) |
| [Security model](docs/SECURITY.md) | [Report a security vulnerability](SECURITY.md) |

[Full documentation index](docs/README.md) · [Preview development](https://github.com/quiitar/MonetBox/tree/beta)

## MonetBox projects

<p align="center"><img src="docs/branding/ecosystem.svg" width="100%" alt="MonetBox · Community Payloads · Community Themes"></p>

| Project | What you’ll find |
| --- | --- |
| **MonetBox** | Android client and stable APK releases. |
| [Community Payloads](https://github.com/quiitar/community-payloads) | Subscription request adapters and the published catalog. |
| [Community Themes](https://github.com/quiitar/community-themes) | Preview gallery and specification for portable appearance profiles. |

## Credits and license

MonetBox is a fork of [L×Box](https://github.com/Leadaxe/LxBox) and uses the [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) core. Thanks to the authors and contributors of both projects.

Distributed under the [GNU GPL v3.0](LICENSE). See [third-party licenses and attribution](LICENSING.md).
