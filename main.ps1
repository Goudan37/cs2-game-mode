# ============================================================
#  CS2 游戏模式一键启动
# ============================================================

param(
    [string]$Root = $PSScriptRoot   # 本工具所在目录（存放 pid / 日志等）
)

$ErrorActionPreference = 'Continue'

if (-not $Root) { $Root = $PSScriptRoot }
$Root = $Root.TrimEnd('\')

# 本工具自己的文件
$SelfPidFile = Join-Path $Root 'self_pid.txt'
$DoneFlag    = Join-Path $Root 'done.flag'
$LogFile     = Join-Path $Root 'run.log'

# ============ 取宿主 CMD 的 PID ============
# 优先从 bat 写好的 self_pid.txt 读；读不到就沿父进程链向上找 cmd.exe
$HostCmdPid = 0
try {
    if (Test-Path $SelfPidFile) {
        $txt = (Get-Content $SelfPidFile -Raw -ErrorAction SilentlyContinue)
        if ($txt) {
            $n = 0
            if ([int]::TryParse($txt.Trim(), [ref]$n)) { $HostCmdPid = $n }
        }
    }
} catch { }

if ($HostCmdPid -le 0) {
    try {
        $me = Get-CimInstance Win32_Process -Filter "ProcessId=$PID" -ErrorAction SilentlyContinue
        while ($me -and $me.ParentProcessId -gt 0) {
            $parent = Get-CimInstance Win32_Process -Filter "ProcessId=$($me.ParentProcessId)" -ErrorAction SilentlyContinue
            if (-not $parent) { break }
            if ($parent.Name -eq 'cmd.exe') { $HostCmdPid = $parent.ProcessId; break }
            if ($parent.Name -in @('explorer.exe','WindowsTerminal.exe','svchost.exe')) { break }
            $me = $parent
        }
    } catch { }
}

# ============ 加载配置 ============
$configPath = Join-Path $PSScriptRoot 'config.ps1'
if (Test-Path $configPath) {
    . $configPath
} else {
    Write-Host '[ERROR] config.ps1 not found next to main.ps1' -ForegroundColor Red
    exit 1
}

$FxCfg   = Join-Path $env:APPDATA 'FxSound\FxSound.settings'
$Presets = Join-Path $env:APPDATA 'FxSound\Presets'

# ============ 窗口控制类型 ============
if (-not ('WinCtl' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class WinCtl {
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);

    public static void Minimize(IntPtr h) { ShowWindow(h, 6); }

    // 把窗口强制提到最前
    public static void BringToFront(IntPtr h) {
        if (h == IntPtr.Zero) return;
        ShowWindow(h, 9);              // SW_RESTORE
        ShowWindow(h, 5);              // SW_SHOW
        // HWND_TOPMOST 后立刻改回 NOTOPMOST，才能真正抢到焦点
        SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002);
        SetWindowPos(h, new IntPtr(-2), 0, 0, 0, 0, 0x0001 | 0x0002);
        BringWindowToTop(h);
        SetForegroundWindow(h);
    }

    // ---- 按窗口类名查找并最小化 ----
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);

    // 向窗口投递关闭消息，等效点击右上角 ×
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    public static void PostClose(IntPtr h) { PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero); } // WM_CLOSE

    public static int FindAndMinimizeByClass(string cls) {
        int n = 0;
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h)) return true;
            var sb = new System.Text.StringBuilder(256);
            GetClassName(h, sb, 256);
            if (sb.ToString() == cls) { ShowWindow(h, 6); n++; }
            return true;
        }, IntPtr.Zero);
        return n;
    }
}
'@ -ErrorAction SilentlyContinue
}

# ============ 控制台窗口 API ============
if (-not ('ConsoleApi' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class ConsoleApi {
    [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);

    // 把窗口提到最前。
    // 注意：绝对不要在这里模拟 ALT 键（keybd_event），那会：
    //   1) 被 ReadKey 读走，造成提示刷屏
    //   2) 误触其它软件的全局快捷键（如 uTools 的 Alt+Space）
    public static void ForceForeground(IntPtr h) {
        if (h == IntPtr.Zero) return;
        if (IsIconic(h)) { ShowWindow(h, 9); }   // SW_RESTORE
        ShowWindow(h, 5);                        // SW_SHOW
        if (GetForegroundWindow() == h) return;

        // 置顶再取消置顶：让窗口浮到最上层，用户能立刻看到
        SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002); // HWND_TOPMOST
        SetWindowPos(h, new IntPtr(-2), 0, 0, 0, 0, 0x0001 | 0x0002); // HWND_NOTOPMOST

        BringWindowToTop(h);
        SetForegroundWindow(h);
    }
}
'@ -ErrorAction SilentlyContinue
}

function Show-ConsoleFront {
    # 控制台窗口不属于 PowerShell 进程，MainWindowHandle 通常为 0，
    # 必须用 GetConsoleWindow() 拿真实句柄，再用 ForceForeground 强制抢焦点。
    try {
        $hwnd = [ConsoleApi]::GetConsoleWindow()
        if ($hwnd -ne [IntPtr]::Zero) {
            [ConsoleApi]::ForceForeground($hwnd)
        }
    } catch { }
}

function Minimize-ForeignWindows {
    # 最小化会抢焦点的窗口（Steam 主界面 / FxSound / UU），保证 CMD 在前
    $targets = @()
    $targets += Get-Process FxSound -ErrorAction SilentlyContinue
    $targets += Get-Process uu -ErrorAction SilentlyContinue
    $targets += Get-Process steamwebhelper -ErrorAction SilentlyContinue
    $targets += Get-Process steam -ErrorAction SilentlyContinue

    $n = 0
    foreach ($p in $targets) {
        if ($p.MainWindowHandle -ne 0) {
            try { [WinCtl]::Minimize($p.MainWindowHandle); $n++ } catch { }
        }
    }
    # Steam 主窗口是 SDL_app 类，挂在 steamwebhelper 下，按类名兜底查找
    try {
        $found = [WinCtl]::FindAndMinimizeByClass('SDL_app')
        $n += $found
    } catch { }
    return $n
}

# ============ 脱离父进程启动（关键）============
# 用 WMI 创建进程：由 WmiPrvSE.exe 生成本进程，完全脱离脚本的进程树，
# 脚本退出或关掉 CMD 都不会连带结束它。
function Start-Detached([string]$file, [string]$workDir, [string]$arguments) {
    # 组装命令行（路径一律加引号）
    $cmdLine = "`"$file`""
    if ($arguments) { $cmdLine = "$cmdLine $arguments" }

    try {
        if ($workDir) {
            # WMI 没有工作目录参数，用 cmd 的 start /d 指定后由 WMI 拉起
            $inner = "start `"`" /d `"$workDir`" $cmdLine"
            $null = Invoke-CimMethod -ClassName Win32_Process -MethodName Create `
                      -Arguments @{ CommandLine = "cmd.exe /c $inner" } -ErrorAction Stop
        } else {
            $null = Invoke-CimMethod -ClassName Win32_Process -MethodName Create `
                      -Arguments @{ CommandLine = $cmdLine } -ErrorAction Stop
        }
        return $true
    } catch {
        # WMI 不可用时退回 ShellExecute
        try {
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName = $file
            if ($arguments) { $psi.Arguments = $arguments }
            if ($workDir) { $psi.WorkingDirectory = $workDir }
            $psi.UseShellExecute = $true
            [void][System.Diagnostics.Process]::Start($psi)
            return $true
        } catch {
            return $false
        }
    }
}

# ============ 启动 FxSound（必须走快捷方式）============
# 实测：直接调 FxSound.exe 会让它的预设下拉框渲染成黑块；
# 通过 .lnk 快捷方式启动则完全正常。快捷方式由 explorer 的 Shell 解析，
# 得到的进程环境与用户双击一致。
function Start-FxSound {
    if (Test-Path $FxLnk) {
        Start-Process -FilePath $FxLnk
    } else {
        # 快捷方式不存在时退回 exe，并给出提示
        Write-Warn "未找到快捷方式，退回直接启动（可能出现界面异常）: $FxLnk"
        Start-Detached $FxExe $FxDir $null
    }

    for ($i = 0; $i -lt 24; $i++) {
        Start-Sleep -Milliseconds 500
        $p = Get-Process FxSound -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($p -and $p.WorkingSet64 -gt 20MB) { break }
    }
    return [bool](Get-Process FxSound -ErrorAction SilentlyContinue)
}

# 目标设备与音量来自 config.ps1

# ============ 输出辅助 ============
function Write-Step([string]$msg) {
    Write-Host ''
    Write-Host ">> $msg" -ForegroundColor Cyan
}
function Write-Ok([string]$msg)   { Write-Host "   [OK] $msg"   -ForegroundColor Green }
function Write-Warn([string]$msg) { Write-Host "   [!] $msg"    -ForegroundColor Yellow }

# ============ 游戏模式前的状态快照 ============
$Snapshot = @{
    DeviceName = ''
    DeviceId   = ''
    Preset     = ''
    Volume     = -1
}

function Initialize-AudioType {
    # 提前加载 Core Audio 接口，供快照 / 设音量 / 还原共用
    if ('Audio' -as [type]) { return $true }
    $code = @'
using System;
using System.Runtime.InteropServices;

[Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioEndpointVolume {
    int f(); int g(); int h(); int i();
    int SetMasterVolumeLevelScalar(float fLevel, Guid pguidEventContext);
    int j();
    int GetMasterVolumeLevelScalar(out float pfLevel);
    int k(); int l(); int m(); int n();
    int SetMute(bool bMute, Guid pguidEventContext);
    int GetMute(out bool pbMute);
}
[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice {
    int Activate(ref Guid id, int clsCtx, IntPtr activationParams, out IAudioEndpointVolume aev);
}
[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator {
    int f();
    int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice endpoint);
}
[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
class MMDeviceEnumeratorComObject { }

public class Audio {
    static IAudioEndpointVolume Vol() {
        var e = new MMDeviceEnumeratorComObject() as IMMDeviceEnumerator;
        IMMDevice dev = null;
        Marshal.ThrowExceptionForHR(e.GetDefaultAudioEndpoint(0, 1, out dev));
        IAudioEndpointVolume v = null;
        var g = typeof(IAudioEndpointVolume).GUID;
        Marshal.ThrowExceptionForHR(dev.Activate(ref g, 23, IntPtr.Zero, out v));
        return v;
    }
    public static float GetVolume() { float v = -1; Marshal.ThrowExceptionForHR(Vol().GetMasterVolumeLevelScalar(out v)); return v; }
    public static void SetVolume(float v) { Marshal.ThrowExceptionForHR(Vol().SetMasterVolumeLevelScalar(v, Guid.Empty)); }
    public static void SetMute(bool m) { Marshal.ThrowExceptionForHR(Vol().SetMute(m, Guid.Empty)); }
}
'@
    try { Add-Type -TypeDefinition $code -ErrorAction Stop; return $true }
    catch { return $false }
}

function Save-Snapshot {
    # 记录进入游戏模式前的 FxSound 设备 / 预设 / 系统音量
    try {
        $Snapshot.DeviceName = Get-FxProp 'output_device_name'
        $Snapshot.DeviceId   = Get-FxProp 'output_device_id'
        $Snapshot.Preset     = Get-FxProp 'preset'
    } catch { }
    try {
        if (Initialize-AudioType) {
            $Snapshot.Volume = [Math]::Round([Audio]::GetVolume() * 100)
        }
    } catch { }
}

function Restore-Snapshot {
    Write-Step '还原为游戏模式前的设置'

    $okAny = $false

    # --- 恢复 FxSound 设备与预设 ---
    if ($Snapshot.DeviceName -and (Test-Path $FxCfg)) {
        try {
            Get-Process FxSound -ErrorAction SilentlyContinue | Stop-Process -Force
            for ($i = 0; $i -lt 20; $i++) {
                if (-not (Get-Process FxSound -ErrorAction SilentlyContinue)) { break }
                Start-Sleep -Milliseconds 300
            }
            Start-Sleep -Milliseconds 600

            $c = Get-Content -Raw -Encoding UTF8 $FxCfg
            $c = $c -replace '(<VALUE\s+name\s*=\s*"output_device_id"\s+val\s*=\s*")[^"]*(")',
                              ('${1}' + $Snapshot.DeviceId + '${2}')
            $c = $c -replace '(<VALUE\s+name\s*=\s*"output_device_name"\s+val\s*=\s*")[^"]*(")',
                              ('${1}' + $Snapshot.DeviceName + '${2}')
            if ($Snapshot.Preset) {
                $c = $c -replace '(<VALUE\s+name\s*=\s*"preset"\s+val\s*=\s*")[^"]*(")',
                                  ('${1}' + $Snapshot.Preset + '${2}')
            }
            [System.IO.File]::WriteAllText($FxCfg, $c, [System.Text.UTF8Encoding]::new($false))

            Write-Ok "输出设备 → $($Snapshot.DeviceName)"
            if ($Snapshot.Preset) { Write-Ok "音效预设 → $($Snapshot.Preset)" }

            # 重启 FxSound（走快捷方式，避免界面渲染异常）
            $null = Start-FxSound
            Write-Ok 'FxSound 已重启'
            $okAny = $true
        } catch {
            Write-Warn "还原 FxSound 失败: $($_.Exception.Message)"
        }
    }

    # --- 恢复系统音量 ---
    if ($Snapshot.Volume -ge 0) {
        try {
            if (-not ('Audio' -as [type])) { throw '音频接口未加载' }
            [Audio]::SetVolume($Snapshot.Volume / 100.0)
            Write-Ok "系统音量 → $($Snapshot.Volume)%"
            $okAny = $true
        } catch {
            Write-Warn "还原音量失败: $($_.Exception.Message)"
        }
    }

    if (-not $okAny) {
        Write-Warn '没有可还原的记录'
    }
    return $okAny
}

# ============ 1. 清理着色器缓存 ============
function Clear-ShaderCache {
    Write-Step '清理着色器缓存'

    $paths = @(
        @{ Path = "$env:LOCALAPPDATA\AMD\DxCache";        Name = 'AMD DxCache' },
        @{ Path = "$env:LOCALAPPDATA\D3DSCache";          Name = 'D3D 着色器缓存' },
        @{ Path = "$SteamDir\steamapps\shadercache\730";  Name = 'CS2 (730) 缓存' }
    )

    $totalFreed = 0
    foreach ($p in $paths) {
        if (-not (Test-Path $p.Path)) { Write-Warn "$($p.Name) 不存在，跳过"; continue }

        $before = (Get-ChildItem $p.Path -Recurse -File -Force -ErrorAction SilentlyContinue |
                   Measure-Object -Property Length -Sum).Sum
        if (-not $before) { $before = 0 }

        Get-ChildItem $p.Path -Force -ErrorAction SilentlyContinue | ForEach-Object {
            Remove-Item $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }

        $after = (Get-ChildItem $p.Path -Recurse -File -Force -ErrorAction SilentlyContinue |
                  Measure-Object -Property Length -Sum).Sum
        if (-not $after) { $after = 0 }

        $freed = $before - $after
        $totalFreed += $freed

        if ($after -eq 0) {
            Write-Ok ("{0} 已清空，释放 {1:N1} MB" -f $p.Name, ($freed / 1MB))
        } else {
            Write-Warn ("{0} 释放 {1:N1} MB，{2:N1} MB 被占用跳过" -f $p.Name, ($freed/1MB), ($after/1MB))
        }
    }
    Write-Ok ("共释放 {0:N1} MB" -f ($totalFreed / 1MB))
}

# ============ 2. FxSound 设置 ============
function Get-FxProp([string]$key) {
    if (-not (Test-Path $FxCfg)) { return '' }
    $c = Get-Content -Raw -Encoding UTF8 $FxCfg
    $m = [regex]::Match($c, '<VALUE\s+name\s*=\s*"' + $key + '"\s+val\s*=\s*"([^"]*)"')
    if ($m.Success) { return [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value) }
    return ''
}

function Set-FxSound {
    Write-Step '配置 FxSound'

    if (-not (Test-Path $FxExe))    { Write-Warn '找不到 FxSound.exe，跳过'; return }
    if (-not (Test-Path $FxCfg))    { Write-Warn '找不到 FxSound 配置，跳过'; return }

    $presetFile = Join-Path $Presets "$TargetPreset.fac"
    $hasPreset = Test-Path $presetFile
    if (-not $hasPreset) { Write-Warn "找不到音效 $TargetPreset.fac，保持原音效" }

    # 关闭 FxSound 释放文件句柄
    Get-Process FxSound -ErrorAction SilentlyContinue | Stop-Process -Force
    for ($i = 0; $i -lt 20; $i++) {
        if (-not (Get-Process FxSound -ErrorAction SilentlyContinue)) { break }
        Start-Sleep -Milliseconds 300
    }
    Start-Sleep -Milliseconds 800

    Copy-Item $FxCfg (Join-Path $env:APPDATA 'FxSound\FxSound.settings.gamemode.bak') -Force -ErrorAction SilentlyContinue

    $c = Get-Content -Raw -Encoding UTF8 $FxCfg
    $c = $c -replace '(<VALUE\s+name\s*=\s*"output_device_id"\s+val\s*=\s*")[^"]*(")',
                      ('${1}' + $TargetDevId + '${2}')
    $c = $c -replace '(<VALUE\s+name\s*=\s*"output_device_name"\s+val\s*=\s*")[^"]*(")',
                      ('${1}' + $TargetDevName + '${2}')
    if ($hasPreset) {
        $c = $c -replace '(<VALUE\s+name\s*=\s*"preset"\s+val\s*=\s*")[^"]*(")',
                          ('${1}' + $TargetPreset + '${2}')
    }
    [System.IO.File]::WriteAllText($FxCfg, $c, [System.Text.UTF8Encoding]::new($false))

    Write-Ok "输出设备: $TargetDevName"
    if ($hasPreset) { Write-Ok "音效预设: $TargetPreset" }

    # 必须走快捷方式启动，直接调 exe 会让预设下拉框渲染成黑块
    $null = Start-FxSound
    Write-Ok 'FxSound 已启动'
}

# ============ 3. 系统音量 ============
function Set-Volume([int]$percent) {
    Write-Step "设置系统音量到 $percent%"

    try {
        if (-not (Initialize-AudioType)) { throw 'Core Audio 接口加载失败' }
        [Audio]::SetVolume($percent / 100.0)
        [Audio]::SetMute($false)
        Start-Sleep -Milliseconds 300
        Write-Ok ("系统音量已设为 {0}%" -f [Math]::Round([Audio]::GetVolume() * 100))
    } catch {
        Write-Warn "音量设置失败: $($_.Exception.Message)"
    }
}

# ============ 4. 启动 UU ============
function Start-UU {
    Write-Step '启动 UU 加速器（已开启"启动后自动加速"）'
    if (-not (Test-Path $UUExe)) { Write-Warn "找不到 UU: $UUExe"; return $false }

    $proc = Get-Process uu -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($proc) {
        Write-Ok 'UU 已在运行'
        # 不唤回前台，避免抢走 CMD 的焦点
        return $true
    }

    Start-Detached $UUExe (Split-Path $UUExe) $null
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 500
        if (Get-Process uu -ErrorAction SilentlyContinue) { break }
    }
    Write-Ok 'UU 已启动，正在自动加速 Steam'
    return $true
}

# ============ Steam 是否已登录 ============
function Test-SteamLoggedIn {
    # 判据：Steam 现在是否处于「已启动并登录」状态。
    # 不看历史登录时间戳 —— 只要 Steam 还开着就算已登录。
    #
    # 依据：
    #   1) steam.exe 进程存在
    #   2) 存在 Chrome_StatusTrayWindow（Steam 托盘图标窗口）
    #      登录后必然出现，主界面最小化/隐藏也不影响
    $steam = Get-Process steam -ErrorAction SilentlyContinue
    if (-not $steam) { return $false }

    try {
        if (-not ('SteamTrayProbe' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Collections.Generic;
public class SteamTrayProbe {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);

    public static int CountClass(string clsName) {
        int n = 0;
        var ids = new List<uint>();
        foreach (var p in System.Diagnostics.Process.GetProcessesByName("steam")) ids.Add((uint)p.Id);
        foreach (var p in System.Diagnostics.Process.GetProcessesByName("steamwebhelper")) ids.Add((uint)p.Id);
        if (ids.Count == 0) return 0;
        EnumWindows((h, l) => {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (ids.Contains(pid)) {
                var sb = new StringBuilder(256);
                GetClassName(h, sb, 256);
                if (sb.ToString() == clsName) n++;
            }
            return true;
        }, IntPtr.Zero);
        return n;
    }
}
'@ -ErrorAction SilentlyContinue
        }
        return ([SteamTrayProbe]::CountClass('Chrome_StatusTrayWindow') -gt 0)
    } catch {
        return $false
    }
}
function Wait-UUAccelerate {
    # 已经登录 Steam 就不需要再等 IP 稳定，直接跳过读秒
    if (Test-SteamLoggedIn) {
        Write-Step '加速等待'
        Write-Ok 'Steam 已登录，跳过等待'
        return $true
    }

    Write-Step "等待加速生效（$UUWaitSec 秒）"
    Write-Host "   加速期间 IP 会变动，等满 $UUWaitSec 秒后再启动 Steam" -ForegroundColor DarkGray
    Write-Host ''
    for ($i = $UUWaitSec; $i -ge 1; $i--) {
        Write-Host ("   {0} 秒..." -f $i) -ForegroundColor DarkGray
        Start-Sleep -Seconds 1
    }
    Write-Ok '加速窗口已过，准备启动 Steam'
    return $true
}

# ============ 6. 启动 Steam（自动登录指定账号）============
function Start-Steam {
    Write-Step "启动 Steam 并登录 $SteamAccount"
    if (-not (Test-Path $SteamExe)) { Write-Warn "找不到 Steam: $SteamExe"; return $false }

    $running = Get-Process steam -ErrorAction SilentlyContinue
    if ($running) {
        Write-Ok 'Steam 已在运行，跳过登录'
        Write-Host '   如需切换账号，请先手动退出 Steam' -ForegroundColor DarkGray
        return $true
    }

    # -login 指定账号直接登录，不影响手动双击启动时的账号选择
    $steamArgs = @('-login', $SteamAccount)
    Write-Host ("   命令: steam.exe {0}" -f ($steamArgs -join ' ')) -ForegroundColor DarkGray

    try {
        Start-Detached $SteamExe $SteamDir ($steamArgs -join ' ')
    } catch {
        Write-Warn "启动失败: $($_.Exception.Message)"
        return $false
    }

    # 等待 Steam 进程出现
    $appeared = $false
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 1
        if (Get-Process steam -ErrorAction SilentlyContinue) { $appeared = $true; break }
        if ($i -in 5, 10, 20) { Write-Host ("   等待中... {0}s" -f $i) -ForegroundColor DarkGray }
    }

    if (-not $appeared) {
        Write-Warn '等待 30 秒仍未检测到 Steam 进程'
        return $false
    }
    Write-Ok "Steam 已启动（${i}s）"

    # 等待登录完成：轮询 loginusers.vdf 中该账号的 timestamp 是否被更新
    Write-Host '   等待登录...' -ForegroundColor DarkGray
    $loginFile = Join-Path $SteamDir 'config\loginusers.vdf'
    $loggedIn = $false

    for ($i = 0; $i -lt 45; $i++) {
        Start-Sleep -Seconds 1
        if (-not (Get-Process steam -ErrorAction SilentlyContinue)) { break }

        if (Test-Path $loginFile) {
            try {
                $c = Get-Content $loginFile -Raw -Encoding UTF8
                # 找到该账号的 timestamp，看是否在最近 60 秒内被更新
                $m = [regex]::Match($c, '"AccountName"\s*"' + [regex]::Escape($SteamAccount) + '"[^}]*?"timestamp"\s*"(\d+)"')
                if ($m.Success) {
                    $ts = [int64]$m.Groups[1].Value
                    $age = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $ts
                    if ($age -le 60) {
                        $loggedIn = $true
                        break
                    }
                }
            } catch { }
        }

        if ($i -in 10, 20, 30) { Write-Host ("   登录中... {0}s" -f $i) -ForegroundColor DarkGray }
    }

    if ($loggedIn) {
        Write-Ok "已登录：$SteamAccount"
    } else {
        Write-Warn '未确认登录状态（不影响继续，Steam 会在后台完成）'
    }
    return $true
}

# ============ 7. 平台启动 ============
function Start-Platform([string]$choice) {
    switch ($choice) {
        '1' {
            Write-Step '通过 5E 平台启动 CS'
            if (-not (Test-Path $E5Exe)) { Write-Warn "找不到 5E: $E5Exe"; return $false }
            Start-Detached $E5Exe (Split-Path $E5Exe)
            Write-Ok '5E 平台已启动'
            return $true
        }
        '2' {
            Write-Step '通过完美平台启动 CS'
            if (-not (Test-Path $PWExe)) { Write-Warn "找不到完美平台: $PWExe"; return $false }
            Start-Detached $PWExe (Split-Path $PWExe)
            Write-Ok '完美世界竞技平台已启动'
            return $true
        }
        '3' {
            Write-Step '通过 Steam 官方启动 CS2'
            Start-Detached 'steam://rungameid/730' $null $null
            Write-Ok '已通过 Steam 启动 CS2'
            return $true
        }
        default { return $false }
    }
}

# ============ 8. 窗口处理 ============
function Hide-AllWindows {
    # 把 FxSound / UU / Steam 主窗口最小化，让桌面露出来
    # 本模式的用途是进 CS，不恢复 Steam 窗口
    $procs = @()
    $procs += Get-Process FxSound -ErrorAction SilentlyContinue
    $procs += Get-Process uu -ErrorAction SilentlyContinue
    $procs += Get-Process steamwebhelper -ErrorAction SilentlyContinue
    $procs += Get-Process steam -ErrorAction SilentlyContinue

    $count = 0
    foreach ($p in $procs) {
        if ($p.MainWindowHandle -ne 0) {
            try {
                [WinCtl]::Minimize($p.MainWindowHandle)
                $count++
            } catch { }
        }
    }

    # Steam 主窗口类名是 SDL_app，按进程名抓不到，这里兜底
    try { $count += [WinCtl]::FindAndMinimizeByClass('SDL_app') } catch { }
    # FxSound / UU 的自绘窗口同样是 SDL_app / vgui 类
    try { $count += [WinCtl]::FindAndMinimizeByClass('vguiPopupWindow') } catch { }

    Write-Ok "已最小化 $count 个窗口"
}

# ============ 主流程 ============

Clear-Host
Write-Host ''
Write-Host '  ============================================' -ForegroundColor Cyan
Write-Host '            CS2 游戏模式' -ForegroundColor Cyan
Write-Host '  ============================================' -ForegroundColor Cyan
Write-Host ''
Write-Host '  正在准备环境（清缓存 / FxSound / 音量 / UU 加速）...' -ForegroundColor DarkGray
Write-Host ''

# 先记录当前状态，按 0 时用于还原
$null = Save-Snapshot
if ($Snapshot.DeviceName) {
    Write-Host ("  已记录当前状态: 设备={0}  预设={1}  音量={2}%" -f `
        $Snapshot.DeviceName, $Snapshot.Preset, $Snapshot.Volume) -ForegroundColor DarkGray
}
Write-Host ''

Clear-ShaderCache
Set-FxSound
Set-Volume $TargetVolume

$uuOk = Start-UU
$steamOk = $false
if ($uuOk) {
    $null = Wait-UUAccelerate
    $steamOk = Start-Steam
} else {
    Write-Warn 'UU 启动失败，跳过加速与 Steam 启动'
}


Write-Host ""
Write-Host "  准备完成，请在弹出窗口中选择启动方式..." -ForegroundColor Cyan

# ===== 选择启动方式：弹出原生窗口 =====
# CMD 是伪控制台窗口(PseudoConsoleWindow)，SetForegroundWindow 对它无效，
# 所以改用 WinForms 弹一个真正能置顶的窗口让用户选择。
function Show-LaunchMenu {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue

    # ============ 视觉参数 ============
    $cardW = 360
    $cardH = 132
    $gapX  = 18
    $gapY  = 18
    $padX  = 26
    $padY  = 26
    $radius = 26

    $glassFill   = [System.Drawing.Color]::FromArgb(22, 255, 255, 255)
    $glassHover  = [System.Drawing.Color]::FromArgb(58, 255, 255, 255)
    $glassActive = [System.Drawing.Color]::FromArgb(88, 255, 255, 255)
    $borderNormal = [System.Drawing.Color]::FromArgb(78, 255, 255, 255)
    $borderCancel = [System.Drawing.Color]::FromArgb(115, 255, 130, 120)
    $numNormal   = [System.Drawing.Color]::FromArgb(105, 255, 255, 255)
    $numCancel   = [System.Drawing.Color]::FromArgb(115, 255, 115, 105)
    $textMain    = [System.Drawing.Color]::White
    $textDim     = [System.Drawing.Color]::FromArgb(160, 255, 255, 255)

    function New-RoundPath($rect, $r) {
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $d = [Math]::Min($r * 2, [Math]::Min($rect.Width, $rect.Height))
        $path.AddArc($rect.X, $rect.Y, $d, $d, 180, 90)
        $path.AddArc($rect.Right - $d, $rect.Y, $d, $d, 270, 90)
        $path.AddArc($rect.Right - $d, $rect.Bottom - $d, $d, $d, 0, 90)
        $path.AddArc($rect.X, $rect.Bottom - $d, $d, $d, 90, 90)
        $path.CloseFigure()
        return $path
    }

    $formW = $padX * 2 + $cardW * 2 + $gapX
    $formH = $padY * 2 + $cardH * 2 + $gapY

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'CS2 游戏模式'
    $form.Size = New-Object System.Drawing.Size($formW, $formH)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'None'
    $form.BackColor = [System.Drawing.Color]::Black
    $form.TopMost = $true
    $form.KeyPreview = $true

    $script:menuResult = ''

    # ---- 背景画布（壁纸）----
    $canvas = New-Object System.Windows.Forms.Panel
    $canvas.Location = New-Object System.Drawing.Point(0, 0)
    $canvas.Size = New-Object System.Drawing.Size($formW, $formH)
    $canvas.BackColor = [System.Drawing.Color]::Black
    $form.Controls.Add($canvas)

    # 壁纸路径存入 Tag，供 Paint 事件使用
    $bgFile = Join-Path $Root 'background.png'
    $canvas.Tag = @{ BgPath = $bgFile }

    $canvas.Add_Paint({
        param($s, $e)
        $g2 = $e.Graphics
        $g2.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g2.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

        $bgPath = $s.Tag.BgPath
        $w = $s.Width; $h = $s.Height

        if ($bgPath -and (Test-Path $bgPath)) {
            try {
                $img = [System.Drawing.Image]::FromFile($bgPath)
                # 居中裁切填满
                $scale = [Math]::Max($w / $img.Width, $h / $img.Height)
                $dw = $img.Width * $scale
                $dh = $img.Height * $scale
                $dx = ($w - $dw) / 2
                $dy = ($h - $dh) / 2
                $g2.DrawImage($img, [int]$dx, [int]$dy, [int]$dw, [int]$dh)
                $img.Dispose()
            } catch {
                $g2.Clear([System.Drawing.Color]::FromArgb(24, 22, 28))
            }
        } else {
            $g2.Clear([System.Drawing.Color]::FromArgb(24, 22, 28))
        }

        # 压暗遮罩
        $mask = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(95, 0, 0, 0))
        $g2.FillRectangle($mask, 0, 0, $w, $h)
        $mask.Dispose()
    })

    # ---- 卡片工厂 ----
    function New-Card($num, $titleText, $descText, $col, $row, $isCancel, $value) {
        $x = $padX + $col * ($cardW + $gapX)
        $y = $padY + $row * ($cardH + $gapY)

        $holder = New-Object System.Windows.Forms.Panel
        $holder.Location = New-Object System.Drawing.Point($x, $y)
        $holder.Size = New-Object System.Drawing.Size($cardW, $cardH)
        $holder.BackColor = [System.Drawing.Color]::Transparent
        $holder.Cursor = 'Hand'

        # 所有绘制需要的数据放进 Tag（事件块里外层变量会失效）
        $holder.Tag = @{
            Value   = $value
            Fill    = $glassFill
            Num     = $num
            Title   = $titleText
            Desc    = $descText
            IsCancel = $isCancel
            Radius  = $radius
            Border  = $(if ($isCancel) { $borderCancel } else { $borderNormal })
            NumCol  = $(if ($isCancel) { $numCancel } else { $numNormal })
            TxtMain = $textMain
            TxtDim  = $textDim
        }
        $canvas.Controls.Add($holder)

        $holder.Add_Paint({
            param($s, $e)
            $g3 = $e.Graphics
            $g3.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $g3.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit

            $info = $s.Tag
            $w = $s.Width; $h = $s.Height
            $r = New-Object System.Drawing.Rectangle(0, 0, ($w - 1), ($h - 1))
            $p = New-RoundPath $r $info.Radius

            # 玻璃填充
            $fb = New-Object System.Drawing.SolidBrush($info.Fill)
            $g3.FillPath($fb, $p)
            $fb.Dispose()

            # 边框
            $pn = New-Object System.Drawing.Pen($info.Border, 1.0)
            $g3.DrawPath($pn, $p)
            $pn.Dispose()
            $p.Dispose()

            # ---- 右侧大号数字 ----
            $fNum = New-Object System.Drawing.Font('Segoe UI', 52, [System.Drawing.FontStyle]::Bold)
            $bNum = New-Object System.Drawing.SolidBrush($info.NumCol)
            $ns = $g3.MeasureString($info.Num, $fNum)
            $g3.DrawString($info.Num, $fNum, $bNum, ($w - $ns.Width - 20), (($h - $ns.Height) / 2))
            $bNum.Dispose(); $fNum.Dispose()

            # ---- 左侧标题 ----
            $fT = New-Object System.Drawing.Font('Microsoft YaHei UI', 15, [System.Drawing.FontStyle]::Bold)
            $bT = New-Object System.Drawing.SolidBrush($info.TxtMain)
            $ts = $g3.MeasureString($info.Title, $fT)
            $tx = 26
            $ty = 36
            $g3.DrawString($info.Title, $fT, $bT, $tx, $ty)
            $bT.Dispose(); $fT.Dispose()

            # ---- 箭头 ----
            $ax = $tx + $ts.Width + 9
            $ay = $ty + $ts.Height / 2
            $ap = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(210, 255, 255, 255), 1.7)
            $ap.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
            $ap.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
            $ap.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
            $g3.DrawLine($ap, ($ax + 2), ($ay - 5.5), ($ax + 7.5), $ay)
            $g3.DrawLine($ap, ($ax + 7.5), $ay, ($ax + 2), ($ay + 5.5))
            $g3.DrawLine($ap, ($ax + 7.5), $ay, ($ax + 12), $ay)
            $ap.Dispose()

            # ---- 描述 ----
            $fD = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
            $bD = New-Object System.Drawing.SolidBrush($info.TxtDim)
            $g3.DrawString($info.Desc, $fD, $bD, 26, ($h - 34))
            $bD.Dispose(); $fD.Dispose()
        })

        # 交互
        $click = {
            param($s, $e)
            $script:menuResult = $s.Tag.Value
            $form.Close()
        }
        $enter = {
            param($s, $e)
            $this.Tag.Fill = $glassHover
            $this.Invalidate()
        }
        $leave = {
            param($s, $e)
            $this.Tag.Fill = $glassFill
            $this.Invalidate()
        }
        $down = {
            param($s, $e)
            $this.Tag.Fill = $glassActive
            $this.Invalidate()
        }

        $holder.Add_Click($click)
        $holder.Add_MouseEnter($enter)
        $holder.Add_MouseLeave($leave)
        $holder.Add_MouseDown($down)

        return $holder
    }

    # ---- 四张卡片 ----
    New-Card '1' '5E 平台'    '5EPlay 对战平台'    0 0 $false '1' | Out-Null
    New-Card '2' '完美平台'   '完美世界竞技平台'     1 0 $false '2' | Out-Null
    New-Card '3' 'Steam 官方' '通过 Steam 直接启动' 0 1 $false '3' | Out-Null
    New-Card '0' '取消并还原' '恢复音量与设备后关闭' 1 1 $true  '0' | Out-Null

    # ---- 键盘 ----
    $form.Add_KeyDown({
        param($s, $e)
        $ch = [string]$e.KeyChar
        if ('1','2','3','0' -contains $ch) { $script:menuResult = $ch; $form.Close() }
        if ($e.KeyCode -eq 'Escape') { $script:menuResult = '0'; $form.Close() }
    })

    # ---- 拖动 ----
    $script:dragPt = $null
    $canvas.Add_MouseDown({ param($s, $e) $script:dragPt = $e.Location })
    $canvas.Add_MouseMove({
        param($s, $e)
        if ($script:dragPt -and $e.Button -eq 'Left') {
            $form.Left += $e.X - $script:dragPt.X
            $form.Top  += $e.Y - $script:dragPt.Y
        }
    })
    $canvas.Add_MouseUp({ $script:dragPt = $null })

    $form.Add_Shown({ $form.Activate(); $form.BringToFront(); $form.Focus() })

    [void]$form.ShowDialog()
    $form.Dispose()
    return $script:menuResult
}
$sel = Show-LaunchMenu

# 用户选 0 或直接关闭窗口：还原声音设置并结束
if ($sel -eq '0' -or [string]::IsNullOrEmpty($sel)) {
    Write-Host ""
    $null = Restore-Snapshot
    Write-Host ""
    Write-Host '  已还原，正在关闭...' -ForegroundColor Green
    exit 0
}


Write-Host ''
Start-Platform $sel | Out-Null

# 把所有窗口最小化，露出桌面
Hide-AllWindows

Write-Host ''
Write-Host '  ============================================' -ForegroundColor Green
Write-Host '   启动完成' -ForegroundColor Green
Write-Host '  ============================================' -ForegroundColor Green
Write-Host ''
Write-Host '  ------------------------------------------------------------' -ForegroundColor DarkGray
Write-Host '   [0] 还原声音设置并退出' -ForegroundColor Yellow
Write-Host ('       （音量 → {0}%  设备 → {1}）' -f $Snapshot.Volume, $Snapshot.DeviceName) -ForegroundColor DarkGray
Write-Host '  ------------------------------------------------------------' -ForegroundColor DarkGray
Write-Host ''
Write-Host '  打完游戏后回到本窗口按 [0] 即可还原并关闭' -ForegroundColor DarkGray
Write-Host ''

# 阻塞等待，只在真正按下 0 时才继续；不做任何轮询
while ($true) {
    Write-Host '  >> ' -NoNewline -ForegroundColor Yellow
    $k = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
    $sel2 = $k.Character

    if ($sel2 -eq '0') {
        Write-Host '0'
        Write-Host ''
        $null = Restore-Snapshot
        Write-Host ''
        Write-Host '  已还原，窗口即将关闭...' -ForegroundColor Green
        # 关闭窗口这件事交给 run.bat：它读 self_pid.txt 里的 cmd PID，
        # 再用 taskkill /F /T /PID 杀掉整棵树。
        # 这里只负责把退出码置 0。
        exit 0
    }

    # 其他按键（含空字符）：换行重新等待，不打印多余提示
    Write-Host ''
}
