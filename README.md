# Remote Assist

远程排障用的一次性 SSH 通道。被协助的人在自己的 Windows 或 Mac 上复制粘贴一条命令，电脑就开启一个**只认协助者密钥**的 SSH；协助者（以及 TA 的 AI 助手）通过 SSH 诊断和修复，用完一键关闭；忘了关，也会在 2 小时没人用之后自动关闭（最长 12 小时）。

适合和 ToDesk、向日葵、UU 远程这类远控软件配合：远控负责看屏幕，SSH 负责让 AI 直接执行命令、读日志、传文件。

- 引导页（发给被协助的人）：https://daiyuanhao.github.io/remote-assist/
- 支持：Windows 10/11（使用系统自带的 OpenSSH）；macOS 需要支持 `/etc/ssh/sshd_config.d`，太老的版本开启脚本会直接提示不支持

## 工作方式

```
被协助的人                                   协助者
──────────                                   ──────
打开引导页，复制「开启」命令运行
  ├─ 开启 SSH 服务，关闭密码登录
  ├─ 写入协助者公钥（注释 remote-assist）
  ├─ 记下 SSH 原来是否在用
  └─ 安排自动关闭：2 小时没人用就关，最长 12 小时
回传 user / host / fingerprint  ───────────▶  ra check user@host SHA256:...
                                               ├─ 校验并锁定主机指纹
                                               └─ 识别 Windows / macOS
                                             ra diag / run / push / pull ...
                                             ra off（或对方运行「关闭」命令）
  ├─ 删除公钥，恢复密码登录设置
  └─ SSH 恢复成开启前的状态
```

不在同一个网络时，引导页上的「跨网络」命令会在开启 SSH 之后再通过 [Pinggy](https://pinggy.io) 打一条 TCP 隧道，回传的 host 形如 `xxx.run.pinggy-free.link:34695`。隧道只转发加密的 SSH 流量，端到端校验仍然靠主机指纹。

## 快速开始（协助者）

1. 把引导页链接发给对方，说明会开启远程命令通道、用完会关闭，征得同意。
2. 对方按页面操作：
   - Windows：<kbd>Win</kbd>+<kbd>R</kbd> 粘贴，<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Enter</kbd> 以管理员身份运行。
   - Mac：打开「终端」粘贴回车，输入一次开机密码。
3. 对方回传三行信息后：

   ```bash
   ra check alice@192.168.1.23 SHA256:xxxxxxxx   # 指纹不一致会拒绝连接
   ra diag alice@192.168.1.23 overview           # 先看系统概况
   ra run  alice@192.168.1.23 'Get-Printer'      # 执行任意命令
   ra off  alice@192.168.1.23                    # 用完关闭
   ```

`ra` 在 `scripts/ra`，建议链接到 PATH：`ln -s "$PWD/scripts/ra" /usr/local/bin/ra`。

## `ra` 命令

目标写作 `user@host`，走隧道时加端口 `user@host:port`。

| 命令 | 作用 |
| --- | --- |
| `ra check <t> [SHA256:fp]` | 校验指纹并锁定，测试密钥登录，显示系统和自动关闭时间。之后的命令都要求先 check |
| `ra run <t> [选项] [命令]` | 执行命令或标准输入里的脚本；Windows 用 PowerShell，Mac 用 bash |
| `ra ps` / `ra sh <t> [选项] [命令]` | 强制用 PowerShell / bash |
| `ra diag <t> [主题]` | 只读诊断包；不带主题列出全部 |
| `ra push <t> <本地> [远端]` | 上传文件或文件夹（默认放到对方主目录） |
| `ra pull <t> [选项] <远端> [本地]` | 下载文件或文件夹（Windows 路径用正斜杠，如 `C:/Windows/INF/setupapi.dev.log`） |
| `ra shell <t>` | 交互式会话 |
| `ra status <t>` | 系统版本、芯片架构、权限、代理、SSH、隧道和自动关闭状态 |
| `ra extend <t> [小时]` | 没有操作也保持开启到从现在起 N 小时（1–12，默认 4），不超过 12 小时上限 |
| `ra off <t>` | 远程关闭，连接随之断开 |
| `ra log <t>` | 会话日志位置；每次 run / diag / push / pull 都有记录 |
| `ra forget <t>` | 清除已锁定的主机指纹 |

PowerShell 输出统一为 UTF-8，中文不乱码；脚本大小不限（大脚本会上传成文件再执行）。

常用安全选项（可写在 `<t>` 之前或之后）：

| 选项 | 作用 |
| --- | --- |
| `--ack-risk` | 放行命中高危风险检查的命令（未加时拦截并返回退出码 `5`） |
| `--allow-sensitive` | 放行 `ra pull` 对敏感路径/文件的拉取（未加时拦截并返回退出码 `5`） |
| `--timeout <秒>` | 单条命令超时时间（默认 `120`，`0` 不限，超时返回 `124`） |
| `--max-output-kb <KB>` | 终端 stdout 截断上限（默认 `1024`，`0` 不限；完整脱敏输出仍保留在日志） |
| `--raw` | 关闭本次输出自动脱敏 |

环境变量：`RA_KEY`（私钥，默认 `~/.ssh/id_rsa`）、`RA_HOME`（指纹、日志目录，默认 `~/.cache/remote-assist`）、`RA_DIRECT`（默认 `1`，自动绕过本机 TUN/Fake-IP 代理直连；设 `0` 走系统默认路由）、`RA_MUX`（默认 `1`，启用 SSH `ControlMaster` 10 分钟长连接复用；设 `0` 关闭）、`RA_IFACE`（手动指定直连物理网卡，默认自动取 `default` 出口网卡）、`RA_TIMEOUT`（默认超时秒数）、`RA_MAX_OUTPUT_KB`（默认截断 KB）、`RA_REDACT`（默认 `1`，自动脱敏；设 `0` 关闭）。

### 诊断包

| 主题 | Windows | Mac |
| --- | --- | --- |
| `overview` | 系统版本、运行时长、CPU/内存、磁盘、待重启、占用最高的进程、24 小时内的错误事件 | 系统版本、内存压力、交换区、磁盘、占用最高的进程、近 3 天崩溃报告 |
| `network` | 网卡、IP/网关/DNS、代理、ping / DNS / HTTPS 连通性 | 同左 |
| `disk` | 卷和物理磁盘健康、临时文件和更新缓存、用户目录大文件夹 | 卷、本地快照、主目录和缓存大文件夹 |
| `printer` | 打印后台服务、打印机、队列、驱动、USB 设备、PrintService 日志 | CUPS 队列、设备地址、USB 打印机、CUPS 错误日志 |
| `slow` | CPU/内存/磁盘压力采样、CPU 占用最高的进程、启动项、Defender、电源计划 | 负载、内存压力、CPU/内存占用最高的进程、温控、Spotlight、启动项 |
| `update` | Windows Update 服务、最近安装的更新、失败记录 | — |

诊断包都在 `scripts/diag/{win,mac}/`，第一行注释就是主题说明，加一个文件就多一个主题。

## 安全设计

- **只认一把密钥**：开启期间 SSH 密码登录和键盘交互登录都关闭，只接受注释为 `remote-assist` 的那把公钥。
- **主机指纹必须核对**：`ra check` 用对方屏幕上显示的指纹校验主机密钥，通过后锁定在 `~/.cache/remote-assist/known_hosts`；之后密钥一旦变化就拒绝连接。不写入 `~/.ssh/known_hosts`，复用的局域网 IP 或隧道地址不会和旧记录冲突。
- **自动关闭**：按空闲计时。开启后 2 小时内没人用就关闭；`ra` 的每条命令（最多每 5 分钟一次）把关闭时间推到 2 小时之后，所以一直在用就不会中途断开。另有 12 小时的绝对上限，从开启时算，`ra` 推不过它，只有对方重新运行开启命令才会重新计算。Windows 用 SYSTEM 计划任务（用电池时也运行，错过时间会在醒来或开机后补跑）；Mac 用 launchd 每分钟和开机时检查。
- **Mac 上协助者推不过上限**：协助者没有 sudo，只能在自己家目录写「用到何时」（`~/.remote-assist-until`），由 root 的检查任务封顶到 12 小时上限；`ra off` 写 `~/.remote-assist-off` 提前关闭。
- **恢复原状**：关闭时删除公钥和配置；对方原本就在用 SSH / 远程登录的，服务保持开启；原本没在用的，停止服务并恢复原来的启动方式。
- **隧道有前提**：SSH 没开启、密码登录没关闭或没有自动关闭任务时，隧道脚本拒绝运行；关闭和自动关闭会一并结束隧道。隧道使用一次性密钥连接 Pinggy，不会用到对方自己的密钥。地址续期不放宽校验：新地址只有在出示同一把已固定的主机密钥时才会被采用。
- **协助端风险拦截与自动脱敏**：`ra run`/`ps`/`sh` 对递归删除、改服务/计划任务、改注册表/系统设置、关机重启、下载并执行、读凭据等高危模式做硬拦截（退出码 `5`，需人工确认后加 `--ack-risk`）；`ra pull` 默认拦截 `.ssh`、`.env`、私钥/证书、浏览器 Cookies/密码库等敏感文件（需 `--allow-sensitive`）；命令输出与本地会话日志默认自动脱敏常见 Token、JWT、密码键值和私钥块，并限制超时与输出体积，避免凭据泄露或刷爆 AI 上下文。

## 限制与注意

- Mac 的 SSH 会话默认没有「完全磁盘访问权限」，读 `~/Library/Mail` 等受保护目录会被拒绝；需要时请对方在「系统设置 → 通用 → 共享 → 远程登录」里临时打开「允许远程用户完全磁盘访问」。
- Mac 上需要 sudo 的操作无法远程完成（没有密码），要把命令交给对方在终端执行。
- Windows 以另一个管理员账号提权时（标准用户输入管理员密码），登录名是那个管理员账号，开启脚本会给出提示。
- Pinggy 免费隧道每条只能用 60 分钟，新隧道的地址不同。隧道脚本每 30 分钟提前打好下一条并把地址写到本机（Mac：`~/.remote-assist-tunnel`，Windows：`ProgramData\ssh\remote-assist-tunnel.txt`）；`ra` 每 5 分钟最多询问一次，发现新地址后先确认它出示的是已固定的主机密钥，再自动切换，最初的地址可以一直用。协助端连续 30 分钟以上没有执行命令、或对方网络中断过，旧隧道会先断掉，这时仍需要对方重新发送地址，再 `ra check` 一次。
- 协助者本机开着 Clash 等 TUN / Fake-IP 代理时，`ra` 默认通过 `scripts/ra-dial` 绑定物理默认网卡直连（并用物理网卡 DNS 解析真实 IP），**不影响本机正常代理、也不修改系统路由**；直连不通时自动回退到系统默认路由。同时默认启用 SSH `ControlMaster` 长连接复用，避免高频握手断连。

## 目录结构

```
docs/                 GitHub Pages 发布的内容
  index.html          引导页（自动识别 Windows / Mac）
  win/                enable.ps1  disable.ps1  tunnel.ps1
  mac/                enable.sh   disable.sh   tunnel.sh
scripts/
  ra                  协助者一侧的命令行工具
  ra-dial             绕过本机 TUN/Fake-IP 代理的直连拨号器（SSH ProxyCommand）
  ra-guard            风险拦截、敏感文件保护、输出脱敏与超时截断模块
  setup               Fork 后一键替换 GitHub 地址与个人公钥
  diag/               只读诊断包
  selftest            自测
  publish             推送并等待线上生效
SKILL.md              给 AI 助手（Claude Code / Codex / Cursor / Antigravity）的使用说明
```

## 自己部署一份（Fork 自建）

这是一个零服务器的通用工具，任何人都可以 Fork 后 1 分钟拥有自己的远程协助页，不依赖原作者：

1. 在 GitHub 上 Fork 本仓库并克隆到本地（如果给 AI 助手当 Skill 使用，建议直接克隆到 `~/.agents/skills/remote-assist`）。
2. 运行初始化脚本，替换成自己的 GitHub 用户名和 SSH 公钥（自动把公钥注释规范为 `remote-assist`，不会泄露个人邮箱）：

   ```bash
   scripts/setup <你的GitHub用户名> ~/.ssh/id_ed25519.pub
   ```

   如果使用的私钥不是默认的 `~/.ssh/id_rsa`，在 `~/.zshrc` 里设置 `export RA_KEY=~/.ssh/id_ed25519`。
3. 验证并发布：

   ```bash
   scripts/selftest
   git commit -am "Personalize remote-assist"
   scripts/publish   # 或直接 git push 后在仓库 Settings -> Pages 选择 main /docs
   ```

发布完成后，把 `https://<你的GitHub用户名>.github.io/remote-assist/` 发给被协助者即可使用。

## 开发

```bash
scripts/selftest    # 检查全部脚本，并在本机临时 sshd 上跑一遍 ra
scripts/publish     # 推送到 GitHub，等到线上脚本与本地一致
```

- `selftest` 需要 `shellcheck`；有 `pwsh`（或用 `PWSH=` 指定路径）时还会做 PowerShell 语法检查并测试 `ra ps`。临时 sshd 以当前用户运行、只监听 127.0.0.1，测完即删。
- 开启、关闭、隧道脚本会修改系统设置，只能在真机上验证。
- `docs/` 下的脚本输出保持纯 ASCII：Windows PowerShell 5.1 的 `irm` 遇到没有声明字符集的文本可能按错误编码解码。
- 换协助者密钥时，同时修改 `docs/win/enable.ps1` 和 `docs/mac/enable.sh` 里的公钥，注释保持 `remote-assist`。
