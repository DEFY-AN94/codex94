# Windows 原生额度读取验证

本目录是独立的 PowerShell 命令行实验。它只验证一次 Codex 共享额度读取，没有托盘、后台轮询、登录、Claude、统计或安装流程。它不链接 Mac App，也不进入 DMG。此前的离线托盘样例与此程序分开。

## 本机验证

选择 Windows 原生环境。在官方客户端中完成登录。请先确认你信任的本地 `codex.exe` 的实际位置和来源。仅安装桌面应用不保证 PowerShell 能找到独立 CLI。检查候选位置可用下列命令，此步骤不会运行 Codex。

```powershell
Get-Command codex.exe -CommandType Application -All | Select-Object -ExpandProperty Source
```

如果只有 `.cmd`、`.ps1` 包装脚本、应用执行别名、网络路径或 WSL 内的程序，请停止并检查官方客户端安装方式。不要把包装脚本改名。验证器只接受本地固定磁盘上、没有重解析点的绝对路径，文件名须为 `codex.exe`。路径和版本检查无法证明发行方身份。

试验程序未签名，下载后应先核对独立提供的 SHA-256。若系统阻止运行，请保留系统保护。下面的准备步骤不会查询额度。

```powershell
Get-FileHash -Algorithm SHA256 .\Codex94.QuotaProbe.exe
.\Codex94.QuotaProbe.exe --help
$codexExe = Read-Host 'Paste the verified absolute path to codex.exe, without quotes'
-not [string]::IsNullOrEmpty($env:CODEX_HOME)
```

### 选择一次读取方式

最后一行只显示变量是否非空。只有在信任两个可执行文件并愿意让已登录的官方 CLI 查询额度时，才选择下列命令之一。

**显示 False 时使用默认目录**。当前 PowerShell 未设置 `CODEX_HOME` 或其值为空。非空时探针会在启动 CLI 前停止，退出码为 2。

```powershell
.\Codex94.QuotaProbe.exe --read-once $codexExe
```

**显示 True 时核实当前自定义目录**。先在本机确认当前 PowerShell 的 `CODEX_HOME` 就是你日常使用且信任的 Codex 目录。确认后显式选择它，不要清除该变量再尝试默认命令，以免查询另一个登录环境。

```powershell
.\Codex94.QuotaProbe.exe --read-once $codexExe --use-current-codex-home
```

开关只接受当前进程已有的环境变量，不接收目录参数。该目录必须存在，使用盘符和反斜杠组成的本地固定磁盘绝对路径。盘符根目录、相对路径、网络或设备路径、额外数据流、含 `.` 或 `..` 路径段以及任一级重解析点（包括符号链接和目录联接）都会被拒绝。变量缺失、为空或校验失败时退出码为 2，不会退回默认目录。探针检查目录属性，不枚举或读取目录内的文件。校验无法证明目录内容可信。

无参数或 `--help` 只显示用法。实时命令会在当前终端显示默认额度桶的剩余比例及 UTC 重置时间。请将终端输出留在本机。程序不保存结果，终端历史或录屏工具可能保留命令和输出。反馈只需 Windows 版本、架构、CLI 版本、成功与否和脱敏错误类别。不要提交真实额度、终端原文、路径、账号或配置。

| 退出码 | 含义 |
| --- | --- |
| 0 | 帮助或读取完成，过期时间和服务限制仍须单独判断 |
| 2 | 平台、参数、可执行文件或配置目录不适用 |
| 3 | 子进程超时 |
| 4 | 版本、响应、协议或可展示额度检查未通过 |
| 5 | 其他本地执行错误 |
| 130 | 已取消 |

## 技术边界

- 使用 [Windows 原生 Codex](https://learn.chatgpt.com/docs/windows/windows-sandbox) 和 [App Server 标准输入输出](https://learn.chatgpt.com/docs/app-server)。固定的版本检查通过后只启动一次 `-s read-only -a never app-server`，使用默认本地管道。依次发送 `initialize`、`initialized` 和 `account/rateLimits/read`。不启动对话，不执行模型任务，不申请工具批准。
- 直接启动指定程序，不经过 shell。在独立空目录运行，子进程环境默认只保留 Windows 基本系统、用户目录与临时目录信息，搜索路径限于系统目录。显式选择当前自定义目录后，探针仅向版本检查和 app-server 两个子进程额外传入同一个已校验的 `CODEX_HOME`。不更改终端、用户或系统设置。官方 CLI 自己处理认证，可能联网。探针不直接打开登录文件、浏览器、凭据库、会话记录或 HTTP 接口。
- 版本阶段限 5 秒，额度阶段限 22 秒。版本响应最多 256 字节，额度阶段标准输出累计上限 1 MiB，单次等待最多 64 帧。只接受匹配的整数响应 ID。错误使用固定文案，不输出原始响应、路径或子进程标准错误。关闭输入后仍未退出的客户端会被要求终止进程树。真实客户端的退出与后代清理仍需实机检查。
- 优先使用与默认标识匹配的 `rateLimitsByLimitId` 条目，否则回退到单桶 `rateLimits`。不跨来源补齐字段。仅显示有效整数百分比和约五小时或每周的窗口。只有周额度也有效，未返回的窗口保持缺失。其他时长有单独提示。重置时间已到则不把之前的读数作为当前值。若返回 `ordinaryUsageAllowed=false`，显示套餐内用量受限的提示。百分比不保证某个具体请求一定可用。

## 可复现检查

使用 [.NET 10 SDK](https://dotnet.microsoft.com/en-us/download/dotnet/10.0)，在本目录执行。Windows CI 将测试程序和探针发布到临时目录，使用测试宿主模拟两次启动。不会搜索或调用机器上真正的 Codex，也不需要账号。测试项目使用临时目录，不能在已有同名程序的目录内运行。

```powershell
$testDir = Join-Path $env:TEMP ("Codex94-Probe-" + [guid]::NewGuid())
dotnet publish QuotaProbe.Tests -c Release -r win-x64 --self-contained true -o $testDir
if ($LASTEXITCODE -eq 0) { & (Join-Path $testDir 'QuotaProbe.Tests.exe') }
```

在 macOS 或 Linux 上可将目标改为对应的 .NET 运行时标识并运行生成的 `QuotaProbe.Tests`。该部分验证合成协议、解析、子进程超时及取消。Windows 原生测试还使用含空格和中文的合成目录，检查默认拦截、显式传参、两次子进程启动、错误路径拒绝和输出脱敏，无需设置真实 `CODEX_HOME`。

构建独立探针时，在 `windows` 下执行下面的命令。ARM64 设备可将目标改为 `win-arm64`。只有 x64 原生执行进入 Windows CI，ARM64 为交叉编译。

```powershell
dotnet publish QuotaProbe -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true
```

合成验证不等于真实账号验收。Windows 桌面捆绑路径、真实登录、网络状态、代理、自定义 CLI 版本和 ARM64 实机行为均需另行核对。
