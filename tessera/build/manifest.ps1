# SHA-256 файлов сборки без подписей Authenticode: локальная сборка и сборка CI одного коммита должны совпасть.
#   tessera\build\manifest.ps1 [папка, по умолчанию release\win-unpacked]
# У PE-файлов в хеш не входят поле CheckSum, запись каталога сертификатов и сами сертификаты в конце файла —
# так же их пропускает Authenticode; подписи разных сборок различаются хотя бы меткой времени.
param([string]$Directory = (Join-Path $PSScriptRoot '..\..\release\win-unpacked'))

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path $Directory).ProviderPath.TrimEnd('\')
$sha256 = [Security.Cryptography.SHA256]::Create()
$files = @{}
foreach ($file in Get-ChildItem $root -Recurse -File) {
    $files[$file.FullName.Substring($root.Length + 1).Replace('\', '/')] = $file.FullName
}
$names = [string[]]$files.Keys
[Array]::Sort($names, [StringComparer]::Ordinal)
foreach ($name in $names) {
    $bytes = [IO.File]::ReadAllBytes($files[$name])
    $length = $bytes.Length
    $mark = ''
    if ($length -gt 64 -and $bytes[0] -eq 0x4D -and $bytes[1] -eq 0x5A) {
        $header = [BitConverter]::ToInt32($bytes, 0x3C)
        if ($header -gt 0 -and $header + 160 -lt $length -and [BitConverter]::ToUInt32($bytes, $header) -eq 0x4550) {
            $optional = $header + 24
            $wide = [BitConverter]::ToUInt16($bytes, $optional) -eq 0x20B
            $directoryCount = [BitConverter]::ToUInt32($bytes, $optional + $(if ($wide) { 108 } else { 92 }))
            [Array]::Clear($bytes, $optional + 64, 4)
            if ($directoryCount -gt 4) {
                $security = $optional + $(if ($wide) { 112 } else { 96 }) + 4 * 8
                $certificates = [BitConverter]::ToInt32($bytes, $security)
                if ([BitConverter]::ToInt32($bytes, $security + 4) -gt 0) {
                    $length = $certificates
                    $mark = '  signed'
                }
                [Array]::Clear($bytes, $security, 8)
            }
        }
    }
    $hash = -join ($sha256.ComputeHash($bytes, 0, $length) | ForEach-Object { $_.ToString('x2') })
    "$hash  $name$mark"
}
