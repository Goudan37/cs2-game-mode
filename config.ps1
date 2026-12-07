# ============================================================
#  CS2 游戏模式 - 配置文件
# ============================================================
#  本文件中的路径会自动探测，通常只需要改 SteamAccount
# ============================================================

function Find-FirstExisting {
    param([string[]]$Paths)
    foreach ($p in $Paths) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    return $null
}

# 从注册表卸载信息里按显示名模糊查找可执行文件
function Find-FromUninstall {
    param([string]$NamePattern, [string]$ExeName)
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($r in $roots) {
        if (-not (Test-Path $r)) { continue }
        foreach ($k in Get-ChildItem $r -ErrorAction SilentlyContinue) {
            $props = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
            if (-not $props) { continue }
            if ($props.DisplayName -match $NamePattern) {
                $hint = $props.DisplayIcon
                if (-not $hint) { $hint = $props.UninstallString }
                if ($hint) {
                    $hint = $hint.Trim('"') -replace ',\d+$', ''
                    $dir = Split-Path $hint -Parent
                    if ($dir) {
                        $cand = Join-Path $dir $ExeName
                        if (Test-Path $cand) { return $cand }
                    }
                }
            }
        }
    }
    return $null
}

# ---------------- FxSound ----------------
$FxExe = 'C:\Program Files\FxSound LLC\FxSound\FxSound.exe'
$FxDir = 'C:\Program Files\FxSound LLC\FxSound'

# FxSound 必须通过快捷方式启动，直接调 exe 会让预设下拉框渲染成黑块
$FxLnk = Join-Path $env:PUBLIC 'Desktop\FxSound.lnk'
if (-not (Test-Path $FxLnk)) {
    $FxLnk = 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\FxSound\FxSound.lnk'
}

# ---------------- UU 加速器 ----------------
# 自动探测，探测不到就手动填：
# $UUExe = 'C:\Program Files\Netease\UU\uu_launcher.exe'

if (-not $UUExe) {
    $UUExe = Find-FirstExisting @(
        'C:\Program Files\Netease\UU\uu_launcher.exe',
        'C:\Program Files (x86)\Netease\UU\uu_launcher.exe',
        (Join-Path $env:LOCALAPPDATA 'Netease\UU\uu_launcher.exe')
    )
}
if (-not $UUExe) { $UUExe = Find-FromUninstall 'UU|网易' 'uu_launcher.exe' }

# ---------------- Steam ----------------
$SteamPath = $null
try {
    $SteamPath = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction Stop).SteamPath
} catch { }

if (-not $SteamPath) {
    foreach ($p in @('C:\Program Files (x86)\Steam', 'C:\Program Files\Steam')) {
        if (Test-Path (Join-Path $p 'steam.exe')) { $SteamPath = $p; break }
    }
}
if ($SteamPath) { $SteamPath = $SteamPath -replace '/', '\' }

$SteamExe = ''
$SteamDir = ''
if ($SteamPath) {
    $SteamExe = Join-Path $SteamPath 'steam.exe'
    $SteamDir = $SteamPath
}

# ★ 必填：游戏模式下自动登录的 Steam 账号名
$SteamAccount = 'YOUR_STEAM_ACCOUNT'

# ---------------- 对战平台 ----------------
# 自动探测，探测不到就手动填：
# $E5Exe = 'C:\Program Files\5EPlay\5EClient\5EClient.exe'

if (-not $E5Exe) {
    $E5Exe = Find-FirstExisting @(
        'C:\Program Files\5EPlay\5EClient\5EClient.exe',
        'C:\Program Files (x86)\5EPlay\5EClient\5EClient.exe'
    )
}
if (-not $E5Exe) { $E5Exe = Find-FromUninstall '5E' '5EClient.exe' }

if (-not $PWExe) {
    $PWExe = Find-FirstExisting @(
        'C:\Program Files\PerfectWorld Arena\完美世界竞技平台.exe',
        'C:\Program Files\perfectworldarena\完美世界竞技平台.exe',
        (Join-Path $env:LOCALAPPDATA 'perfectworldarena\完美世界竞技平台.exe')
    )
}
if (-not $PWExe) { $PWExe = Find-FromUninstall '完美世界' '完美世界竞技平台.exe' }

# ---------------- 音效与音量 ----------------

# ★ 必填：FxSound 要切换到的输出设备名称
#   必须和 FxSound 下拉框里显示的完全一致
$TargetDevName = 'YOUR_OUTPUT_DEVICE_NAME'

# ★ 必填：该设备的端点 ID
#   获取方法：pnputil /enum-devices /class AudioEndpoint
#   在输出里找你的播放设备，记下 SWD\MMDEVAPI\ 之后的部分
#   形如 {0.0.0.00000000}.{xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx}
$TargetDevId = 'YOUR_OUTPUT_DEVICE_ID'

# 游戏模式使用的音效预设名（对应 %APPDATA%\FxSound\Presets\<名字>.fac）
$TargetPreset = 'CS2竞技脚步'

# 系统音量目标值（0-100）
$TargetVolume = 35

# 启动 UU 后等待加速生效的秒数
$UUWaitSec = 7

# ---------------- CS2 着色器缓存 ----------------
$ShaderCacheDir = ''
if ($SteamPath) {
    $ShaderCacheDir = Join-Path $SteamPath 'steamapps\shadercache\730'
}
