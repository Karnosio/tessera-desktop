# Помощник из C:\out в открытом Sandbox, с выводом: tessera\sandbox\ps.ps1 $id shot.ps1 -Name main
# Аргументы идут через wsb -> cmd -> PowerShell; кавычки и кириллицу передавать через click.cmd:
#   wsb exec --id $id -r ExistingLogin -c 'C:\out\click.cmd Включить'
param(
    [Parameter(Mandatory = $true)][string]$Id,
    [Parameter(Mandatory = $true)][string]$Script,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments
)

$out = Join-Path $env:USERPROFILE 'tessera-sandbox\out'
Remove-Item "$out\ps.txt" -ErrorAction SilentlyContinue
& wsb.exe exec --id $Id -r ExistingLogin -c "cmd /c powershell -NoProfile -ExecutionPolicy Bypass -File C:\out\$Script $($Arguments -join ' ') > C:\out\ps.txt 2>&1" | Out-Null
if (Test-Path "$out\ps.txt") { Get-Content "$out\ps.txt" }
