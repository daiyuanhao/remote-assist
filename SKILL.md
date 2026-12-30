---
name: remote-assist
description: 远程协助排障：让对方的 Windows 或 Mac 一键开启只认本机密钥的 SSH，然后由 AI 通过 SSH 执行诊断和修复，用完再一键关闭。用户说“远程帮人排查电脑”“连到对方电脑看看”“对方 Windows/Mac 出故障”“开个 SSH 让我连”，或配合 ToDesk/向日葵等远控软件做 AI 排障时使用。
---

# Remote Assist

对方电脑只需打开引导页、复制一条命令运行；之后所有排查都由 AI 通过 SSH 完成。

- 引导页：https://daiyuanhao.github.io/remote-assist/ （源文件 `docs/`，自动识别 Windows/Mac）
- 本机工具：`~/.agents/skills/remote-assist/scripts/ra`（`ra` 不带参数看全部子命令）
- 授权密钥：本机 `~/.ssh/id_rsa`（`RA_KEY` 可改），公钥注释统一为 `remote-assist`，关闭脚本按这个注释删除。
- 主机指纹固定在 `~/.cache/remote-assist/known_hosts`，不进 `~/.ssh/known_hosts`；会话日志在 `~/.cache/remote-assist/logs/<host>_<port>/<日期>.log`。

## 流程

1. **征得对方同意**，说明会开启远程命令通道、用完会关闭。
2. 把引导页链接发给对方（或通过远控软件在对方电脑上打开）。对方按页面操作，回传 `user`、`host`、`fingerprint`。开启后 SSH 只认密钥（密码登录被关闭）。自动关闭按空闲计时：`ra` 的每条命令（check/log/forget 除外，最多每 5 分钟一次）把关闭时间推到 2 小时之后，2 小时没有任何 `ra` 命令就关闭；另有开启时起算的 12 小时绝对上限，`ra` 推不过它。到点时电脑在睡眠或关机，醒来/开机后立即关闭。
   - Windows：Win+R 粘贴，Ctrl+Shift+Enter 以管理员运行；不行就右键开始 →「终端(管理员)」粘贴。
   - Mac：终端粘贴，输入一次开机密码。
   - 关闭时恢复开启前的状态：对方原本就在用 SSH/远程登录的，关闭后只删密钥和配置，不会把服务关掉。
3. 连通并固定指纹：`ra check <user>@<host> <fingerprint>`。指纹不一致就停止并告诉用户；一致后写入固定指纹，输出 `ok: Windows` / `ok: macOS` 和远端状态（OS 版本、芯片架构、管理员权限、系统代理、自动关闭时间、隧道）。之后的子命令都严格校验这个指纹，没 check 过会拒绝执行。
   - 回传了多个 IP 时，逐个试，能连上的那个就是。
   - 超时：多半不在同一网络或防火墙拦截。不同网段但可路由时直接用 IP。
   - 跨网络（对方在家、热点等）：让对方改用页面上「不在同一个网络时」的命令。它在开启 SSH 后再打一条 Pinggy 隧道（`win/tunnel.ps1` / `mac/tunnel.sh`），回传的 host 形如 `xxx.run.pinggy-free.link:34695`，直接 `ra check <user>@<host:port> <fingerprint>`，`ra` 的所有子命令都支持 `:port`。
   - 隧道安全：脚本在 SSH 未开启、未关闭密码登录或没有自动关闭任务时拒绝打隧道；端到端仍是 SSH，**必须校验 fingerprint**（Pinggy 只转发加密流量）。免费隧道每条只能用 60 分钟，脚本每 30 分钟提前打好下一条，`ra` 会经由还没断的旧隧道读到新地址并自动切过去（新地址必须出示已固定的指纹，否则不切），所以**一直用对方最初给的地址即可**，切换时会在 stderr 提示 `tunnel address renewed`。只有连续 30 分钟以上没执行任何 `ra` 命令、或对方网络中断过，才需要对方把窗口里最新的三行重发，再 `ra check` 新地址；长时间等待期间每 20 分钟左右跑一次 `ra status` 可避免掉线。关闭脚本和自动关闭会一并结束隧道。
   - 本机开着 Clash 等 TUN/Fake-IP 代理时，`ra` 默认通过 `scripts/ra-dial` 绑定默认物理网卡直连（并用物理网卡 DNS 解析真实 IP），**不影响本机正常代理，也不改系统路由**；直连不通时自动回退到系统默认路由。需要强制走系统代理/默认路由时设 `RA_DIRECT=0`，需要禁用连接复用时设 `RA_MUX=0`。
   - `ra` 默认启用 SSH `ControlMaster` 长连接复用（`ControlPersist=10m`），首次连上后后续命令复用同一通道，减少高频握手断连；`ra check` 内置最多 3 次重试，并区分“网络不可达”与“指纹不匹配”。
   - 同一 IP 换了一台电脑、或对方重装过系统，指纹会变：拿到新指纹重新 `ra check` 即可覆盖；`ra forget` 清掉旧的。
4. 排查：
   - 先跑诊断包：`ra diag <t>` 列出主题，`ra diag <t> overview`（系统概况）、`network`、`disk`、`printer`、`slow`，Windows 另有 `update`。全部只读。脚本在 `scripts/diag/{win,mac}/`，第一行注释就是主题说明；同类问题第二次出现时，把用到的命令沉淀成新主题。
   - 自定义命令：`ra run <t> '<命令>'` 或 `ra run <t> <<'EOF' ... EOF`，按 check 记下的系统自动用 PowerShell（Windows）或 bash（Mac）；也可以用 `ra ps` / `ra sh` 强制指定。PowerShell 输出 UTF-8，脚本大小不限（大脚本自动上传成文件执行），管理员账号的 SSH 会话本身就是提权的。
   - 传文件：`ra push <t> <本地> [远端路径]`、`ra pull <t> <远端路径> [本地]`（Windows 路径用正斜杠，如 `C:/Windows/INF/setupapi.dev.log`）。拉日志回来本地分析比远端 grep 灵活。
   - 先只读诊断，再动手。删任务、重启服务、改系统或安全设置、重启电脑前先问用户。
   - **安全闸门与脱敏（硬拦截）**：
     - `ra run` / `ps` / `sh` 会静态检查高危操作（递归删除、改服务/计划任务、改注册表/系统设置、关机重启、下载并执行、读凭据等），命中时返回**退出码 `5`** 并拒绝执行；AI 必须先向用户说明并征得同意，再加 `--ack-risk` 重试。
     - `ra pull` 默认拦截敏感路径（`.ssh`、`*.pem`/`*.key`、`.env`、浏览器 Cookies/密码库、Keychain、云/AI 工具凭据目录等），命中时返回**退出码 `5`**；确需拉取且用户同意时加 `--allow-sensitive`。
     - 命令输出（含本地会话日志）默认自动脱敏 Bearer/Basic 头、JWT、常见 API Token、`password`/`secret` 键值和私钥块；需要原文时显式加 `--raw`。
     - 命令默认超时 120 秒（超时退出码 `124`，`--timeout <秒>` 可调，`0` 不限），stdout 超过 1024 KB 自动截断保护上下文（完整脱敏输出保留在日志中，`--max-output-kb <KB>` 可调）。
   - Mac 的 SSH 会话默认没有「完全磁盘访问权限」，读 `~/Library/Mail`、`Safari` 等受保护目录会 `Operation not permitted`；需要时请对方在「系统设置 → 通用 → 共享 → 远程登录 ⓘ」打开「允许远程用户完全磁盘访问」，用完关掉。
   - 需要 sudo 的操作 Mac 上做不了（没有密码）；把命令交给对方在终端里执行。
5. 时间：正常使用不用管，`ra status` 显示当前关闭时间和上限。要长时间不操作（等对方回来、等更新装完）先 `ra extend <t> [小时]`（1–12，默认 4，从现在算），Windows 和 Mac 都可以，不需要 sudo；但不超过 12 小时上限。到了上限还要继续，请对方重新运行开启命令（重新开始 12 小时，指纹不变，`ra` 照常可用）。`ra shell` 交互会话只在进入时计一次，久用请穿插普通命令或先 extend。对方电脑若是本次更新前开启的（`ra status` 显示 `hard limit : = auto off`），关闭时间无法推后，仍按旧的 4 小时。
6. 结束：`ra off <t>` 远程关闭（Windows 立即触发自动关闭任务；Mac 一分钟内由自动关闭任务执行），连接随之断开。也可以让对方运行页面上的「关闭」命令。之后再 `ra check` 应当连不上，以此确认已关闭。
7. 收尾：按会话日志（`ra log <t>`）给用户一份结论：现象、原因、做了哪些改动、对方后续要注意什么。

## 免确认的只读命令

`ra status`、`ra diag`、`ra log` 只读取信息（`status` 和 `diag` 会顺带把自动关闭时间往后推），可以让 agent 不逐条询问；`run`、`ps`、`sh`、`push`、`off`、`shell` 会改动对方电脑，`pull` 会写本机文件，`check` 是信任新主机的一步，这些都保持逐条确认。调用时统一写成 `~/.agents/skills/remote-assist/scripts/ra ...`，规则才能匹配上。

各 agent 的放行规则各管各的，没有共用的地方，需要用户本人在各自的配置里加：

- Claude Code（`~/.claude/settings.json` 的 `permissions.allow`）：
  ```json
  "Bash(~/.agents/skills/remote-assist/scripts/ra status:*)",
  "Bash(~/.agents/skills/remote-assist/scripts/ra diag:*)",
  "Bash(~/.agents/skills/remote-assist/scripts/ra log:*)"
  ```
- Codex：看 `~/.codex/config.toml` 的 `approval_policy`；为 `never` 时本来就不询问，不需要加。需要逐条规则时写在 `~/.codex/rules/*.rules`，如 `prefix_rule(pattern=["~/.agents/skills/remote-assist/scripts/ra", "status"], decision="allow")`。
- Cursor：`~/.cursor/cli-config.json` 的 `permissions.allow` 按命令放行（`Shell(...)`）；若只能按命令名匹配，会把 `run`、`off` 一起放开，这种情况下不要加。

## 常用诊断（诊断包之外）

Windows 打印：`Get-Printer`、`Get-PrintJob`、`Get-CimInstance Win32_Printer`（DetectedErrorState）、`Get-WinEvent Microsoft-Windows-PrintService/Admin`、`C:\Windows\INF\setupapi.dev.log`、待重启标记 `HKLM:\...\WindowsUpdate\Auto Update\RebootRequired`。

Mac 打印：`lpstat -t`、`lpoptions -p <queue> -l`、`/var/log/cups/error_log`、`log show --last 1h --predicate 'process == "cupsd"'`。

## 修改与发布

- 这个目录就是 GitHub 仓库 `daiyuanhao/remote-assist` 的工作副本，Pages 从 `docs/` 发布。改完提交后运行 `scripts/publish`：推送并等到线上脚本与本地一致。
- 其他人 Fork 后运行 `scripts/setup <github-user>[/<repo>] [公钥路径]` 即可一键替换全部仓库地址、Pages URL 和公钥。
- 自测：`scripts/selftest` 用本机临时 sshd（非 root、只监听 127.0.0.1）跑一遍 `ra` 的指纹固定、执行、传文件、诊断包，并对全部脚本做 shellcheck 与 PowerShell 语法检查（需要 `pwsh`，可用 `PWSH=` 指定路径）。开启/关闭脚本会改系统设置，只能在真机上验证。
- 脚本输出保持纯 ASCII：Windows PowerShell 5.1 的 `irm` 对无 charset 的文本可能按错误编码解码。
- 换密钥时同时改 `docs/win/enable.ps1` 和 `docs/mac/enable.sh` 里的 `PubKey`，不要把带个人邮箱的原始注释发布出去。
