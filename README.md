# FF14 Srank Desktop · 官方安装包

> [!IMPORTANT]
> **临时停服维护公告｜2026 年 12 月 7 日**
>
> FF14 Srank Desktop 即日起进入临时维护安排，为后续 1.0 Fusion 大版本进行架构调整、全国服四线同步、计算引擎与界面升级准备。维护期间请暂缓安装或更新测试版本；在线同步与实时提醒如出现异常，请以游戏内实际情况为准。请保留本地配置及历史数据，无需卸载程序。
>
> 恢复时间待定，以后续正式公告为准。感谢各位玩家的理解与支持。本公告仅针对桌面端。

这里是 **FF14 Srank Desktop 的公开下载仓库**，仅提供 Windows 安装包、SHA-256 校验文件和公开版本说明。

## 最新稳定版

**v0.3.1 · Windows x64**

- [下载 v0.3.1 完整版 ZIP](https://github.com/2077-SA/FF14-Srank-Desktop-Releases/releases/download/v0.3.1/FF14-Srank-Desktop-win-x64.zip)
- [查看发布公告和 SHA-256 校验文件](https://github.com/2077-SA/FF14-Srank-Desktop-Releases/releases/tag/v0.3.1)
- [查看全部版本](https://github.com/2077-SA/FF14-Srank-Desktop-Releases/releases)

下载后解压压缩包，**保留两个 EXE 在同一文件夹**，然后打开 `FF14 Srank Desktop.exe`。不要只复制主程序而丢失独立更新助手。

## 从旧版迁移到新的下载渠道

旧的 `v0.3.0` 和 `v0.3.0-preview.*` 内置的检查更新地址指向已设为私有的源码仓库。普通玩家因此可能无法通过旧程序自动发现新版。

**请首次手动下载安装 `v0.3.1` 完整 ZIP**；`v0.3.1` 的更新器已经指向这个公开仓库，此后的公开版本可继续通过程序内的「检查更新」发现。更换 EXE 前建议备份本地用户数据；安装包只含主程序和更新助手，不含或清空用户数据。

## 安全说明

- **本公开仓库不包含桌面 C# 源码、内部实现、SQLite 玩家数据、API 密钥或私有配置。** 正式源码和开发历史保存在单独的私有仓库。
- Release 中的 `.sha256` 用于校验 ZIP 完整性，不等于 Windows 代码签名，也不保证客户端无法被逆向分析。
- 不要在 Issue、反馈或提交记录中上传密码、令牌、玩家数据库或其他敏感文件。
- 只有在公开 Release 包含完整 ZIP、SHA-256 文件并通过验证后，才应向玩家推广。

> 旧版安装包可能仍指向以前的更新地址；不要把 Private 源码仓库重新改成 Public 来恢复下载。
