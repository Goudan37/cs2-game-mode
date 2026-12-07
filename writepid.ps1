param([string]$Out)
$me = Get-CimInstance Win32_Process -Filter "ProcessId=$PID" -ErrorAction SilentlyContinue
while ($me -and $me.ParentProcessId -gt 0) {
    $parent = Get-CimInstance Win32_Process -Filter "ProcessId=$($me.ParentProcessId)" -ErrorAction SilentlyContinue
    if (-not $parent) { break }
    if ($parent.Name -eq 'cmd.exe') {
        $parent.ProcessId | Out-File -FilePath $Out -Encoding ascii -Force
        break
    }
    if ($parent.Name -in @('explorer.exe','WindowsTerminal.exe','svchost.exe')) { break }
    $me = $parent
}