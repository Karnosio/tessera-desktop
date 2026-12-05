# Close Slate and copy its settings.db* to C:\out\db for editing on the host
Get-Process Slate -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 2
New-Item -ItemType Directory -Force C:\out\db | Out-Null
Remove-Item C:\out\db\* -Force -ErrorAction SilentlyContinue
Copy-Item C:\ProgramData\Slate\settings.db* C:\out\db\ -Force
Get-ChildItem C:\out\db | ForEach-Object { "$($_.Name) $($_.Length)" }
