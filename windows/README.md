# Codex94 Windows 版

**0.2.0-preview.2 · 本地开发版**。Windows 托盘程序显示 Codex 共享额度，支持自动刷新、悬浮窗和本地设置。与 Mac 的 DMG 分开构建。当前不包含 Claude、Token 统计、开机启动或安装流程。

[版本记录](CHANGELOG.md) · [构建与测试](#构建托盘与离线测试) · [命令行探针](#命令行探针)

## 界面预览

<p>
  <img src="../docs/images/windows-tray/summary-zh.png" width="46%" alt="双环面板显示 5 小时和每周剩余额度、重置时间与下次刷新时间">
  <img src="../docs/images/windows-tray/preferences-zh.png" width="46%" alt="显示与刷新设置可调整间隔、托盘图标和悬浮窗">
</p>

<img src="../docs/images/windows-tray/strip-both-expanded-zh.png" width="680" alt="展开的悬浮条同时显示两个额度窗口和可用重置次数">

以上界面及[图标尺寸对照](../docs/images/windows-tray/tray-icons.png)均由本版 `Tray.Tests --render` 在 Windows x64 上用合成数据生成。图中没有真实账号、额度或系统桌面。重置日期和时间按渲染机器的时区显示。

## 从托盘开始

1. 打开 **Codex94.exe**。首次可点**查看演示**预览双环或每周单环。右上角可切换中英文、显示悬浮窗或打开**显示与刷新**。
2. 在官方客户端登录。点**查找桌面版 CLI** 核对路径。未找到时，可点**浏览…**选择可信的本地命令行程序。选择程序不会启动 CLI。
3. 如果显示自定义登录目录，请先核对，再勾选**使用当前 CODEX_HOME**。如需下次启动自动恢复，可单独勾选**记住桌面版连接**。手选的程序只在本次运行内有效。
4. 默认每 5 分钟自动刷新。点绿色频率文字或右上角的滑杆图标，可以改为 1、5、15、30 分钟或**手动**。点**连接并刷新**开始，手动模式下点**读取一次**。查询由官方 CLI 处理，可能联网，读取中可取消。
5. 点关闭按钮收回托盘。**Esc** 先退出设置页，再隐藏面板。左键单击通知区域图标可打开或收回面板，右键可刷新、开关悬浮窗、调整设置、清除连接或退出。面板获得焦点时 **Ctrl+Q** 也可退出。再次打开程序会唤回已有窗口。

只启动到托盘可运行 `.\Codex94.exe --tray`。这只改变初始面板是否显示，已保存的连接和刷新设置仍会生效。未连接时不会自动读取。

### 选对程序

Windows 不区分文件名大小写。Codex 桌面版包含两个同名程序，**请优先使用“查找桌面版 CLI”**。

| 安装目录内的相对路径 | 作用 |
| --- | --- |
| `app\resources\codex.exe` | 命令行程序，可用于查询额度 |
| `app\Codex.exe` | 图形程序，不能处理探针请求。旧版可能提示“无法识别 CLI 响应” |

预览版在选择时和读取前检查本机路径和程序头，拒绝图形程序。文件名、类型和版本校验不能证明发行方身份。请勿重命名脚本或绕过系统保护。

### 如何读数

| 位置 | 行为 |
| --- | --- |
| 托盘图标 | 未连接时显示应用图标。默认显示实际剩余的百分数，省略百分号。自动选择当前有效窗口中剩余最少的一个，也可固定 5 小时或每周。一次成功读取确认所选窗口缺失时恢复自动。 |
| 数字和圆环 | 数字、单环、双环三种样式。绿色为 50% 及以上，黄色为 20–49%，红色为 0–19%。蓝色底线表示刷新中，琥珀色底线表示旧读数。悬停可查看窗口和时间。 |
| 面板 | 双环外侧为 5 小时，内侧为每周。只返回一个窗口时只画一个环。**0% 是有效读数**。过了重置时间就隐藏旧百分比，未知值不会变成 100%。悬停在重置时间上可查看完整日期和 UTC 偏移。 |
| 悬浮窗 | 拖动空白处或标题移动。图钉控制置顶，箭头展开详情，划线眼睛隐藏。点击左侧刷新按钮手动更新，双击空白处返回面板。单窗目标尺寸 480 × 90，双窗 680 × 90，展开后高度 132，按工作区适配。 |

悬浮窗复用同一份读数。显示、移动、置顶和展开都不会独立查询。展开后的可用重置次数只读，缺失时显示横线。可在**显示与刷新**里重置位置，或单独选择下次启动时显示悬浮窗。展开状态不会保存。

### 自动刷新与异常恢复

- 自动模式下，恢复已记住的连接时读取一次。按所选间隔、系统唤醒、左键打开托盘面板和已知重置时间后 5 秒检查。打开和唤醒时复用不足 60 秒的成功读数。相邻触发不排队，同一重置目标最多处理一次。
- **出现“自动重试”时可直接等待**。本地超时、CLI 通信中断、网络错误及暂时的服务错误会在上一次尝试结束后等待 5、20、60 秒再试。若故障持续，1 分钟模式每分钟检查一次，其他自动模式每 2 分钟检查一次。成功后自动恢复原来的间隔，启动时离线也无需重选程序或登录目录。
- 服务要求限速时，至少等待当前刷新间隔。收到有效的更长等待提示时按提示延后。打开面板、系统唤醒或额度重置不会绕过重试等待。切到**手动**会取消正在进行的自动读取，停止后续自动请求。
- **出现“自动刷新已暂停”时需要处理**。若明确提示登录或权限问题，请先在官方客户端核实，再手动刷新。程序路径、版本和协议格式等问题请按面板提示处理。临时网络故障不会清除保存的连接。
- 刷新失败保留上次成功结果和原时间，标为缓存。读数满 10 分钟后也会标为旧值。15 或 30 分钟的间隔可能出现此提示。

### 保存与清除

语言、刷新间隔、托盘样式与窗口、悬浮窗置顶、位置及启动显示选项自动保存到 `%LOCALAPPDATA%\Codex94\windows.v1.json`。勾选**记住桌面版连接**后，在首次成功读取时保存带随机盐的目录比对值。下次启动会重新定位已安装的 Codex 软件包，并核对登录目录。目录改变时要求重新连接，不会退回其他登录环境。该比对值不验证账号身份。

不保存原始路径、额度、账号或登录凭据。连接页显示选定路径，托盘、面板和悬浮窗可能显示读数，分享屏幕时请留意。切换官方账号后请右键**清除连接和读数**，再重新连接。此操作也取消记住连接，保留显示设置。要恢复所有默认值，可退出程序后移走上面的设置文件。

## 构建托盘与离线测试

在 Windows 上安装 .NET 10 SDK，进入 `windows` 目录。轻量版使用本机的 .NET 10 Desktop Runtime，便携版自带运行时。两者均为 x64 单文件，不压缩运行时。更新前先退出旧版。构建产物未签名。

```powershell
dotnet publish Tray -c Release -r win-x64 --self-contained false -p:PublishSingleFile=true -o ../.build/WindowsDaily/win-x64
dotnet publish Tray -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o ../.build/WindowsDaily/portable-win-x64

$testDir = Join-Path $env:TEMP ("Codex94-Tray-" + [guid]::NewGuid())
dotnet publish Tray.Tests -c Release -r win-x64 --self-contained true -o $testDir
if ($LASTEXITCODE -eq 0) { & (Join-Path $testDir 'Tray.Tests.exe') }
```

测试只用合成宿主和数据。窗口测试在进程内调用托盘回调，不点击系统通知区域、不注册系统托盘图标。测试程序可加 `--render <新的输出目录>` 生成合成示例图。实际登录查询与物理鼠标点击需要单独验收。

## 命令行探针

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
- 版本检查限 5 秒，app-server 初始化与额度查询共用 30 秒。超时提示会区分这三个阶段。版本响应最多 256 字节，额度阶段标准输出累计上限 1 MiB，单次等待最多 64 帧。只接受匹配的整数响应 ID。错误使用固定文案，不输出原始响应、路径或子进程标准错误。关闭输入后仍未退出的客户端会被要求终止进程树。
- 对版本号主干为 0.180.0 或更新的 CLI，额度请求使用 `excludeResetCreditDetails: true`，保留可用次数，跳过额外的重置明细查询。更早版本仍用原来的无参数请求。命令行探针只读一次，持续恢复由托盘程序管理。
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
