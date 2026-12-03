# Aether 本地插件校验工具 v1.0.0

适用 Windows PowerShell 5.1 / 7；不需要 Python、Rust、.NET 编译器、GitHub Token 或 Actions。使用已安装的正式客户端原生 SDK 引擎。

1. 在 v0.5.5 或后续兼容版本中先启动一次原生悬浮窗，生成本地 NativeBundles。
2. 下载同目录 Validate-AetherPlugin.ps1 和 Validate-AetherPlugin.cmd，放在一起。阅读脚本后双击 CMD；若 Windows 执行策略限制，请使用已批准脚本或企业管理员许可，不关闭系统安全策略。
3. 输入插件目录下的 plugin.json 路径。如有多个原生引擎缓存，手动选择对应正式版的 daozai.exe。不要选择插件作者提供的 EXE。
4. 确认源代码和引擎可信，输入 YES。脚本仅检查无额外权限的 SDK v1 JS/assets 插件。权限、GPU 材质、其他 SDK 版本走单独审核。
5. 成功后在文档/Aether-Plugin-Validation 中得到独立 ZIP、SHA-256、catalog.preview.json 和 validation-report.json。

也可在已授权 PowerShell 中直接运行：
```powershell
.\Validate-AetherPlugin.ps1 -Manifest 'D:\MyPlugin\plugin.json' -Engine 'C:\path\to\daozai.exe'
```

若管理员提供可信原生引擎 SHA-256，可加 -ExpectedEngineSha256 参数。未提供时只记录实际摘要，不代表已验证发布来源。

校验过程：清单、ID、权限、路径、文件大小 → 独立临时目录 → 原生 --plugin-test → --plugin-pack → --plugin-submit（只提交到临时本地目录）→ ZIP 与索引大小/SHA-256 比对 → 报告。失败保留本机诊断；成功删除临时目录。不会写生产 catalog、自动安装或上传，插件的本地报告可以伪造，不替代维护者使用可信正式引擎复核。原生 SDK 的权限控制不是完整操作系统沙箱，请只执行可信来源代码。

当前版本已提供脚本及命令入口；Windows 端到端运行尚需本机验收。原生校验命令已在正式版发布流程验证。源码来自：岛仔（原生 SDK MIT）。

## 社区自动投稿预览

下载同目录六个脚本，安装官方 GitHub CLI（https://cli.github.com/）。双击 Validate-And-Submit-AetherPlugin.cmd 即可校验后投稿；已有本地报告时双击 Submit-AetherPlugin.cmd 并选择 validation-report.json。首次授权自己的 GitHub 账号，之后复用登录。提交前确认公开源代码及许可证。ID 第一段须为 GitHub 用户名的小写，aether.*、srank.* 保留。自动创建个人 fork、独立提交分支及 PR 至 aether-submissions；不接触正式商城或管理员令牌。失败保留本地包，已创建的分支可能保留，不要重复提交同一版本。此版本尚未在真实第三方 Windows 账号端到端验证。
