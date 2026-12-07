---
name: remote-assist
description: 远程协助排障：让对方的 Windows 或 Mac 一键开启只认本机密钥的 SSH，然后由 AI 通过 SSH 执行诊断和修复，用完再一键关闭。用户说“远程帮人排查电脑”“连到对方电脑看看”“对方 Windows/Mac 出故障”“开个 SSH 让我连”，或配合 ToDesk/向日葵等远控软件做 AI 排障时使用。
---

# Remote Assist

对方电脑只需打开引导页、复制一条命令运行；之后所有排查都由 AI 通过 SSH 完成。

- 引导页：https://daiyuanhao.github.io/remote-assist/ （源文件 `site/`，自动识别 Windows/Mac）
- 本机工具：`~/.agents/skills/remote-assist/scripts/ra`
- 授权密钥：本机 `~/.ssh/id_rsa.pub`，注释统一为 `remote-assist`，关闭脚本按这个注释删除。

## 流程

1. **征得对方同意**，说明会开启远程命令通道、用完会关闭。
2. 把引导页链接发给对方（或通过远控软件在对方电脑上打开）。对方按页面操作，回传 `user`、`host`、`fingerprint`。开启后 SSH 只认密钥（密码登录被关闭），4 小时后自动关闭。
   - Windows：Win+R 粘贴，Ctrl+Shift+Enter 以管理员运行。
   - Mac：终端粘贴，输入一次开机密码。
3. 检查连通：`ra check <user>@<host> <fingerprint>`，先核对主机指纹，不一致就停止并告诉用户；一致后输出 `ok: Windows` / `ok: macOS`。
   - 超时：多半不在同一网络或防火墙拦截。不同网段但可路由时直接用 IP。
   - 跨网络（对方在家、热点等）：让对方改用页面上「不在同一个网络时」的命令。它在开启 SSH 后再打一条 Pinggy 隧道（`win/tunnel.ps1` / `mac/tunnel.sh`），回传的 host 形如 `xxx.run.pinggy-free.link:34695`，直接 `ra check <user>@<host:port> <fingerprint>`，`ra` 的所有子命令都支持 `:port`。
   - 隧道安全：脚本在 SSH 未开启、未关闭密码登录或没有自动关闭任务时拒绝打隧道；端到端仍是 SSH，**必须校验 fingerprint**（Pinggy 只转发加密流量）。免费隧道 60 分钟断一次，自动重连后地址会变，需要对方重发。关闭脚本和自动关闭会一并结束隧道。
   - 本机若开着 Clash 等 TUN 代理，内网 IP 可能被代理接走（`route -n get <ip>` 走 utun），表现为端口能连但 SSH 立刻断开；连 Pinggy 地址不受影响。
4. 排查：
   - Windows：`ra ps <user>@<host> <<'EOF' ... EOF`（PowerShell，UTF-8 输出，管理员账号的 SSH 会话本身就是提权的）。
   - Mac：`ra sh <user>@<host> <<'EOF' ... EOF`。
   - 先只读诊断，再动手。删任务、重启服务、改系统或安全设置、重启电脑前先问用户。
5. 结束后让对方运行页面上的「关闭」命令（或由 AI 远程执行 `site/win/disable.ps1` / `site/mac/disable.sh` 的内容，执行后连接会断开）。

## 常用诊断

Windows 打印：`Get-Printer`、`Get-PrintJob`、`Get-CimInstance Win32_Printer`（DetectedErrorState）、`Get-WinEvent Microsoft-Windows-PrintService/Admin`、`C:\Windows\INF\setupapi.dev.log`、待重启标记 `HKLM:\...\WindowsUpdate\Auto Update\RebootRequired`。

Mac 打印：`lpstat -t`、`lpoptions -p <queue> -l`、`/var/log/cups/error_log`、`log show --last 1h --predicate 'process == "cupsd"'`。

## 修改与发布

- 改完 `site/` 后发布：`scripts/publish`（推送到 GitHub 仓库 `daiyuanhao/remote-assist` 的 Pages）。
- 脚本输出保持纯 ASCII：Windows PowerShell 5.1 的 `irm` 对无 charset 的文本可能按错误编码解码。
- 换密钥时同时改 `site/win/enable.ps1` 和 `site/mac/enable.sh` 里的 `PubKey`，不要把带个人邮箱的原始注释发布出去。
