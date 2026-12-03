# Aether Store · 投稿队列

此分支仅存放待审核／已审核的公开社区投稿，**不是正式商城**。客户端读取的正式目录仍是 aether-store/plugins/stable/catalog.json。

使用 [本地校验与自动投稿工具](https://github.com/2077-SA/FF14-Srank-Desktop-Releases/tree/aether-store/plugins/tools/local-validator)。首次使用需安装 GitHub CLI 并授权自己的 GitHub 账号；不需要私有源码仓库权限，不需要维护者 Token。

每个 PR 只能新增一对文件：
```
plugins/submissions/<github-login>/<plugin-id>/<version>/plugin.zip
plugins/submissions/<github-login>/<plugin-id>/<version>/submission.json
```
必须是可信 SDK v1 无权限 JS/assets 插件，包含源代码和资源，并声明可分发许可。投稿数据与代码均公开。不得提交游戏资料、个人信息、密钥、二进制程序或修改工作流、正式目录。首发插件 ID 必须以 GitHub 用户名（小写）作为第一段；aether.*、srank.* 保留。后续更新需原账号，且版本递增。拒绝任何重复或降级版本。

自动结构检查通过不等于上架。维护者审核许可、内容与安全后合并 PR；随后由独立 Windows 原生校验和受保护发布任务处理。不能保证所有投稿都通过；失败留在投稿队列，正式目录不变。不得将未经审核的投稿直接合并。管理员须核查审核检查状态并保护 main、aether-submissions、aether-store 分支。
