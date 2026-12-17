[CmdletBinding()]
param(
    [string]$Only = "",
    [string]$Skip = "",
    [switch]$CN,
    [switch]$Docker,
    [string]$BaseImage = $(if ($env:BASE_IMAGE) { $env:BASE_IMAGE } else { "ubuntu:22.04" }),
    [string]$Output = "",
    [switch]$DryRun,
    [Alias("h")]
    [switch]$Help,
    [string]$CNGitHubProxy = $env:MIRROR_FOR_GITHUB,
    [string]$CNAptSource = $env:MIRROR_APT_SOURCE,
    [string]$CNDockerMirror = $env:MIRROR_DOCKER,
    [string]$CNPyPIIndex = $env:MIRROR_PYPI_INDEX,
    [string]$CNNpmRegistry = $env:MIRROR_NPM_REGISTRY,
    [string]$CNNodeMirror = $env:MIRROR_NODE,
    [string]$CNRustupDist = $env:MIRROR_RUSTUP_DIST,
    [string]$CNRustupUpdate = $env:MIRROR_RUSTUP_UPDATE,
    [string]$CNCargoRegistry = $env:MIRROR_CARGO_REGISTRY,
    [string]$CNGoProxy = $env:MIRROR_GO_PROXY,
    [string]$CNGoBinary = $env:MIRROR_GO_BINARY,
    [string]$CNRubyBuildMirror = $env:MIRROR_RUBY_BUILD,
    [string]$CNRubyGemsSource = $env:MIRROR_RUBYGEMS_SOURCE,
    [string]$CNPHPSource = $env:MIRROR_PHP_SOURCE
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$script:ProjectRoot = $PSScriptRoot
$script:Version = "1.0.0"
$script:SetupBoundParameters = $PSBoundParameters
$script:IsDryRun = [bool]$DryRun
$script:UseCN = [bool]$CN

. (Join-Path $ProjectRoot "windows/common.ps1")
. (Join-Path $ProjectRoot "windows/mirrors.ps1")
. (Join-Path $ProjectRoot "windows/modules.ps1")

function Show-Usage {
    @"
dev-env-setups v$Version - Windows native and Linux Docker development environments

Usage:
  powershell -ExecutionPolicy Bypass -File setup.ps1 [options]

Module selection:
  -Only MODULES          Install only comma-separated modules
  -Skip MODULES          Skip comma-separated modules
  Modules: $($script:AllModules -join ",")

Network:
  -CN                    Enable China mainland mirrors
  -CNGitHubProxy URL     Override the GitHub proxy (use 'direct' for official URLs)
  -CNPyPIIndex URL       Override the Python package index
  -CNNpmRegistry URL     Override the npm registry
  -CNNodeMirror URL      Override Node.js binary downloads
  -CNRustupDist URL      Override the rustup distribution server
  -CNRustupUpdate URL    Override the rustup update server
  -CNCargoRegistry NAME  Override the Cargo registry
  -CNGoProxy URL         Override GOPROXY
  -CNGoBinary URL        Override Go binary downloads

Modes:
  -Docker                Generate the Linux Dockerfile through setup.sh
  -BaseImage IMAGE       Linux base image (default: $BaseImage)
  -Output PATH           Write Dockerfile as UTF-8 without BOM
  -DryRun                Preview native module execution
  -Help, -h              Show this help

Examples:
  .\setup.ps1 -CN
  .\setup.ps1 -CN -Only uv,nvm,rustup,gvm,sdkman
  .\setup.ps1 -CN -Skip docker,code-server
  .\setup.ps1 -CN -Docker -Output Dockerfile
  .\setup.ps1 -DryRun -Only base,uv
"@
}

function Resolve-SelectedModules {
    [CmdletBinding()]
    param()

    if ($Only) {
        $selected = @($Only.Split(",") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        foreach ($name in $selected) {
            if ($script:AllModules -notcontains $name) {
                throw "Unknown module: $name. Available modules: $($script:AllModules -join ', ')"
            }
        }
    }
    else {
        $selected = @($script:AllModules)
    }

    if ($Skip) {
        $skipped = @($Skip.Split(",") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        foreach ($name in $skipped) {
            if ($script:AllModules -notcontains $name) {
                throw "Unknown module in -Skip: $name"
            }
        }
        $selected = @($selected | Where-Object { $skipped -notcontains $_ })
    }

    if ($selected.Count -eq 0) {
        throw "No modules selected. Check -Only and -Skip."
    }

    return [string[]]$selected
}

function Initialize-MirrorConfiguration {
    $overrides = @{
        GitHub = $CNGitHubProxy
        AptSource = $CNAptSource
        Docker = $CNDockerMirror
        PyPI = $CNPyPIIndex
        NpmRegistry = $CNNpmRegistry
        Node = $CNNodeMirror
        RustupDist = $CNRustupDist
        RustupUpdate = $CNRustupUpdate
        CargoRegistry = $CNCargoRegistry
        GoProxy = $CNGoProxy
        GoBinary = $CNGoBinary
        RubyBuild = $CNRubyBuildMirror
        RubyGems = $CNRubyGemsSource
        PHPSource = $CNPHPSource
    }
    foreach ($key in @($overrides.Keys)) {
        if ([string]::IsNullOrEmpty($overrides[$key])) {
            $overrides.Remove($key)
        }
    }
    if ($script:SetupBoundParameters.ContainsKey("CNGitHubProxy")) {
        if ($CNGitHubProxy -eq "direct") { $CNGitHubProxy = "" }
        $overrides["GitHub"] = $CNGitHubProxy
    }
    Initialize-Mirrors -Overrides $overrides

    if ($UseCN) {
        Set-MirrorEnvironment -Persist:(-not $Docker -and -not $IsDryRun)
    }
}

function Invoke-NativeSetup {
    param([string[]]$Modules)

    if ($env:OS -ne "Windows_NT") {
        throw "setup.ps1 native mode requires Windows."
    }

    Write-LogStep "Windows native development environment"
    Write-LogInfo "Architecture: $([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture)"
    Write-LogInfo "Modules: $($Modules -join ', ')"
    Write-LogInfo "Network: $(if ($UseCN) { 'China mainland mirrors' } else { 'international' })"

    if ($IsDryRun) {
        foreach ($module in $Modules) {
            Write-LogInfo "[DRY-RUN] Would execute Install-$($script:ModuleFunctions[$module])"
        }
        return
    }

    Enable-ManagedEnvironment
    $failures = @()
    foreach ($module in $Modules) {
        Write-LogStep "Installing module: $module"
        try {
            $functionName = "Install-$($script:ModuleFunctions[$module])"
            & $functionName
            Write-LogInfo "Module completed: $module"
        }
        catch {
            $failures += $module
            Write-LogError "Module $module failed: $($_.Exception.Message)"
        }
    }

    Import-ManagedEnvironment
    if ($failures.Count -gt 0) {
        throw "Failed modules: $($failures -join ', ')"
    }
    Write-LogInfo "All selected Windows native modules completed."
}

function Get-GitBash {
    $candidates = @(
        (Join-Path $env:ProgramFiles "Git\bin\bash.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Git\bin\bash.exe")
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate -PathType Leaf)) {
            return $candidate
        }
    }

    $git = Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($git) {
        $candidate = Join-Path (Split-Path (Split-Path $git.Source -Parent) -Parent) "bin\bash.exe"
        if (Test-Path $candidate -PathType Leaf) {
            return $candidate
        }
    }
    throw "Git Bash is required for -Docker. Install the base module first."
}

function Export-LinuxDockerfile {
    param([string[]]$Modules)

    $bash = Get-GitBash
    $arguments = @((Join-Path $ProjectRoot "setup.sh"), "--docker", "--base-image", $BaseImage, "--only", ($Modules -join ","))
    if ($UseCN) {
        $arguments += "--cn"
        if (-not $script:Mirrors.GitHub) {
            $arguments += @("--cn-github-proxy", "direct")
        }
    }

    Write-LogInfo "Generating Linux Dockerfile with Git Bash"
    $lines = @(& $bash @arguments)
    if ($LASTEXITCODE -ne 0) {
        throw "setup.sh Dockerfile generation failed with exit code $LASTEXITCODE"
    }

    if ($Output) {
        $fullPath = [System.IO.Path]::GetFullPath($Output)
        $parent = Split-Path $fullPath -Parent
        if (-not (Test-Path $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        Write-Utf8File -Path $fullPath -Content (($lines -join "`n") + "`n")
        Write-LogInfo "Dockerfile written to $fullPath"
    }
    else {
        $lines
    }
}

try {
    if ($Help) {
        Show-Usage
        exit 0
    }

    $selectedModules = Resolve-SelectedModules
    Initialize-MirrorConfiguration
    if ($Docker) {
        Export-LinuxDockerfile -Modules $selectedModules
    }
    else {
        Invoke-NativeSetup -Modules $selectedModules
    }
}
catch {
    Write-LogError $_.Exception.Message
    exit 1
}
