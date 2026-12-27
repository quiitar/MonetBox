<p align="center">
  <img src="docs/branding/monetbox-icon.png" width="112" height="112" alt="MonetBox app icon">
</p>

<h1 align="center">MonetBox</h1>
<p align="center"><strong>Android VPN 与代理客户端</strong></p>
<p align="center">基于 <a href="https://github.com/Leadaxe/sing-box-lx">sing-box-lx</a> 核心的开源客户端，用于管理连接、订阅和流量路由。</p>

<p align="center">
  <a href="docs/BUILD.md"><img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white" alt="Android 7.0+"></a>
  <img src="https://img.shields.io/badge/Material_3-Expressive-FFBDA5?style=flat-square&amp;labelColor=301A13&amp;color=FFBDA5" alt="Material 3 Expressive">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-8A4B31?style=flat-square" alt="GPL-3.0"></a>
  <a href="https://github.com/quiitar/MonetBox/tree/beta"><img src="https://img.shields.io/badge/Channel-beta_source-8A4B31?style=flat-square" alt="Beta source"></a>
</p>

<p align="center"><a href="README.md">English</a> · <a href="README.ru.md">Русский</a> · <b>简体中文</b></p>
<p align="center"><a href="https://github.com/quiitar/MonetBox/tree/beta">Beta 源代码</a> · <a href="https://github.com/quiitar/MonetBox/releases">发布页</a> · <a href="docs/USER_GUIDE.md">用户指南</a></p>

> **独立分支。** MonetBox（原名 L×Box）基于 [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox)。本项目的稳定版和测试版通过自己的 [GitHub Releases](https://github.com/quiitar/MonetBox/releases) 分发；上游项目的发布版本和应用商店版本独立分发。预览开发位于 [beta 分支](https://github.com/quiitar/MonetBox/tree/beta)。

<p align="center">
  <img src="docs/screenshots/beta/home.png" width="245" alt="主页：VPN 连接状态、流量和当前路由">
  <img src="docs/screenshots/beta/servers.png" width="245" alt="服务器：订阅、流量配额、自动选择和延迟">
  <img src="docs/screenshots/beta/settings.png" width="245" alt="设置：外观、设备配置、适配器和路由">
</p>

## 全新界面

- **主页。** 连接或断开 VPN，查看当前路由和流量，并在主页切换服务器。
- **服务器。** 添加和刷新订阅，查看可用配额与到期时间，手动或自动选择服务器。
- **设置。** 系统主题、浅色、深色和 AMOLED 纯黑模式，以及设备配置、社区适配器、应用分流和路由模式。高级工具仍然保留。

新版界面采用 Material 3 Expressive 设计、Android 动态配色、适配不同屏幕的布局和可中断动画，并尊重系统减少动画的设置。界面支持简体中文、英语和俄语。

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="280" alt="通过新的底部导航栏切换三个标签页">
  <img src="docs/screenshots/beta/connection.gif" width="280" alt="VPN 按钮在断开、连接中和已连接状态之间的动画">
</p>

*截图和动画由实际 Flutter 界面组件使用模拟的连接、服务器、流量及延迟数据渲染，并非 Android 真机录像或网络性能测试。*

## 功能

- 继承上游项目的协议支持，包括 VLESS（REALITY 和 XHTTP）、WireGuard、AmneziaWG、Tailscale、Cloudflare WARP 和 Shadowsocks 等。
- 订阅与节点管理、Forward VPN 和 Happ 等社区适配器，以及可迁移的 HWID 设备配置。
- 按应用和规则路由、DNS 配置、多跳链路、负载均衡、诊断和 JSON 配置编辑器。

完整功能请参阅[协议文档（英文）](docs/PROTOCOLS.md)和[高级用户指南（英文）](docs/ADVANCED_USER_GUIDE.md)。

## 安装和更新

请从[本仓库的 GitHub Releases](https://github.com/quiitar/MonetBox/releases)下载已发布的 APK。日常使用建议选择稳定版，测试新功能请选择标有 prerelease 的版本。也可参考[构建指南（英文）](docs/BUILD.md)自行构建。

内置 GitHub 更新功能检查本项目的兼容版本：稳定版默认使用稳定通道，正式 RC/Beta 版默认使用测试通道。GitHub 安装版本可在“设置 → 更新”中选择通道。向 Android 系统安装程序提交 APK 之前，应用会校验 SHA-256 文件摘要、Android 软件包、版本及签名。安装仍需用户确认。签名密钥不同的 APK 无法直接覆盖原有安装。

[GitHub 更新机制（英文）](docs/GITHUB_OTA.md)

## 文档

| 使用指南 | 开发与排查 |
| --- | --- |
| [用户指南](docs/USER_GUIDE.md) | [构建说明](docs/BUILD.md) |
| [高级用户指南](docs/ADVANCED_USER_GUIDE.md) | [开发指南](docs/DEVELOPMENT_GUIDE.md) |
| [网络诊断](docs/DIAGNOSTICS.md) | [架构](docs/ARCHITECTURE.md) |
| [协议](docs/PROTOCOLS.md) | [安全模型](docs/SECURITY.md) |
| [图标与视觉标识](docs/branding/README.md) | [贡献指南](CONTRIBUTING.md) |

[上游项目](https://github.com/Leadaxe/LxBox)维护原版客户端和更完整的技术文档。[此前的详细 README](https://github.com/quiitar/MonetBox/blob/04e56e5128663e58bb2d1d1ceb51c95a303e147a/README.zh-CN.md)保留在本分支历史记录中。其界面截图和下载链接对应原项目，并非当前 Beta 版。

## 发布验证

具体发布提交的静态分析、测试、构建和签名验证结果请参阅 [GitHub Actions](https://github.com/quiitar/MonetBox/actions)。历史 Beta 版的验证记录另行保存。

布局和动画已在 400 dp 宽度及 320 dp 宽度、字体放大至 1.7 倍的条件下测试，并覆盖减少动画模式。当前版本尚未进行新 APK 的 Android 真机安装及性能测试。[验证记录（英文）](https://github.com/quiitar/MonetBox/blob/beta/docs/spec/tasks/827-motion-dock-refinement.md)。

## 致谢与许可证

本项目基于 [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox) 和 [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) 核心。感谢上游项目的作者和贡献者。

MonetBox 采用 [GNU GPL v3.0](LICENSE) 许可证。第三方组件许可证及署名见 [LICENSING.md](LICENSING.md)。
