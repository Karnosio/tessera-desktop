# Кладёт установщики и снимок в %USERPROFILE%\tessera-sandbox, открывает Windows Sandbox и печатает его id.
#   $id = tessera\sandbox\run.ps1 [установщик.exe ...]     по умолчанию — свежий из release\
#
# Внутри: wsb exec --id $id -r ExistingLogin -c 'C:\in\<установщик>.exe /S'
#   ExistingLogin работает, только пока окно открыто; иначе -r System.
#   Файлы, положенные в in после запуска, внутри не видны — новые класть в out.
#   Помощники из tools\ кладутся в out, запускать через ps.ps1.
# «Windows Sandbox failed to initialize» после неудачного запуска: завис WindowsSandboxServer, его закрыть.
param([string[]]$Installer)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
if (-not $Installer) {
    $Installer = @(Get-ChildItem (Join-Path $here '..\..\release\*-x64.exe') |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 | ForEach-Object FullName)
    if (-not $Installer) { throw 'No installer in release\' }
}
$root = Join-Path $env:USERPROFILE 'tessera-sandbox'
New-Item -ItemType Directory -Force "$root\in", "$root\out" | Out-Null
Copy-Item ($Installer + "$here\snapshot.ps1", "$here\snapshot.cmd") "$root\in\"
Copy-Item "$here\tools\*" "$root\out\"
$config = ((Get-Content -Raw "$here\slate-test.wsb").Replace('@ROOT@', $root)) -replace '\r?\n', ''
$started = & wsb.exe start --config $config
$id = ($started | Select-String '^Id: (.+)$' | Select-Object -First 1).Matches[0].Groups[1].Value.Trim()
Start-Process wsb.exe -ArgumentList 'connect', '--id', $id -WindowStyle Hidden
$id
