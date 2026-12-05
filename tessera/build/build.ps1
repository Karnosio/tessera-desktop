# Установщик Windows x64, нативная сборка: Go, Rust с MSVC, Electron и NSIS — на этой же Windows.
#   tessera\build\build.ps1 -CacheRoot D:\Development\.cache
#   tessera\build\build.ps1 -CacheRoot D:\Development\.cache -Pfx <релизный.pfx> -PasswordFile <файл с паролем>
# Без -Pfx подписывает сертификатом разработки из кэша, при первой сборке создаёт его.
# Пароль — из -PasswordFile или SLATE_PFX_PASSWORD; ни сертификат, ни пароль в репозиторий и в кэш не попадают.
# Окружение, тулчейн и кэши — env.ps1; переменные процесса после сборки возвращаются как были.
param(
    [string]$CacheRoot = $env:TESSERA_CACHE_ROOT,
    [string]$Pfx = $env:SLATE_PFX,
    [string]$PasswordFile
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$signing = Join-Path $repo 'signing.local.json'

# Нативные программы — с проверкой кода выхода; их stderr при 'Stop' в PowerShell 5.1 стал бы ошибкой.
# Без param: иначе PowerShell принял бы ключи программы (-C, -c) за свои.
function Invoke-Native {
    $file = $args[0]
    $rest = @($args | Select-Object -Skip 1)
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & $file @rest } finally { $ErrorActionPreference = $saved }
    if ($LASTEXITCODE -ne 0) { throw "$file $($rest -join ' ') exited with code $LASTEXITCODE" }
}

$variables = 'PATH', 'GOPATH', 'GOCACHE', 'pnpm_config_store_dir', 'pnpm_config_cache_dir', 'pnpm_config_state_dir',
    'electron_config_cache', 'ELECTRON_CACHE', 'ELECTRON_BUILDER_CACHE', 'BUF_CACHE_DIR', 'CARGO_HOME', 'SING_BOX_DIRECTORY'
$saved = @{}
foreach ($name in $variables) { $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
Push-Location $repo
try {
    . (Join-Path $PSScriptRoot 'env.ps1') -CacheRoot $CacheRoot
    $work = Join-Path $CacheRoot 'tessera-desktop-build'
    $ephemeral = [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet

    # Версии в журнал: локальную сборку и сборку CI сверять и по ним.
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'Visual Studio with MSVC x64 tools is not installed' }
    $msvc = (Get-Content (Join-Path $vs 'VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt')).Trim()
    Write-Host "Node $(node --version), pnpm $(pnpm --version), $(go version), $(rustc --version), MSVC $msvc"

    # Ядро — чистый клон ../sing-box (без него — GitHub) на теге из version.json, патчи — на копию в кэше.
    $coreOrigin = (Resolve-Path (Join-Path $repo '..')).Path + '\sing-box'
    if (-not (Test-Path "$coreOrigin\.git")) { $coreOrigin = 'https://github.com/SagerNet/sing-box.git' }
    $coreTag = 'v' + (Get-Content -Raw (Join-Path $repo 'version.json') | ConvertFrom-Json).version
    $core = Join-Path $work 'sing-box'
    if (-not (Test-Path "$core\.git")) {
        Invoke-Native git clone --quiet -c core.autocrlf=false $coreOrigin $core
    }
    Invoke-Native git -C $core fetch --quiet --tags $coreOrigin
    Invoke-Native git -C $core -c advice.detachedHead=false checkout --quiet --force $coreTag
    Invoke-Native git -C $core clean -fdq
    $patches = @(Get-ChildItem (Join-Path $repo 'tessera\patches\sing-box\*.patch') | ForEach-Object FullName)
    Invoke-Native git -C $core apply @patches
    $env:SING_BOX_DIRECTORY = $core

    # Один сертификат на все сборки одного вида: демон сверяет подпись установщика обновления со своей.
    if ($Pfx) {
        if ($PasswordFile) {
            $password = [IO.File]::ReadAllText($PasswordFile).TrimEnd("`r", "`n")
        } elseif ($env:SLATE_PFX_PASSWORD) {
            $password = $env:SLATE_PFX_PASSWORD
        } else {
            throw 'Pfx password is not set: pass -PasswordFile or set SLATE_PFX_PASSWORD'
        }
        $pfxPath = (Resolve-Path $Pfx).ProviderPath
    } else {
        $pfxPath = Join-Path $work 'cert\dev.pfx'
        $password = 'dev'
        $current = $null
        if (Test-Path $pfxPath) {
            $current = New-Object Security.Cryptography.X509Certificates.X509Certificate2 -ArgumentList $pfxPath, $password, $ephemeral
        }
        if ($null -eq $current -or $current.NotAfter -lt (Get-Date).AddDays(7)) {
            $key = New-Object Security.Cryptography.RSACng 3072
            $request = New-Object Security.Cryptography.X509Certificates.CertificateRequest -ArgumentList 'CN=Tessera Development',
                $key, ([Security.Cryptography.HashAlgorithmName]::SHA256), ([Security.Cryptography.RSASignaturePadding]::Pkcs1)
            $usages = New-Object Security.Cryptography.OidCollection
            [void]$usages.Add((New-Object Security.Cryptography.Oid '1.3.6.1.5.5.7.3.3'))
            $request.CertificateExtensions.Add((New-Object Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension $usages, $false))
            $created = $request.CreateSelfSigned([DateTimeOffset]::UtcNow.AddDays(-1), [DateTimeOffset]::UtcNow.AddDays(365))
            New-Item -ItemType Directory -Force (Split-Path $pfxPath) | Out-Null
            [IO.File]::WriteAllBytes($pfxPath, $created.Export('Pfx', $password))
            $created.Reset()
            $key.Dispose()
        }
        if ($null -ne $current) { $current.Reset() }
    }
    $certificate = New-Object Security.Cryptography.X509Certificates.X509Certificate2 -ArgumentList $pfxPath, $password, $ephemeral
    $thumbprint = $certificate.Thumbprint
    Write-Host "Signing with $($certificate.Subject), $thumbprint, until $($certificate.NotAfter.ToString('yyyy-MM-dd'))"
    $certificate.Reset()
    $json = @{ windows = @{ certificateFile = $pfxPath; certificatePassword = $password } } | ConvertTo-Json
    [IO.File]::WriteAllText($signing, $json, (New-Object Text.UTF8Encoding $false))
    Remove-Variable password

    foreach ($directory in 'release', 'bin\windows') {
        if (Test-Path $directory) { Remove-Item -Recurse -Force $directory }
    }
    Invoke-Native pnpm install --frozen-lockfile
    Invoke-Native pnpm package:win x64

    # pnpm package:win возвращал 0 и без установщика, поэтому проверяем сами файлы.
    $installer = @(Get-ChildItem 'release\*-x64.exe')
    if ($installer.Count -ne 1) { throw "Expected one installer in release, found $($installer.Count)" }
    $unpacked = 'release\win-unpacked'
    $files = @($installer[0].FullName) + @(Get-ChildItem "$unpacked\*.exe", "$unpacked\resources\daemon\*.exe",
        "$unpacked\resources\native\*.node" | ForEach-Object FullName)
    foreach ($file in $files) {
        $signature = Get-AuthenticodeSignature $file
        # UnknownError — подпись цела, но корень самоподписанный и в системе не доверен; подмену даёт HashMismatch.
        if ($null -eq $signature.SignerCertificate -or $signature.SignerCertificate.Thumbprint -ne $thumbprint -or
            $signature.Status -notin 'Valid', 'UnknownError') {
            throw "$file : signature $($signature.Status), signer $($signature.SignerCertificate.Thumbprint)"
        }
        if ($null -eq $signature.TimeStamperCertificate) { throw "$file has no timestamp" }
    }
    Write-Host "Signed: $($installer[0].FullName)"
} finally {
    if (Test-Path $signing) { Remove-Item $signing }
    Pop-Location
    foreach ($name in $variables) { [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process') }
}
