# Set the user's preferred languages (Settings > Language) and restart Slate: langs.ps1 uk-UA,en-US
# From the host pass the list quoted, or PowerShell makes it an array: ps.ps1 $id langs.ps1 'uk-UA,en-US'
param([string]$List)
$tags = $List.Split(',')
$languages = New-WinUserLanguageList $tags[0]
for ($i = 1; $i -lt $tags.Count; $i++) { $languages.Add((New-Object Microsoft.InternationalSettings.Commands.WinUserLanguage $tags[$i])) }
Set-WinUserLanguageList $languages -Force -WarningAction SilentlyContinue
"list: " + ((Get-WinUserLanguageList).LanguageTag -join ',')
Get-Process Slate -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 2
Start-Process 'C:\Program Files\Slate\Slate.exe'
