# Put the edited C:\out\db\settings.db back (without -wal and -shm), start the test server and Slate
param([string]$Installer)
Get-Process Slate -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 2
Remove-Item C:\ProgramData\Slate\settings.db-wal, C:\ProgramData\Slate\settings.db-shm -Force -ErrorAction SilentlyContinue
Copy-Item C:\out\db\settings.db C:\ProgramData\Slate\settings.db -Force
Get-ChildItem C:\ProgramData\Slate -Filter 'settings.db*' | ForEach-Object { "$($_.Name) $($_.Length)" }
& C:\out\start-serve.ps1
if ($Installer) {
    try { "installer " + (Invoke-WebRequest -UseBasicParsing -Method Head -TimeoutSec 10 "http://127.0.0.1:8099/$Installer").Headers['Content-Length'] } catch { "error " + $_.Exception.Message }
}
Start-Process 'C:\Program Files\Slate\Slate.exe'
