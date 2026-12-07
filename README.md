# Remote Assist

一键让 Windows / Mac 开启只认协助者密钥的 SSH，供远程排障使用；4 小时后自动关闭，关闭时恢复开启前的状态。

- 引导页（给被协助的人）：https://daiyuanhao.github.io/remote-assist/
- `docs/`：引导页和开启、关闭、跨网络隧道脚本（GitHub Pages 发布这个目录）
- `scripts/ra`：协助者一侧的工具：校验并固定主机指纹、执行命令、诊断包、传文件、延长或远程关闭、会话日志
- `scripts/diag/`：只读诊断包（overview / network / disk / printer / slow / update）
- `scripts/selftest`：本机临时 sshd 上的自测
- `SKILL.md`：给 AI 助手的使用说明

安全边界：开启期间 SSH 密码登录关闭，只有 `remote-assist` 注释的那把公钥能登录；跨网络隧道只转发加密的 SSH 流量，协助者必须校验对方回传的主机指纹。
