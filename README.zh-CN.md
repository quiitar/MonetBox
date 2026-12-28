<h1 align="center"><img src="docs/branding/readme-cover.png" width="100%" alt="MonetBox"></h1>

<p align="center"><strong>可自定义的 Android VPN、代理与订阅客户端。</strong></p>
<p align="center"><a href="README.md">English</a> · <a href="README.ru.md">Русский</a> · <strong>简体中文</strong></p>
<p align="center"><strong><a href="https://github.com/quiitar/MonetBox/releases/latest">下载稳定版 APK</a></strong> · <a href="https://github.com/quiitar/MonetBox/releases">所有发布版本</a> · <a href="docs/QUICK_START.zh-CN.md">快速入门</a> · <a href="https://github.com/quiitar/community-payloads">适配器目录</a> · <a href="https://github.com/quiitar/community-themes">社区主题（格式预览）</a></p>

<p align="center">
  <img src="https://img.shields.io/badge/Android-7.0%2B-44785D?style=flat-square" alt="Android 7.0+">
  <img src="https://img.shields.io/badge/Material_3-Expressive-BE715C?style=flat-square" alt="Material 3 Expressive">
  <a href="https://github.com/quiitar/MonetBox/releases/latest"><img src="https://img.shields.io/github/v/release/quiitar/MonetBox?style=flat-square&amp;color=925A47" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-6A5147?style=flat-square" alt="GPL-3.0"></a>
</p>

## 界面预览

<p align="center">
  <a href="docs/screenshots/beta/home.png"><img src="docs/screenshots/beta/home.png" width="30%" alt="显示 VPN 状态、流量和服务器选择的主页"></a>
  <a href="docs/screenshots/beta/servers.png"><img src="docs/screenshots/beta/servers.png" width="30%" alt="显示配额和到期日期的订阅与服务器页面"></a>
  <a href="docs/screenshots/beta/settings.png"><img src="docs/screenshots/beta/settings.png" width="30%" alt="外观和应用设置"></a>
</p>

*截图和动态预览使用演示数据。*

<details>
<summary>查看动态界面</summary>

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="44%" alt="底部导航栏动画">
  <img src="docs/screenshots/beta/connection.gif" width="44%" alt="VPN 连接动画">
</p>

</details>

## 快速开始

1. 打开[最新稳定版](https://github.com/quiitar/MonetBox/releases/latest)，在 **Assets** 中下载 APK。大多数新款 Android 手机可选择 `arm64-v8a`，不确定设备架构时请选择 `universal`。
2. 在**服务器**页面添加订阅网址或受支持的服务器链接。如果服务商要求特定的客户端配置，请选择[社区适配器](https://github.com/quiitar/community-payloads)。
3. 返回主页并启动连接，然后确认 Android 的 VPN 权限请求。可以手动选择服务器，也可以让应用测试并自动选择。

[更新与签名验证（英文）](docs/GITHUB_OTA.md) · [迁移与备份（英文）](docs/MIGRATION.md)

## 主要功能

| 功能 | 用途 |
| --- | --- |
| 连接主页 | 手动或自动选择服务器，并查看连接状态、延迟和实时流量。 |
| 订阅管理 | 刷新服务器列表，查看流量和到期时间，为兼容的适配器迁移设备配置。 |
| Material 3 Expressive | 支持 Android 动态配色、六种强调色方案，以及浅色、深色和 AMOLED 纯黑主题。应用尊重 Android 的减少动画设置。 |
| 网络控制 | 设置应用分流、路由和 DNS，并使用多跳链路、负载均衡和诊断。 |
| 协议支持 | 支持 VLESS（REALITY 或 XHTTP）、WireGuard、AmneziaWG、Tailscale、Cloudflare WARP、Shadowsocks 和[更多协议（英文）](docs/PROTOCOLS.md)。 |

界面支持简体中文、英语和俄语。

## 主题工作室

创建自己的浅色、深色和纯黑 AMOLED 主题，从配色、形状到常规按钮标签、导航及动效。可为支持的操作自定义声音和振动，包括短小的本地音频，也可以保留默认反馈。在应用前预览修改；声音和振动需要单独的本地授权。

在 **MonetBox 2.27.4 构建**中，打开 **设置 → 外观 → 主题工作室**。2.27.3 及更早的稳定版 APK 不包含主题工作室。[主题工作室指南](docs/THEME_STUDIO.zh-CN.md)介绍支持的设置与安全限制。[社区主题画廊](https://github.com/quiitar/community-themes)仍是 v1 格式预览，并非包含反馈配置的 v3 主题目录。

## 文档与参与项目

| 使用 MonetBox | 开发 MonetBox |
| --- | --- |
| [简体中文快速入门](docs/QUICK_START.zh-CN.md) | [构建说明（英文）](docs/BUILD.md) |
| [高级设置（英文）](docs/ADVANCED_USER_GUIDE.md) | [架构（英文）](docs/ARCHITECTURE.md) |
| [网络诊断（英文）](docs/DIAGNOSTICS.md) | [贡献指南](CONTRIBUTING.md#如何参与) |
| [隐私政策（英文）](docs/PRIVACY_POLICY.md) | [构建与测试结果](https://github.com/quiitar/MonetBox/actions) |
| [安全模型（英文）](docs/SECURITY.md) | [报告安全漏洞（英文）](SECURITY.md) |

[完整文档目录（英文）](docs/README.md) · [beta 预览开发分支](https://github.com/quiitar/MonetBox/tree/beta)

## MonetBox 项目

<p align="center"><img src="docs/branding/ecosystem.svg" width="100%" alt="MonetBox · Community Payloads · Community Themes"></p>

| 项目 | 内容 |
| --- | --- |
| **MonetBox** | Android 客户端与稳定版 APK。 |
| [Community Payloads](https://github.com/quiitar/community-payloads) | 订阅请求适配器与已发布的目录。 |
| [Community Themes](https://github.com/quiitar/community-themes) | 外观配置画廊与便携主题格式预览。 |

## 致谢与许可证

MonetBox 是 [L×Box](https://github.com/Leadaxe/LxBox) 的分支，使用 [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) 核心。感谢两个项目的作者和贡献者。

采用 [GNU GPL v3.0](LICENSE) 许可证。参见[第三方组件许可证与署名](LICENSING.md)。
