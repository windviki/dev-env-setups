Set-StrictMode -Version Latest

function Initialize-Mirrors {
    param([hashtable]$Overrides)

    $defaults = @{
        GitHub = "https://ghfast.top"
        AptSource = "mirrors.ustc.edu.cn"
        Docker = "Aliyun"
        PyPI = "https://pypi.tuna.tsinghua.edu.cn/simple"
        NpmRegistry = "https://registry.npmmirror.com"
        Node = "https://npmmirror.com/mirrors/node"
        RustupDist = "https://mirrors.tuna.tsinghua.edu.cn/rustup"
        RustupUpdate = "https://mirrors.tuna.tsinghua.edu.cn/rustup/rustup"
        CargoRegistry = "rsproxy"
        GoProxy = "https://goproxy.cn,direct"
        GoBinary = "https://mirrors.aliyun.com/golang/"
        RubyBuild = "https://mirrors.aliyun.com/ruby"
        RubyGems = "https://gems.ruby-china.com"
        PHPSource = "https://mirrors.aliyun.com/php-src"
    }
    $script:Mirrors = @{}
    foreach ($key in $defaults.Keys) {
        $script:Mirrors[$key] = if ($Overrides.ContainsKey($key)) { $Overrides[$key] } else { $defaults[$key] }
    }
}

function Set-MirrorEnvironment {
    param([switch]$Persist)
    $values = @{
        MIRROR_FOR_GITHUB = $script:Mirrors.GitHub
        MIRROR_APT_SOURCE = $script:Mirrors.AptSource
        MIRROR_DOCKER = $script:Mirrors.Docker
        MIRROR_PYPI_INDEX = $script:Mirrors.PyPI
        MIRROR_NPM_REGISTRY = $script:Mirrors.NpmRegistry
        MIRROR_NODE = $script:Mirrors.Node
        MIRROR_RUSTUP_DIST = $script:Mirrors.RustupDist
        MIRROR_RUSTUP_UPDATE = $script:Mirrors.RustupUpdate
        MIRROR_CARGO_REGISTRY = $script:Mirrors.CargoRegistry
        MIRROR_GO_PROXY = $script:Mirrors.GoProxy
        MIRROR_GO_BINARY = $script:Mirrors.GoBinary
        MIRROR_RUBY_BUILD = $script:Mirrors.RubyBuild
        MIRROR_RUBYGEMS_SOURCE = $script:Mirrors.RubyGems
        MIRROR_PHP_SOURCE = $script:Mirrors.PHPSource
        UV_DEFAULT_INDEX = $script:Mirrors.PyPI
        NVM_NODEJS_ORG_MIRROR = $script:Mirrors.Node
        RUSTUP_DIST_SERVER = $script:Mirrors.RustupDist
        RUSTUP_UPDATE_ROOT = $script:Mirrors.RustupUpdate
        GOPROXY = $script:Mirrors.GoProxy
        GO111MODULE = "on"
        GO_BINARY_BASE_URL = $script:Mirrors.GoBinary
        G_MIRROR = if ($script:Mirrors.GoBinary -like "*aliyun.com*") { "official|https://golang.google.cn/dl/" } else { "fancyindex|$($script:Mirrors.GoBinary)" }
        UV_INSTALLER_GHE_BASE_URL = if ($script:Mirrors.GitHub) { "$($script:Mirrors.GitHub)/https://github.com" } else { "" }
        UV_PYTHON_INSTALL_MIRROR = if ($script:Mirrors.GitHub) { "$($script:Mirrors.GitHub)/https://github.com/indygreg/python-build-standalone/releases/download" } else { "" }
    }
    foreach ($entry in $values.GetEnumerator()) {
        Set-UserEnvironmentVariable -Name $entry.Key -Value $entry.Value -Persist:$Persist
    }
}

function Set-CargoMirror {
    param([string]$ConfigPath = "")
    if (-not $ConfigPath) {
        $legacyConfig = Join-Path $HOME ".cargo/config"
        $ConfigPath = if (Test-Path $legacyConfig) { $legacyConfig } else { Join-Path $HOME ".cargo/config.toml" }
    }
    $configDirectory = Split-Path $ConfigPath -Parent
    if (-not (Test-Path $configDirectory)) {
        New-Item -ItemType Directory -Path $configDirectory -Force | Out-Null
    }
    $registries = @{
        rsproxy = "sparse+https://rsproxy.cn/index/"
        tuna = "sparse+https://mirrors.tuna.tsinghua.edu.cn/crates.io-index/"
        ustc = "sparse+https://mirrors.ustc.edu.cn/crates.io-index/"
        sjtu = "sparse+https://mirrors.sjtug.sjtu.edu.cn/git/crates.io-index/"
    }
    $name = $script:Mirrors.CargoRegistry
    if (-not $registries.ContainsKey($name)) {
        throw "Unsupported Windows Cargo mirror: $name. Supported: $($registries.Keys -join ', ')"
    }
    $beginMarker = "# dev-env-setups cargo mirror BEGIN"
    $endMarker = "# dev-env-setups cargo mirror END"
    $existing = if (Test-Path $configPath) { [System.IO.File]::ReadAllText($configPath) } else { "" }
    if ($existing -and $existing -notlike "*$beginMarker*") {
        if ($existing -match "\[source\.crates-io\]") {
            Write-LogInfo "Cargo source is already configured; preserving $ConfigPath"
            return
        }
    }
    elseif ($existing -like "*$beginMarker*") {
        $existing = [regex]::Replace($existing, "(?ms)^# dev-env-setups cargo mirror BEGIN\r?\n.*?^# dev-env-setups cargo mirror END\r?\n?", "")
    }

    $block = @"
$beginMarker
[source.crates-io]
replace-with = 'dev-env-mirror'

[source.dev-env-mirror]
registry = '$($registries[$name])'

[registries.dev-env-mirror]
index = '$($registries[$name])'
$endMarker
"@
    $prefix = if ($existing.Trim()) { $existing.TrimEnd() + "`n`n" } else { "" }
    Write-Utf8File -Path $configPath -Content ($prefix + $block + "`n")
}
