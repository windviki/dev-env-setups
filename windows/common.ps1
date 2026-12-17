Set-StrictMode -Version Latest

$script:ManagedStateRoot = Join-Path $HOME ".dev-env-setups"
$script:ManagedPathFile = Join-Path $script:ManagedStateRoot "paths"
$script:ManagedEnvironmentScript = Join-Path $script:ManagedStateRoot "env.ps1"
$script:DownloadRoot = Join-Path $env:TEMP "dev-env-setups"
$script:GitHubMirrorUnavailable = $false

function Write-LogInfo { param([string]$Message) Write-Host "[INFO]  $Message" -ForegroundColor Green }
function Write-LogWarn { param([string]$Message) Write-Host "[WARN]  $Message" -ForegroundColor Yellow }
function Write-LogError { param([string]$Message) Write-Host "[ERROR] $Message" -ForegroundColor Red }
function Write-LogStep { param([string]$Message) Write-Host "[STEP]  $Message" -ForegroundColor Cyan }

function Test-Command {
    param([string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Write-Utf8File {
    param([string]$Path, [string]$Content)
    $parent = Split-Path $Path -Parent
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
}

function Invoke-External {
    param(
        [string]$Command,
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$ArgumentList
    )
    & $Command @ArgumentList
    if ($LASTEXITCODE -ne 0) {
        throw "$Command exited with code $LASTEXITCODE"
    }
}

function Invoke-ExternalCapture {
    param(
        [string]$Command,
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$ArgumentList
    )
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $output = & $Command @ArgumentList 2>&1
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $oldPreference
    }
    if ($exitCode -ne 0) {
        throw "$Command exited with code $exitCode`: $($output | Out-String)"
    }
    return ($output | Out-String).Trim()
}

function Set-UserEnvironmentVariable {
    param([string]$Name, [string]$Value, [switch]$Persist)
    Set-Item -Path "Env:$Name" -Value $Value
    if ($Persist) {
        [System.Environment]::SetEnvironmentVariable($Name, $Value, [System.EnvironmentVariableTarget]::User)
    }
}

function Register-ManagedPath {
    param([string]$Path)
    if (-not (Test-Path $script:ManagedStateRoot)) {
        New-Item -ItemType Directory -Path $script:ManagedStateRoot -Force | Out-Null
    }
    $paths = @()
    if (Test-Path $script:ManagedPathFile) {
        $paths = @([System.IO.File]::ReadAllLines($script:ManagedPathFile))
    }
    if ($paths -notcontains $Path) {
        $paths += $Path
        [System.IO.File]::WriteAllLines($script:ManagedPathFile, [string[]]$paths, [System.Text.UTF8Encoding]::new($false))
    }
}

function Add-UserPath {
    param([string]$Path, [switch]$NoPersist)
    if (-not $NoPersist) {
        Register-ManagedPath -Path $Path
        $userPath = [System.Environment]::GetEnvironmentVariable("Path", [System.EnvironmentVariableTarget]::User)
        $entries = @($userPath -split ";" | Where-Object { $_ })
        if ($entries -notcontains $Path) {
            $newEntries = @($Path) + @($entries)
            [System.Environment]::SetEnvironmentVariable("Path", ($newEntries -join ";"), [System.EnvironmentVariableTarget]::User)
        }
    }
    $processEntries = @($env:Path -split ";" | Where-Object { $_ })
    $newProcessEntries = @($Path) + @($processEntries | Where-Object { $_ -ne $Path })
    $env:Path = $newProcessEntries -join ";"
}

function Enable-ManagedEnvironment {
    if (-not (Test-Path $script:ManagedStateRoot)) {
        New-Item -ItemType Directory -Path $script:ManagedStateRoot -Force | Out-Null
    }
    if (-not (Test-Path $script:ManagedPathFile)) {
        Write-Utf8File -Path $script:ManagedPathFile -Content ""
    }

    $environmentContent = @'
$stateRoot = Join-Path $HOME ".dev-env-setups"
$pathFile = Join-Path $stateRoot "paths"
$managedPaths = @()
if (Test-Path $pathFile) {
    $managedPaths += [System.IO.File]::ReadAllLines($pathFile)
}
foreach ($name in @("JAVA_HOME", "GOROOT", "GOPATH", "GEM_HOME", "GRADLE_USER_HOME", "PHP_INI_SCAN_DIR", "COMPOSER_HOME", "COMPOSER_CACHE_DIR")) {
    $value = [System.Environment]::GetEnvironmentVariable($name, [System.EnvironmentVariableTarget]::User)
    if ($value) { Set-Item -Path "Env:$name" -Value $value }
}
for ($index = $managedPaths.Count - 1; $index -ge 0; $index--) {
    $entry = $managedPaths[$index]
    if ($entry -and (Test-Path $entry)) {
        $newEntries = @($entry) + @($env:Path -split ";" | Where-Object { $_ -and $_ -ne $entry })
        $env:Path = $newEntries -join ";"
    }
}
'@
    Write-Utf8File -Path $script:ManagedEnvironmentScript -Content ($environmentContent + "`n")

    $profilePath = $PROFILE
    $profileParent = Split-Path $profilePath -Parent
    if (-not (Test-Path $profileParent)) {
        New-Item -ItemType Directory -Path $profileParent -Force | Out-Null
    }
    $marker = "# dev-env-setups managed environment"
    $existing = if (Test-Path $profilePath) { [System.IO.File]::ReadAllText($profilePath) } else { "" }
    if ($existing -notlike "*$marker*") {
        $block = "`n$marker`nif (Test-Path `"$script:ManagedEnvironmentScript`") { . `"$script:ManagedEnvironmentScript`" }`n"
        [System.IO.File]::AppendAllText($profilePath, $block, [System.Text.UTF8Encoding]::new($false))
    }
}

function Import-ManagedEnvironment {
    if (Test-Path $script:ManagedEnvironmentScript) {
        . $script:ManagedEnvironmentScript
    }
}

function Get-GitHubUrl {
    param([string]$Url)
    if ($UseCN -and $script:Mirrors.GitHub) {
        return $Url -replace "^https://github.com/", "$($script:Mirrors.GitHub)/https://github.com/" `
            -replace "^https://raw.githubusercontent.com/", "$($script:Mirrors.GitHub)/https://raw.githubusercontent.com/"
    }
    return $Url
}

function Get-File {
    param([string]$Url, [string]$Destination, [int]$Retries = 3)
    $parent = Split-Path $Destination -Parent
    if (-not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $lastError = $null
    for ($attempt = 1; $attempt -le $Retries; $attempt++) {
        try {
            Write-LogInfo "Downloading $Url"
            $oldProgress = $ProgressPreference
            $ProgressPreference = "SilentlyContinue"
            Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Destination -TimeoutSec 900
            return
        }
        catch {
            $lastError = $_
            Write-LogWarn "Download attempt $attempt failed: $($_.Exception.Message)"
            Start-Sleep -Seconds ([Math]::Min(10, $attempt * 2))
        }
        finally {
            $ProgressPreference = $oldProgress
        }
    }
    throw "Failed to download $Url`: $lastError"
}

function Get-GitHubFile {
    param([string]$Url, [string]$Destination)
    $mirroredUrl = Get-GitHubUrl -Url $Url
    if ($mirroredUrl -ne $Url -and -not $script:GitHubMirrorUnavailable) {
        try {
            Get-File -Url $mirroredUrl -Destination $Destination
            return
        }
        catch {
            $script:GitHubMirrorUnavailable = $true
            Write-LogWarn "GitHub mirror download failed; remaining files in this run will use official URLs."
        }
    }
    Get-File -Url $Url -Destination $Destination
}

function Get-ScoopRoot {
    if ($env:SCOOP) { return $env:SCOOP }
    return (Join-Path $HOME "scoop")
}

function Enable-Scoop {
    $root = Get-ScoopRoot
    $shims = Join-Path $root "shims"
    $scoop = Join-Path $shims "scoop.cmd"
    if (-not (Test-Path $scoop -PathType Leaf)) {
        $installer = Join-Path $script:DownloadRoot "install-scoop.ps1"
        Get-File -Url "https://get.scoop.sh" -Destination $installer
        Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process -Force
        & $installer
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $scoop -PathType Leaf)) {
            throw "Scoop installation failed."
        }
    }
    Add-UserPath -Path $shims
}

function Invoke-Scoop {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$ScoopArgs)
    Enable-Scoop
    $command = Join-Path (Get-ScoopRoot) "shims\scoop.cmd"
    Invoke-External -Command $command -ArgumentList $ScoopArgs
}

function Invoke-ScoopCapture {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$ScoopArgs)
    Enable-Scoop
    $command = Join-Path (Get-ScoopRoot) "shims\scoop.cmd"
    return Invoke-ExternalCapture -Command $command -ArgumentList $ScoopArgs
}

function Save-ScoopGitHubDownloads {
    param([string]$Name, [string]$Package)
    if (-not $UseCN -or -not $script:Mirrors.GitHub) {
        return
    }
    try {
        $manifest = (Invoke-ScoopCapture cat $Package) | ConvertFrom-Json
    }
    catch {
        Write-LogWarn "Unable to inspect Scoop manifest for $Name; using its default downloader."
        return
    }
    $architecture = if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq [System.Runtime.InteropServices.Architecture]::Arm64) { "arm64" } else { "64bit" }
    $source = $manifest
    $architectureProperty = $manifest.PSObject.Properties["architecture"]
    if ($null -ne $architectureProperty) {
        $architectureSettings = $manifest.architecture
        if ($null -ne $architectureSettings.PSObject.Properties[$architecture]) {
            $source = $architectureSettings.$architecture
        }
    }
    if (-not $source.url) {
        return
    }
    $cacheDirectory = if ($env:SCOOP_CACHE) { $env:SCOOP_CACHE } else { Join-Path (Get-ScoopRoot) "cache" }
    if (-not (Test-Path $cacheDirectory)) {
        New-Item -ItemType Directory -Path $cacheDirectory -Force | Out-Null
    }
    foreach ($url in @($source.url)) {
        if ($url -notmatch "^https://github\.com/") {
            continue
        }
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($url)
        $sha256 = [System.Security.Cryptography.SHA256]::Create()
        try {
            $hashBytes = $sha256.ComputeHash($bytes)
        }
        finally {
            $sha256.Dispose()
        }
        $hash = ([System.BitConverter]::ToString($hashBytes) -replace "-", "").ToLowerInvariant().Substring(0, 7)
        $extension = [System.IO.Path]::GetExtension($url)
        $cachePath = Join-Path $cacheDirectory "$Name#$($manifest.version)#$hash$extension"
        if (Test-Path $cachePath -PathType Leaf) {
            continue
        }
        Get-GitHubFile -Url $url -Destination $cachePath
    }
}

function Install-ScoopPackage {
    param([string]$Name, [string]$Package = $Name, [int]$Retries = 4)
    Enable-Scoop
    $current = Join-Path (Get-ScoopRoot) "apps\$Name\current"
    if (Test-Path $current) {
        Write-LogInfo "Scoop package already installed: $Name"
        return
    }

    $lastError = $null
    for ($attempt = 1; $attempt -le $Retries; $attempt++) {
        try {
            Save-ScoopGitHubDownloads -Name $Name -Package $Package
            Invoke-Scoop install $Package
            if (Test-Path $current) {
                return
            }
            $lastError = "Scoop returned without installing $Name"
        }
        catch {
            $lastError = $_.Exception.Message
        }
        Write-LogWarn "Scoop package $Name attempt $attempt failed: $lastError"
        Start-Sleep -Seconds ([Math]::Min(10, $attempt * 2))
    }
    throw "Scoop failed to install $Name after $Retries attempts: $lastError"
}

function Enable-ScoopBucket {
    param([string]$Name, [string]$Url = "")
    Enable-Scoop
    if (-not (Test-Path (Join-Path (Get-ScoopRoot) "buckets\$Name"))) {
        if ($Url) {
            Invoke-Scoop bucket add $Name $Url
        }
        else {
            Invoke-Scoop bucket add $Name
        }
    }
}

function Enable-MinGW {
    $candidates = @(
        (Join-Path (Get-ScoopRoot) "apps\mingw\current\bin"),
        "C:\msys64\ucrt64\bin",
        "C:\msys64\mingw64\bin"
    )
    foreach ($candidate in $candidates) {
        if ((Test-Path (Join-Path $candidate "gcc.exe")) -and (Test-Path (Join-Path $candidate "mingw32-make.exe"))) {
            Add-UserPath -Path $candidate
            return $candidate
        }
    }
    Install-ScoopPackage -Name "mingw"
    $mingwBin = Join-Path (Get-ScoopRoot) "apps\mingw\current\bin"
    Add-UserPath -Path $mingwBin
    if (-not (Test-Path (Join-Path $mingwBin "gcc.exe"))) {
        throw "MinGW installation did not provide gcc.exe"
    }
    return $mingwBin
}

function Test-Administrator {
    return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Install-WingetPackage {
    param([string]$Id, [string]$Override = "")
    if (-not (Test-Command "winget.exe")) {
        throw "winget is required to install $Id"
    }
    $arguments = @("install", "--id", $Id, "--exact", "--silent", "--accept-package-agreements", "--accept-source-agreements", "--disable-interactivity")
    if ($Override) {
        $arguments += @("--override", $Override)
    }
    Invoke-External -Command "winget.exe" -ArgumentList $arguments
}
