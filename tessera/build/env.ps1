# Окружение нативной сборки Slate: закреплённые Node, pnpm и Go, кэши — в одном корне.
#   . tessera\build\env.ps1 -CacheRoot D:\Development\.cache
# Недостающее скачивает и сверяет SHA-256 с таблицей ниже. Меняет только переменные этого процесса,
# ничего не ставит в систему. Rust — rustup по rust-toolchain.toml, MSVC и Windows SDK — Visual Studio 2022,
# версии закреплены ниже: среда как в Developer PowerShell, vcvarsall с -vcvars_ver.
#
# В корне кэшей — по папке на инструмент:
#   go                       GOPATH (модули, тулчейн из version.json) и GOCACHE
#   pnpm                     хранилище, кэш и состояние pnpm
#   electron                 архивы Electron
#   electron-builder         NSIS и signtool, их качает electron-builder
#   buf                      кэш buf, им pnpm generate собирает код API демона
#   cargo                    CARGO_HOME сборки: реестр crates и config.toml с заменой путей
#   tessera-desktop-build    Node, pnpm и Go для сборки, копия ядра с патчами, сертификат разработки
param([string]$CacheRoot = $env:TESSERA_CACHE_ROOT)

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    if (-not $CacheRoot) {
        throw 'Cache root is not set: pass -CacheRoot or set TESSERA_CACHE_ROOT'
    }
    $repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $package = Get-Content -Raw -Encoding UTF8 (Join-Path $repo 'package.json') | ConvertFrom-Json
    $nodeVersion = $package.engines.node
    $pnpmVersion = $package.packageManager -replace '^pnpm@', ''
    # Go для запуска; тулчейн из version.json package.ts берёт через GOTOOLCHAIN, Go сверяет его по sum.golang.org.
    $goVersion = 'go1.26.8'

    # windows_share.node собран со статической CRT: версия MSVC — в его байтах, а образ CI и эта машина
    # по умолчанию на разных. Сменить — здесь и в .github/workflows/release.yml (компонент Visual Studio).
    $msvcVersion = '14.44.35207'
    $sdkVersion = '10.0.26100.0'
    if ($env:VCToolsVersion -ne $msvcVersion -or $env:WindowsSDKVersion -ne "$sdkVersion\") {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if (-not $vs) { throw 'Visual Studio with MSVC x64 tools is not installed' }
        $vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvarsall.bat'
        # Среда vcvarsall — в этот процесс: rustc в ней берёт link.exe из PATH и библиотеки из LIB.
        $installer = Split-Path $vswhere
        $lines = & cmd.exe /c "set `"PATH=$installer;%PATH%`" && `"$vcvars`" x64 $sdkVersion -vcvars_ver=$msvcVersion >nul && set"
        if ($LASTEXITCODE -ne 0) { throw "vcvarsall x64 $sdkVersion -vcvars_ver=$msvcVersion exited with code $LASTEXITCODE" }
        foreach ($line in $lines) {
            $separator = $line.IndexOf('=')
            if ($separator -gt 0) {
                [Environment]::SetEnvironmentVariable($line.Substring(0, $separator), $line.Substring($separator + 1), 'Process')
            }
        }
        if ($env:VCToolsVersion -ne $msvcVersion -or $env:WindowsSDKVersion -ne "$sdkVersion\") {
            throw "MSVC $env:VCToolsVersion and Windows SDK $env:WindowsSDKVersion, expected $msvcVersion and $sdkVersion"
        }
    }

    # При смене версий — SHA-256 из https://nodejs.org/dist/v<версия>/SHASUMS256.txt и https://go.dev/dl/?mode=json.
    $archives = @{
        'node-v26.7.0-win-x64.zip'   = 'd3bd72755141ed32bbcd841228ee81897c8a98d50dfa7dae2179399a0a7c90f8'
        'go1.26.8.windows-amd64.zip' = 'b92c3b2adae85a11ba71fe7216daf0d84e82af4c8ab6c5625807f28622043a59'
    }

    $tools = Join-Path $CacheRoot 'tessera-desktop-build\tools'
    New-Item -ItemType Directory -Force $tools | Out-Null

    function Install-Archive([string]$Url, [string]$Destination) {
        $name = Split-Path -Leaf $Url
        $expected = $archives[$name]
        if (-not $expected) {
            throw "No SHA-256 for $name in tessera\build\env.ps1"
        }
        $download = Join-Path $tools "$name.download"
        & curl.exe -fsSL --retry 3 -o $download $Url
        if ($LASTEXITCODE -ne 0) { throw "curl $Url exited with code $LASTEXITCODE" }
        $actual = (Get-FileHash -Algorithm SHA256 $download).Hash.ToLowerInvariant()
        if ($actual -ne $expected) {
            Remove-Item $download
            throw "$name has SHA-256 $actual, expected $expected"
        }
        $unpack = "$Destination.unpack"
        if (Test-Path $unpack) { Remove-Item -Recurse -Force $unpack }
        New-Item -ItemType Directory $unpack | Out-Null
        & "$env:SystemRoot\System32\tar.exe" -xf $download -C $unpack
        if ($LASTEXITCODE -ne 0) { throw "tar $name exited with code $LASTEXITCODE" }
        Remove-Item $download
        Move-Item $unpack $Destination
    }

    $node = Join-Path $tools "node-v$nodeVersion-win-x64"
    if (-not (Test-Path "$node\node.exe")) {
        Install-Archive "https://nodejs.org/dist/v$nodeVersion/node-v$nodeVersion-win-x64.zip" "$node.archive"
        Move-Item "$node.archive\node-v$nodeVersion-win-x64" $node
        Remove-Item "$node.archive"
    }

    $go = Join-Path $tools $goVersion
    if (-not (Test-Path "$go\bin\go.exe")) {
        Install-Archive "https://go.dev/dl/$goVersion.windows-amd64.zip" "$go.archive"
        Move-Item "$go.archive\go" $go
        Remove-Item "$go.archive"
    }

    $pnpm = Join-Path $tools "pnpm-$pnpmVersion"
    if (-not (Test-Path "$pnpm\pnpm.cmd")) {
        & "$node\npm.cmd" install --global --no-fund --no-audit --prefix "$pnpm.install" "pnpm@$pnpmVersion"
        if ($LASTEXITCODE -ne 0) { throw "npm install pnpm exited with code $LASTEXITCODE" }
        Move-Item "$pnpm.install" $pnpm
    }

    $env:PATH = "$node;$pnpm;$go\bin;$env:PATH"
    $env:GOPATH = Join-Path $CacheRoot 'go'
    $env:GOCACHE = Join-Path $CacheRoot 'go\cache'
    $env:pnpm_config_store_dir = Join-Path $CacheRoot 'pnpm\store'
    $env:pnpm_config_cache_dir = Join-Path $CacheRoot 'pnpm\cache'
    $env:pnpm_config_state_dir = Join-Path $CacheRoot 'pnpm\state'
    # electron_config_cache читает пакет electron, ELECTRON_CACHE — scripts/package.ts для electron-builder.
    $env:electron_config_cache = Join-Path $CacheRoot 'electron'
    $env:ELECTRON_CACHE = $env:electron_config_cache
    $env:ELECTRON_BUILDER_CACHE = Join-Path $CacheRoot 'electron-builder'
    $env:BUF_CACHE_DIR = Join-Path $CacheRoot 'buf'

    # Rust вписывает в строки паник полные пути к исходникам зависимостей — у каждой машины свои, с именем
    # пользователя. Свой CARGO_HOME и замена его пути на /cargo делают windows_share.node одинаковым везде.
    # Флаги target.'cfg(windows)' cargo складывает с флагами цели из scripts/windowsShare.ts.
    $cargo = Join-Path $CacheRoot 'cargo'
    New-Item -ItemType Directory -Force $cargo | Out-Null
    $config = "[target.'cfg(windows)']`nrustflags = ['--remap-path-prefix=$cargo=/cargo']`n"
    [IO.File]::WriteAllText((Join-Path $cargo 'config.toml'), $config, (New-Object Text.UTF8Encoding $false))
    $env:CARGO_HOME = $cargo
}
