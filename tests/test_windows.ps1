[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$script:Pass = 0
$script:Fail = 0
$script:ProjectRoot = Split-Path $PSScriptRoot -Parent
$script:Setup = Join-Path $script:ProjectRoot "setup.ps1"
$script:PowerShell = Join-Path $PSHOME "powershell.exe"
$script:TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) "dev-env-setups-tests-$([guid]::NewGuid().ToString('N'))"

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

function Assert-Match {
    param([string]$Text, [string]$Pattern)
    if ($Text -notmatch $Pattern) {
        throw "Expected pattern '$Pattern'. Output: $Text"
    }
}

function Invoke-Setup {
    param([string[]]$Arguments)
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $output = & $script:PowerShell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $script:Setup @Arguments 2>&1 | Out-String
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $oldPreference
    }
    return @{ Output = $output; ExitCode = $exitCode }
}

function Invoke-Test {
    param([string]$Name, [scriptblock]$Test)
    try {
        & $Test
        $script:Pass++
        Write-Host "  PASS: $Name" -ForegroundColor Green
    }
    catch {
        $script:Fail++
        Write-Host "  FAIL: $Name" -ForegroundColor Red
        Write-Host "        $($_.Exception.Message)" -ForegroundColor Red
    }
}

New-Item -ItemType Directory -Path $script:TempRoot -Force | Out-Null
try {
    Write-Host "=== Windows unit tests ==="
    Invoke-Test "PowerShell syntax" {
        $files = @("setup.ps1", "windows/common.ps1", "windows/mirrors.ps1", "windows/modules.ps1", "tests/test_windows.ps1", "tests/test_windows_native.ps1", "tests/test_windows_docker.ps1")
        foreach ($file in $files) {
            $tokens = $null
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:ProjectRoot $file), [ref]$tokens, [ref]$errors)
            Assert-True ($errors.Count -eq 0) "$file`: $($errors | Out-String)"
        }
    }
    Invoke-Test "Help and all modules" {
        $result = Invoke-Setup -Arguments @("-Help")
        Assert-True ($result.ExitCode -eq 0) $result.Output
        Assert-Match $result.Output "Windows native and Linux Docker"
        foreach ($module in @("base", "uv", "nvm", "rustup", "gvm", "sdkman", "rbenv", "phpbrew", "luaenv", "rig", "sqlite3", "perl")) {
            Assert-Match $result.Output $module
        }
    }
    Invoke-Test "Dry run and module mapping" {
        $result = Invoke-Setup -Arguments @("-DryRun", "-CN", "-Only", "uv,nvm,gvm")
        Assert-True ($result.ExitCode -eq 0) $result.Output
        Assert-Match $result.Output "Install-Uv"
        Assert-Match $result.Output "Install-Nvm"
        Assert-Match $result.Output "Install-Go"
    }
    Invoke-Test "Skip modules" {
        $result = Invoke-Setup -Arguments @("-DryRun", "-Only", "uv,nvm,rustup", "-Skip", "nvm")
        Assert-True ($result.ExitCode -eq 0) $result.Output
        Assert-Match $result.Output "Modules: uv, rustup"
        if ($result.Output -match "Would execute Install-Nvm") { throw "Skipped nvm module was selected" }
    }
    Invoke-Test "Invalid module fails" {
        $result = Invoke-Setup -Arguments @("-DryRun", "-Only", "does-not-exist")
        Assert-True ($result.ExitCode -ne 0) "Invalid module returned success"
        Assert-Match $result.Output "Unknown module"
    }
    Invoke-Test "Dockerfile generation and mirror override" {
        $output = Join-Path $script:TempRoot "Dockerfile"
        $result = Invoke-Setup -Arguments @("-CN", "-Docker", "-Only", "uv,nvm", "-BaseImage", "debian:12", "-CNNpmRegistry", "https://npm.example.test", "-Output", $output)
        Assert-True ($result.ExitCode -eq 0) $result.Output
        $bytes = [System.IO.File]::ReadAllBytes($output)
        Assert-True (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)) "Dockerfile has a UTF-8 BOM"
        $content = [System.IO.File]::ReadAllText($output)
        Assert-Match $content "FROM debian:12"
        Assert-Match $content "Modules: uv nvm"
        Assert-Match $content "MIRROR_NPM_REGISTRY=https://npm.example.test"
        Assert-Match $content "NVM_DIR=/root/.nvm"
        Assert-Match $content "USER devuser"
    }
    Invoke-Test "Direct GitHub mode and strict Docker build" {
        $output = Join-Path $script:TempRoot "Dockerfile.direct"
        $result = Invoke-Setup -Arguments @("-CN", "-CNGitHubProxy", "direct", "-Docker", "-Only", "uv", "-Output", $output)
        Assert-True ($result.ExitCode -eq 0) $result.Output
        $content = [System.IO.File]::ReadAllText($output)
        Assert-Match $content "MIRROR_FOR_GITHUB=\s*\\"
        Assert-Match $content "RUN bash setup.sh --strict"
        if ($content -match "ghfast\.top") { throw "Direct mode retained the default GitHub proxy" }
    }
    Invoke-Test "Cargo mirror update is idempotent" {
        . (Join-Path $script:ProjectRoot "windows/common.ps1")
        . (Join-Path $script:ProjectRoot "windows/mirrors.ps1")
        $script:Mirrors = @{ CargoRegistry = "rsproxy" }
        $configPath = Join-Path $script:TempRoot "cargo/config.toml"
        Set-CargoMirror -ConfigPath $configPath
        Set-CargoMirror -ConfigPath $configPath
        $content = [System.IO.File]::ReadAllText($configPath)
        Assert-True ([regex]::Matches($content, "dev-env-setups cargo mirror BEGIN").Count -eq 1) "Cargo mirror block was duplicated"
    }
}
finally {
    if (Test-Path $script:TempRoot) {
        Remove-Item -Path $script:TempRoot -Recurse -Force
    }
}

Write-Host "=== Results: $script:Pass passed, $script:Fail failed ==="
if ($script:Fail -gt 0) { exit 1 }
