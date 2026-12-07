# CS2 GameMode

Windows 一键进入 CS 游戏状态：清理着色器缓存 → 切换 FxSound 输出与音效 → 设定音量 → 启动 UU 加速并等待生效 → 自动登录 Steam → 选择对战平台启动。

> **本项目是一个 AI 实验产物。**
> 全部代码由 AI 助手在真实使用场景中迭代完成，开发者只负责提需求和验收。
> 下面"踩过的坑"章节记录了 AI 反复犯的错误和最终解法 —— 这部分比功能本身更有参考价值。

---

## 功能

| 步骤 | 内容 |
|---|---|
| 1 | 清理着色器缓存（AMD DxCache / D3DSCache / CS2 appid 730） |
| 2 | FxSound 切换到指定输出设备，并应用指定音效预设 |
| 3 | 系统音量调整到目标值 |
| 4 | 启动 UU 加速器（依赖 UU 自带的"启动后自动加速"） |
| 5 | 等待加速生效；**若 Steam 已登录则自动跳过读秒** |
| 6 | 用 `steam.exe -login <账号>` 自动登录指定账号 |
| 7 | 弹出选择窗口：5E 平台 / 完美平台 / Steam 官方 / 取消并还原 |
| 8 | 最小化相关窗口并关闭 CMD |

按 `0`（或 `Esc`、或点"取消并还原"）会把音量和输出设备恢复成进入游戏模式之前的快照，然后关闭窗口。

## 界面

菜单是壁纸背景 + 毛玻璃卡片，2×2 布局，右侧大号数字标识选项：

```
┌───────────────────────────┐  ┌───────────────────────────┐
│  5E 平台  ›            1  │  │  完美平台  ›           2  │
│  5EPlay 对战平台          │  │  完美世界竞技平台         │
└───────────────────────────┘  └───────────────────────────┘
┌───────────────────────────┐  ┌───────────────────────────┐
│  Steam 官方  ›         3  │  │  取消并还原  ›         0  │
│  通过 Steam 直接启动      │  │  恢复音量与设备后关闭     │
└───────────────────────────┘  └───────────────────────────┘
```

- 背景图放在 `background.png`，可自由替换
- 卡片为 `RGBA(255,255,255,22)` 极淡玻璃 + 细边框
- 选项 1/2/3 为白色数字，选项 0 为红色数字 + 红色边框
- 支持鼠标点击、键盘 `1/2/3/0`、`Esc`

---

## 环境要求

- Windows 10 / 11
- PowerShell 5.1+（系统自带）
- 已安装并配置好的 [FxSound](https://www.fxsound.com/)
- 可选：[UU 加速器](https://uu.163.com/)、[Steam](https://store.steampowered.com/)、5E 对战平台、完美世界竞技平台

## 快速开始

1. 把本目录放到任意本地路径，例如 `D:\TOOL\CS2GameMode`
2. 编辑 `config.ps1`，填写标了 ★ 的三项（见下方"配置"）
3. 双击 `run.bat`，或给它建一个桌面快捷方式

> ⚠️ 不要放在某些受管工具创建的目录里（例如带特殊 ACL 的沙箱目录），
> 否则 Windows 会对 `.bat` 弹"无法验证发布者"的安全警告。

## 配置

打开 `config.ps1`，通常只需要改三项：

### 1. Steam 账号名（必填）

```powershell
$SteamAccount = 'YOUR_STEAM_ACCOUNT'
```

填写你的 Steam 登录名（不是昵称）。

### 2. 输出设备名称（必填）

```powershell
$TargetDevName = '扬声器 (Realtek(R) Audio)'
```

必须和 FxSound 下拉框里显示的**完全一致**，包括括号和空格。

### 3. 输出设备 ID（必填）

```powershell
$TargetDevId = '{0.0.0.00000000}.{xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx}'
```

获取方式：

```powershell
pnputil /enum-devices /class AudioEndpoint
```

在输出里找到你的播放设备，记下 `Instance ID` 中 `SWD\MMDEVAPI\` **之后**的部分。

### 其他可选项

```powershell
$TargetPreset = 'CS2竞技脚步'   # 音效预设名
$TargetVolume = 35              # 系统音量 0-100
$UUWaitSec    = 7               # 等 UU 加速的秒数
```

Steam、UU、5E、完美平台的路径都会**自动探测**（注册表 + 常见安装位置），
探测不到时可以在 `config.ps1` 里手动指定。

## 文件说明

| 文件 | 作用 |
|---|---|
| `run.bat` | 入口，记录自身 PID 并在结束时关闭窗口 |
| `main.ps1` | 主逻辑 |
| `config.ps1` | 本机配置 |
| `writepid.ps1` | 记录宿主 CMD 的 PID |
| `killwin.ps1` | 通过 `taskkill /F /T` 关闭窗口 |
| `background.png` | 菜单背景图 |
| `icon.ico` | 桌面快捷方式图标（6 种尺寸） |
| `CS2Competitive.fac` | CS2 竞技向音效预设 |
| `self_pid.txt` | 运行时生成的 PID 文件（已被 .gitignore 忽略） |

## 音效说明

`CS2Competitive.fac` 是竞技向 EQ，目标是突出脚步与定位：

| 频段 | 频率 | 增益 | 用途 |
|---|---|---|---|
| 1 | 31 Hz | -6 dB | 压掉爆炸轰鸣 |
| 2 | 62.5 Hz | -5 dB | 减少低频糊音 |
| 3 | 125 Hz | -2 dB | 略降 |
| 4 | 250 Hz | 0 dB | 中性 |
| 5 | 500 Hz | +3 dB | 脚步主体 |
| 6 | 1000 Hz | +6 dB | 脚步与布料声核心 |
| 7 | 2000 Hz | +7 dB | 枪声定位、脚步层次 |
| 8 | 4000 Hz | +5 dB | 换弹、开门细节 |
| 9 | 8 kHz | +2 dB | 高频空气感 |
| 10 | 16 kHz | -2 dB | 抑制刺耳 |

安装：复制 `CS2Competitive.fac` 到 `%APPDATA%\FxSound\Presets\`，重启 FxSound 即可在预设列表看到。

---

# 踩过的坑

这部分是本项目最有价值的内容。下面每个问题都让 AI 反复试错多轮，最终才找到正确解法。

## 坑 1：关闭 CMD 窗口（试了 6 种方案才成功）

**需求**：用户按 `0` 还原设置后，CMD 窗口要真正关闭。

### 失败过的方案

| 方案 | 结果 | 失败原因 |
|---|---|---|
| `exit 0` | ✗ | 只结束 PowerShell，CMD 停在自己的提示符上 |
| `WM_CLOSE` 发给控制台窗口 | ✗ | 控制台窗口不响应该消息，进程继续存活 |
| `Get-Process -Id $PID).MainWindowHandle` | ✗ | 控制台窗口**不属于** PowerShell 进程，句柄恒为 0 |
| 查找父 cmd 并 `Stop-Process` | ✗ | 快捷方式启动时可能没有父 cmd |
| 直接杀 `WindowsTerminal.exe` | ✗ | 会连带杀掉用户所有终端标签页 |
| 模拟按键 `keybd_event(ALT)` 抢焦点 | ✗ | 见坑 2，反而引入新 bug |

### 最终方案：PID 文件 + `taskkill /F /T`

思路参考了 [screen_on_flag](https://github.com/) 这类开关脚本的做法：

**步骤 1** — `writepid.ps1` 沿父进程链向上找到 `cmd.exe`，把 PID 写进文件：

```powershell
$me = Get-CimInstance Win32_Process -Filter "ProcessId=$PID"
while ($me -and $me.ParentProcessId -gt 0) {
    $parent = Get-CimInstance Win32_Process -Filter "ProcessId=$($me.ParentProcessId)"
    if (-not $parent) { break }
    if ($parent.Name -eq 'cmd.exe') {
        $parent.ProcessId | Out-File -FilePath $Out -Encoding ascii -Force
        break
    }
    $me = $parent
}
```

**步骤 2** — `killwin.ps1` 用 **WMI 创建独立进程**来执行 `taskkill`：

```powershell
# 关键：目标进程由 WmiPrvSE.exe 创建，父进程是系统服务，
# 完全脱离当前窗口的进程树，所以杀掉宿主不会连累它
$cmd = "cmd.exe /c ping -n 2 127.0.0.1 >nul & taskkill /F /T /PID $target"
Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmd }
```

**为什么这个能成**：
- `/T` 参数会**连同子进程一起**结束整棵进程树
- killer 本身由 WMI 拉起，前面那 2 秒 `ping` 是让它等 PowerShell 先输出完
- 不会误伤其他窗口

**实测**：`taskkill /F /T /PID` 杀死进程树后目标立即消失，
且心跳检查（目标每 500ms 写一次文件）在 3 秒内停止更新。

### 附带发现：批处理的引号陷阱

```bat
rem ✗ 错误写法
powershell -File "%~dp0main.ps1" -Root "%~dp0"

rem %~dp0 展开后是 D:\Path\（末尾带反斜杠）
rem 于是变成 -Root "D:\Path\"，PowerShell 把 \" 当成转义引号
rem 实际收到 D:\Path"  → 路径里多一个引号 → Test-Path 报 Illegal characters

rem ✓ 正确写法
set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
powershell -File "%ROOT%\main.ps1" -Root "%ROOT%"
```

---

## 坑 2：窗口焦点抢不过来（还被别的软件截胡）

**需求**：菜单弹出时要自动出现在最前面，用户不用手动切换窗口。

### 失败过的方案

| 方案 | 结果 | 失败原因 |
|---|---|---|
| `SetForegroundWindow` | ✗ | 返回 `True` 但实际无效 |
| `SetWindowPos` TOPMOST→NOTOPMOST | 部分 | 能让窗口浮到最上，但拿不到键盘焦点 |
| **模拟 ALT 键** `keybd_event(0x12)` | ✗✗ | **触发其他软件全局快捷键**（如 uTools 的 `Alt+Space`），而且键会被 `ReadKey` 读走 |
| `MainWindowHandle` | ✗ | 对控制台进程恒为 0 |

### 关键认知：CMD 是伪控制台

```
窗口类名 = PseudoConsoleWindow
```

`[实测]` 现代 Windows 上的 CMD 运行在 **ConPTY（伪控制台）** 里，
`GetConsoleWindow()` 拿到的是伪窗口，`SetForegroundWindow` 对它无效。

### 最终方案：放弃 CMD，改用 WinForms 弹原生窗口

既然 CMD 抢不到焦点，就**不要在 CMD 里做交互**。
改成弹一个真正的 Windows 窗口：

```powershell
Add-Type -AssemblyName System.Windows.Forms
$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.TopMost = $true
$form.Add_Shown({ $form.Activate(); $form.BringToFront(); $form.Focus() })
```

原生窗口有真实句柄，`TopMost` 一定生效，用户直接就能看到并点击。

### 顺带修好的刷屏 bug

之前用 `ReadKey` 在 CMD 里读键，一旦焦点不在窗口上，
`ReadKey` 会**立刻返回空字符**而不阻塞，于是 `do...while` 疯狂空转刷屏：

```
请选择 [1/2/3]: 请选择 [1/2/3]: 请选择 [1/2/3]: 请选择 [1/2/3]: ...
```

**修复要点**：
- 抢焦点只做**一次**，不要每次循环都抢（会反复发 ALT 键）
- 空字符时 `Start-Sleep -Milliseconds 200`，避免忙等
- 改成 WinForms 后这个问题自然消失

---

## 坑 3：PowerShell 事件脚本块的变量作用域

这个坑让菜单**两次变成空白卡片**，非常隐蔽。

### 现象

卡片画出来了，但**文字和数字全都没有**。
后来又变成**鼠标悬停就报错**：

```
The property 'Fill' cannot be found on this object.
You cannot call a method on a null-valued expression.
```

### 原因

WinForms 的事件脚本块（`Add_Paint` / `Add_Click` / `Add_MouseEnter` 等）
是**延迟执行**的 —— 触发时外层函数早已返回，局部变量全部失效：

```powershell
function New-Card($num, $titleText) {
    $holder.Add_Paint({
        # ← 这里执行时 New-Card 已经返回了
        $g.DrawString($titleText, ...)   # $titleText 是 null
        $holder.Tag.Fill = $hoverColor   # $holder 是 null
    })
}
```

### 解法一：数据放进 `Tag`

```powershell
$holder.Tag = @{
    Value = $value
    Num   = $num
    Title = $titleText    # 所有绘制需要的数据都存这里
    Fill  = $glassFill
    # ...
}

$holder.Add_Paint({
    param($s, $e)
    $info = $s.Tag          # 从 Tag 取，作用域上永远有效
    $g.DrawString($info.Title, ...)
})
```

### 解法二：事件里用 `$this` 而不是外部变量

```powershell
# ✗ 错误：$holder 在事件触发时是 null
$enter = { param($s, $e) $holder.Tag.Fill = $hover; $holder.Invalidate() }

# ✓ 正确：$this 指向触发事件的对象本身
$enter = {
    param($s, $e)
    $this.Tag.Fill = $hover
    $this.Invalidate()
}
```

---

## 坑 4：FxSound 必须通过快捷方式启动

### 现象

用 `Start-Process "FxSound.exe"` 启动，FxSound 的**预设下拉框渲染成黑块**，
只显示一个孤零零的数字 `2`。但用户手动双击图标启动就完全正常。

### 原因

FxSound 的界面资源（字体、`Factsoft\` 目录）依赖 **Shell 启动上下文**。
`Start-Process` 创建的进程缺少这部分环境，导致 Direct2D 渲染初始化异常。

### 解法

**通过 `.lnk` 快捷方式启动**：

```powershell
Start-Process -FilePath "$env:PUBLIC\Desktop\FxSound.lnk"
```

`[实测]` 对比了快捷方式和直接调 exe 的启动参数 —— **完全一样**
（目标、参数、工作目录都相同），唯一差别是**由谁创建进程**：

| 启动方式 | 结果 |
|---|---|
| 直接调 `FxSound.exe` | ✗ 预设下拉框黑块 |
| 通过 `FxSound.lnk` | ✓ 完全正常 |

### 附带：界面渲染异常的另一个诱因

如果工作目录不对（比如从 `D:\AI` 启动而不是安装目录），
FxSound 找不到 `NotoSansSC` 字体，中文也会显示成方块或缺字。

---

## 坑 5：改 FxSound 配置文件的编码格式

### 现象

为了切换输出设备，直接改写 `%APPDATA%\FxSound\FxSound.settings`
（一个 XML 文件），结果界面出现**中文缺字、下拉框黑块**。

### 试错过程

| 尝试 | 结果 |
|---|---|
| 用 XML 数字实体 `&#25196;&#22768;&#22120;` | ✗ |
| 用原始 UTF-8 中文 | ✗ |
| 混用两种格式 | ✗ |
| 文件带 BOM | ✗ |

### 最终结论

`[实测]` **问题出在启动方式，不在配置内容**。
配置文件的编码怎么改都没用，换回快捷方式启动就正常了。

### 教训

`[实测]` 判断依据必须是：

1. 修改前先**备份**原文件
2. 修改后**逐字段对比**字节级差异
3. 界面异常时，**先怀疑启动方式**，别急着反复改内容

---

## 坑 6：子进程挂在父进程上，关窗口全死

### 现象

启动 FxSound / UU / Steam 后，关掉 CMD 窗口，
这些程序**跟着一起被关**。

### 原因

`Start-Process` 创建的子进程挂在当前 PowerShell 的**进程树**下，
父进程退出时子进程被连带结束。

### 解法

用 **WMI 创建进程**，父进程变成 `WmiPrvSE.exe`（系统服务），完全脱离：

```powershell
function Start-Detached([string]$file, [string]$workDir, [string]$arguments) {
    $cmdLine = "`"$file`""
    if ($arguments) { $cmdLine = "$cmdLine $arguments" }

    if ($workDir) {
        # WMI 没有工作目录参数，用 cmd 的 start /d 包装
        $inner = "start `"`" /d `"$workDir`" $cmdLine"
        $null = Invoke-CimMethod -ClassName Win32_Process -MethodName Create `
                  -Arguments @{ CommandLine = "cmd.exe /c $inner" }
    } else {
        $null = Invoke-CimMethod -ClassName Win32_Process -MethodName Create `
                  -Arguments @{ CommandLine = $cmdLine }
    }
}
```

**验证方法**：启动后查父进程
```powershell
Get-CimInstance Win32_Process -Filter "Name='FxSound.exe'" |
    Select-Object ProcessId, ParentProcessId
# ParentProcessId 应该是 WmiPrvSE.exe 的 PID，而不是 powershell.exe
```

---

## 坑 7：Steam 是否已登录的正确判断方式

### 需求

启动 UU 后要等 7 秒让加速生效（期间 IP 会变，此时启动 Steam 会导致登录慢）。
但**如果 Steam 本来就登录着，就不该等**。

### 失败过的方案

**方案 A：用历史登录时间戳**

```powershell
$age = 现在 - loginusers.vdf 里的 timestamp
if ($age -le 300) { return $true }    # 5 分钟内算已登录
```

✗ 失败原因：登录一次不可能 5 分钟就打完游戏。
实测用户登录 37 分钟后，`$age = 2260 秒`，判定为"未登录"，又傻等 7 秒。

**核心认知错误**：需求判断的是「**Steam 现在是否已启动**」，
而不是「**上次登录是不是刚发生的**」。

**方案 B：查主窗口是否可见**

```powershell
[WinProbe]::CountClass('SDL_app') -gt 0    # SDL_app 是 Steam 主窗口类名
```

✗ 失败原因：Steam 窗口最小化时，14 个 `SDL_app` 窗口全部 `visible=False`，
判定不出是否登录。

### 最终方案：托盘窗口 + 进程

```powershell
function Test-SteamLoggedIn {
    # 1) steam.exe 进程必须存在
    $steam = Get-Process steam -ErrorAction SilentlyContinue
    if (-not $steam) { return $false }

    # 2) 存在 Chrome_StatusTrayWindow —— Steam 的托盘图标窗口
    #    登录后必然创建，主界面最小化/隐藏都不影响
    return ([SteamTrayProbe]::CountClass('Chrome_StatusTrayWindow') -gt 0)
}
```

**为什么可靠**：

| 场景 | 结果 |
|---|---|
| 已登录，窗口最小化 | ✓ 托盘窗口在 → 已登录 |
| 已登录，窗口正常显示 | ✓ 托盘窗口在 → 已登录 |
| 启动但停在登录界面 | ✗ 无托盘窗口 → 未登录 |
| Steam 没运行 | ✗ 无进程 → 未登录 |

跟登录了多久完全无关 —— 哪怕早上登录、晚上还在线，也能正确识别。

### 附带：Steam 自动化登录

```powershell
steam.exe -login <账号名>
```

`-login` 是 Steam 官方命令行参数（从 `steam.exe` 里扫描字符串确认存在），
效果等价于指定账号登录，**不影响用户手动双击启动时的账号选择界面**。

---

## 坑 8：批处理文件编码

`.bat` 文件被改坏过两次，导致 CMD 报一堆"不是内部或外部命令"：

| 要求 | 说明 |
|---|---|
| **换行符** | 必须是 **CRLF**，LF 会让 CMD 解析错乱 |
| **编码** | 纯 ASCII 最稳，中文注释容易因代码页问题变乱码 |
| **BOM** | **不要加**，否则第一行 `@echo off` 会失效，命令全部回显 |

验证方法：

```powershell
$b = [System.IO.File]::ReadAllBytes('run.bat')
$crlf = 0
for ($i = 0; $i -lt $b.Length; $i++) {
    if ($b[$i] -eq 0x0A -and $b[$i-1] -eq 0x0D) { $crlf++ }
}
Write-Host "CRLF=$crlf  非ASCII=$(($b | Where-Object { $_ -gt 127 }).Count)  BOM=$($b[0] -eq 0xEF)"
```

`.ps1` 文件则相反：**需要 UTF-8 BOM**，否则 PowerShell 5.1 会按 GBK 读中文导致语法错误。

---

## 坑 9：安全警告弹窗

双击 `.bat` 弹出"**无法验证发布者。你确定要运行此软件吗？**"

### 排查过的方向

| 检查项 | 结果 |
|---|---|
| `EnableInstallerDetection` | 已关 |
| `Zones\0\1806`（启动应用程序） | 已关 |
| `SmartScreenEnabled` | Off |
| 文件 `Zone.Identifier`（MOTW） | 无 |

全都排除了，弹窗还在。

### 真正原因：目录 ACL

`[实测]` 对比两个目录的权限：

```
D:\AI（沙箱工具的工作目录）：
  Everyone                | DeleteSubdirectoriesAndFiles | Deny      ← 拒绝条目
  S-1-4-65155407-...      | Write, Delete | Allow                    ← 特殊 SID

D:\TOOL\some-app（ACL 正常的普通目录）：
  BUILTIN\Administrators  | FullControl | Allow
  NT AUTHORITY\SYSTEM     | FullControl | Allow
```

Windows 把**带受限 ACL 目录下的可执行文件**视为不可信来源，于是弹安全警告。

### 解法

**把文件移到 ACL 正常的普通目录**（如 `D:\TOOL\`），不要放在
被其他工具加了限制性 ACL 的目录里。

### 为什么不建议给 bat 签名

`.bat` 是文本脚本，**不是 PE 格式，无法进行 Authenticode 签名**：

```powershell
Get-AuthenticodeSignature 'test.bat'
# Status: UnknownError    ← bat 根本不能签名
```

---

## 坑 10：窗口"透明"其实是假的

### 现象

菜单做成了毛玻璃卡片，预览图看着正常，
但实际运行时**卡片变成纯黑，完全看不到背景壁纸**。

### 原因

```powershell
$holder.BackColor = [System.Drawing.Color]::Black   # ← 元凶
```

WinForms 的 `Panel` **不是真正的透明控件**。
设成 `Transparent` 也只是继承父控件背景色 —— 父控件是黑的就是黑的。

### 解法：让每个卡片自己重画背景

```powershell
$holder.Add_Paint({
    param($s, $e)
    # 1. 算出卡片在窗口中的位置，从壁纸裁出对应区域画上去
    $sc  = [Math]::Max($parentW / $bg.Width, $parentH / $bg.Height)
    $dx  = [int](($parentW - $bg.Width * $sc) / 2) - $offsetX
    $dy  = [int](($parentH - $bg.Height * $sc) / 2) - $offsetY
    $g.DrawImage($bg, $dx, $dy, $bg.Width * $sc, $bg.Height * $sc)

    # 2. 同样的压暗遮罩
    $g.FillRectangle($mask, 0, 0, $w, $h)

    # 3. 再叠上半透明玻璃
    $g.FillPath($glassBrush, $roundPath)
})
```

这样每个卡片看到的都是"壁纸 + 压暗 + 玻璃"，
视觉上与真透明一致，**不依赖 WinForms 的透明支持**。

---

## 总结：AI 做这类任务的典型失误

1. **不做对照实验就下结论** —— 改配置文件编码改了 4 轮，
   其实是启动方式的问题。应该先做 A/B 对比。

2. **把"函数返回 True"当成"功能生效"** ——
   `SetForegroundWindow` 返回 `True` 但实际无效，
   判断依据必须换成**可观测的实际效果**。

3. **忽略 PowerShell 的作用域规则** ——
   事件脚本块的变量失效问题让菜单空白了两次，
   同类错误犯了两次才记住要用 `Tag` / `$this`。

4. **在错误的层面反复试错** ——
   关窗口试了 6 种方案，最后发现关键是"由谁创建进程"。

5. **改用户的生产文件不备份** ——
   做脱敏时直接改了用户正在用的配置文件，白让用户忙活。

6. **忽略环境差异** ——
   预览图用 GDI+ 直接绘制正常，实际 WinForms 运行时
   因为 Panel 遮挡而变黑。

**通用经验**：遇到"改了没效果"时，
先问"**我的判断依据可靠吗**"，而不是继续换方案。

---

## 许可

MIT
