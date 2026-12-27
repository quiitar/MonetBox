<p align="center">
  <img src="docs/branding/monetbox-icon.png" width="104" height="104" alt="MonetBox">
</p>

<h1 align="center">MonetBox</h1>
<p align="center"><strong>Android VPN 与代理客户端</strong></p>
<p align="center">管理 VPN 连接和订阅、配置流量路由并个性化界面，基于 sing-box-lx 核心。</p>

<p align="center">
  <a href="docs/BUILD.md"><img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white" alt="Android 7.0+"></a>
  <img src="https://img.shields.io/badge/Material_3-Expressive-FFBDA5?style=flat-square&amp;labelColor=301A13&amp;color=FFBDA5" alt="Material 3 Expressive">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-8A4B31?style=flat-square" alt="GPL-3.0"></a>
</p>

<p align="center"><a href="README.md">English</a> · <a href="README.ru.md">Русский</a> · <b>简体中文</b></p>
<p align="center"><strong><a href="https://github.com/quiitar/MonetBox/releases">发布版本与 APK</a></strong> · <a href="docs/USER_GUIDE.md">用户指南</a> · <a href="https://github.com/quiitar/community-payloads">社区适配器</a></p>

<p align="center">
  <img src="docs/screenshots/beta/home.png" width="30%" alt="VPN 主页">
  <img src="docs/screenshots/beta/servers.png" width="30%" alt="服务器和订阅">
  <img src="docs/screenshots/beta/settings.png" width="30%" alt="外观与设置">
</p>

## 功能

- **一键连接。** 手动或自动选择服务器，在主页查看连接状态、延迟和实时流量。
- **管理订阅。** 导入兼容链接、刷新订阅并查看流量配额和到期时间。
- **个性化体验。** 首次启动设置与预览、Material 3 Expressive、Android 动态配色、六种强调色方案、浅色、深色和 AMOLED 纯黑主题。
- **连接控制。** 按应用分流、规则路由、DNS、多跳链路、负载均衡和网络诊断。
- **社区适配器。** 在 [community-payloads 目录](https://github.com/quiitar/community-payloads) 查找或贡献订阅适配器，包括 Forward VPN 和 Happ。设置中支持迁移 HWID 设备配置。
- **多种协议。** VLESS（REALITY 和 XHTTP）、WireGuard、AmneziaWG、Tailscale、Cloudflare WARP、Shadowsocks 等 [更多协议](docs/PROTOCOLS.md)。

界面支持简体中文、英语和俄语，并尊重 Android 系统减少动画的设置。

## 动态界面

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="46%" alt="底部导航栏动画">
  <img src="docs/screenshots/beta/connection.gif" width="46%" alt="VPN 连接动画">
</p>

*界面截图和动画使用演示数据。*

## 安装和更新

1. 打开 [GitHub Releases](https://github.com/quiitar/MonetBox/releases)，选择适合设备的已发布 APK。
2. 日常使用建议选择稳定版，体验新功能请选择标有 prerelease 的预览版。
3. 在 **设置 → 更新** 中检查更新。支持此功能的 GitHub 安装版本可以开启或关闭测试版更新。

GitHub 更新功能在提交给 Android 系统安装程序前验证 APK 的 SHA-256 摘要、软件包、版本及签名。安装仍需用户确认。如果旧 APK 使用不同签名密钥，请在替换前将设置、订阅及所需的 HWID 设备配置备份到应用之外。

[更新指南（英文）](docs/GITHUB_OTA.md)

## 文档与参与项目

| 使用指南 | 开发指南 |
| --- | --- |
| [用户指南](docs/USER_GUIDE.md) | [构建说明](docs/BUILD.md) |
| [高级用户指南](docs/ADVANCED_USER_GUIDE.md) | [开发指南](docs/DEVELOPMENT_GUIDE.md) |
| [网络诊断](docs/DIAGNOSTICS.md) | [架构](docs/ARCHITECTURE.md) |
| [安全模型](docs/SECURITY.md) | [贡献指南](CONTRIBUTING.md) |
| [迁移指南](docs/MIGRATION.md) | [构建与测试结果](https://github.com/quiitar/MonetBox/actions) |

预览开发请关注 [beta 分支](https://github.com/quiitar/MonetBox/tree/beta)。

## 致谢与许可证

MonetBox 基于 [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox) 和 [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) 核心。感谢这些项目的作者和贡献者。

采用 [GNU GPL v3.0](LICENSE) 许可证。第三方组件许可证及署名见 [LICENSING.md](LICENSING.md)。
