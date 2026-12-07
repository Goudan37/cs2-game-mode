param([string]$PidFile)

if (-not (Test-Path $PidFile)) { exit 1 }
$target = (Get-Content $PidFile -Raw).Trim()
if (-not $target) { exit 1 }
if ($target -notmatch '^\d+$') { exit 1 }

# 用 WMI 创建进程：父进程是 WmiPrvSE，完全脱离当前窗口的进程树
$cmd = "cmd.exe /c ping -n 2 127.0.0.1 >nul & taskkill /F /T /PID $target"
try {
    $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmd }
    exit ([int]$r.ReturnValue)
} catch {
    exit 9
}