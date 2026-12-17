Set-StrictMode -Version Latest

$script:AllModules = @(
    "base", "docker", "uv", "nvm", "rustup", "gvm", "sdkman", "code-server",
    "chsrc", "xcmd", "rbenv", "phpbrew", "luaenv", "rig", "sqlite3", "perl"
)

$script:ModuleFunctions = @{
    base = "Base"
    docker = "DockerDesktop"
    uv = "Uv"
    nvm = "Nvm"
    rustup = "Rustup"
    gvm = "Go"
    sdkman = "Java"
    "code-server" = "CodeServer"
    chsrc = "Chsrc"
    xcmd = "XCmd"
    rbenv = "Ruby"
    phpbrew = "Php"
    luaenv = "Lua"
    rig = "R"
    sqlite3 = "SQLite"
    perl = "Perl"
}

$script:GoVersion = "1.24.13"
$script:NodeLTSMajor = "24"
$script:GManagerVersion = "1.8.0"
$script:CodeServerVersion = if ($env:CODE_SERVER_VERSION) { $env:CODE_SERVER_VERSION } else { "4.151.0" }

function Install-Base {
    Enable-Scoop
    if (-not (Test-Command "git.exe")) {
        Install-ScoopPackage -Name "git"
    }
    $packages = @("7zip", "wget", "zip", "unzip", "make", "cmake", "ninja")
    foreach ($package in $packages) {
        Install-ScoopPackage -Name $package
    }
    $mingwBin = Enable-MinGW
    Invoke-External -Command (Join-Path $mingwBin "gcc.exe") -ArgumentList @("--version")
    Invoke-External -Command "cmake.exe" -ArgumentList @("--version")
    Invoke-External -Command "ninja.exe" -ArgumentList @("--version")
    Write-LogInfo "Git, archive tools, CMake, Ninja, Make and MinGW are ready."
}

function Install-DockerDesktop {
    $desktop = Join-Path $env:ProgramFiles "Docker\Docker\Docker Desktop.exe"
    $dockerBin = Join-Path $env:ProgramFiles "Docker\Docker\resources\bin"
    if (-not (Test-Path $desktop -PathType Leaf)) {
        Install-WingetPackage -Id "Docker.DockerDesktop"
    }
    if (-not (Test-Path $desktop -PathType Leaf)) {
        throw "Docker Desktop installation did not create $desktop"
    }
    Add-UserPath -Path $dockerBin
    if (-not (Test-Command "wsl.exe")) {
        throw "WSL is required for Docker Desktop Linux containers."
    }
    Invoke-External -Command "docker.exe" -ArgumentList @("--version")
    Write-LogInfo "Docker Desktop is installed. Start it before running docker build."
}

function Install-Uv {
    $localBin = Join-Path $HOME ".local\bin"
    if (-not (Test-Command "uv")) {
        $installer = Join-Path $script:DownloadRoot "install-uv.ps1"
        Get-File -Url "https://astral.sh/uv/install.ps1" -Destination $installer
        & $installer
        if ($LASTEXITCODE -ne 0) {
            throw "uv installer failed with exit code $LASTEXITCODE"
        }
    }
    Add-UserPath -Path $localBin
    Set-UserEnvironmentVariable -Name "UV_PYTHON_BIN_DIR" -Value $localBin -Persist
    try {
        Invoke-External -Command "uv" -ArgumentList @("python", "install", "3.11", "--default")
    }
    catch {
        if (-not $UseCN) { throw }
        Write-LogWarn "uv Python mirror failed; retrying through the official release URL."
        $pythonMirror = $env:UV_PYTHON_INSTALL_MIRROR
        $installerMirror = $env:UV_INSTALLER_GHE_BASE_URL
        Remove-Item Env:UV_PYTHON_INSTALL_MIRROR -ErrorAction SilentlyContinue
        Remove-Item Env:UV_INSTALLER_GHE_BASE_URL -ErrorAction SilentlyContinue
        try {
            Invoke-External -Command "uv" -ArgumentList @("python", "install", "3.11", "--default")
        }
        finally {
            if ($null -ne $pythonMirror) { $env:UV_PYTHON_INSTALL_MIRROR = $pythonMirror }
            if ($null -ne $installerMirror) { $env:UV_INSTALLER_GHE_BASE_URL = $installerMirror }
        }
    }
    Invoke-External -Command "uv" -ArgumentList @("run", "--python", "3.11", "python", "-c", "import sys; print(sys.version)")
}

function Use-InstalledNodeLts {
    $installed = Invoke-ExternalCapture -Command "nvm.exe" -ArgumentList @("list")
    $versions = @([regex]::Matches($installed, "$script:NodeLTSMajor\.\d+\.\d+") | ForEach-Object { $_.Value } | Sort-Object { [version]$_ } -Descending -Unique)
    if ($versions.Count -eq 0) {
        throw "nvm did not install a Node.js $script:NodeLTSMajor runtime."
    }
    Invoke-External -Command "nvm.exe" -ArgumentList @("use", $versions[0])
    if ($env:NVM_SYMLINK) {
        $env:Path = "$($env:NVM_SYMLINK);$env:Path"
    }
}

function Install-Nvm {
    if (-not (Test-Command "nvm.exe")) {
        Install-WingetPackage -Id "CoreyButler.NVMforWindows"
        $nvmHome = [System.Environment]::GetEnvironmentVariable("NVM_HOME", [System.EnvironmentVariableTarget]::User)
        if (-not $nvmHome) {
            $nvmHome = [System.Environment]::GetEnvironmentVariable("NVM_HOME", [System.EnvironmentVariableTarget]::Machine)
        }
        if (-not $nvmHome) {
            $nvmHome = Join-Path $env:LOCALAPPDATA "nvm"
        }
        $env:NVM_HOME = $nvmHome
        Add-UserPath -Path $nvmHome
    }
    if (-not $env:NVM_SYMLINK) {
        $nvmSymlink = [System.Environment]::GetEnvironmentVariable("NVM_SYMLINK", [System.EnvironmentVariableTarget]::User)
        if (-not $nvmSymlink) {
            $nvmSymlink = [System.Environment]::GetEnvironmentVariable("NVM_SYMLINK", [System.EnvironmentVariableTarget]::Machine)
        }
        if ($nvmSymlink) { $env:NVM_SYMLINK = $nvmSymlink }
    }
    if ($env:NVM_SYMLINK) {
        Add-UserPath -Path $env:NVM_SYMLINK
    }
    if ($UseCN) {
        Invoke-External -Command "nvm.exe" -ArgumentList @("node_mirror", $script:Mirrors.Node)
    }
    Invoke-External -Command "nvm.exe" -ArgumentList @("install", $script:NodeLTSMajor)
    Use-InstalledNodeLts
    if ($env:NVM_SYMLINK) {
        $env:Path = "$($env:NVM_SYMLINK);$env:Path"
    }
    if ($UseCN) {
        Invoke-External -Command "npm.cmd" -ArgumentList @("config", "set", "registry", $script:Mirrors.NpmRegistry)
    }
    Invoke-External -Command "npm.cmd" -ArgumentList @("install", "--global", "typescript", "bun", "yarn", "pnpm@latest-11")
    Invoke-External -Command "node.exe" -ArgumentList @("--version")
}

function Install-Rustup {
    $cargoBin = Join-Path $HOME ".cargo\bin"
    if (-not (Test-Command "rustup.exe")) {
        $architecture = if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq [System.Runtime.InteropServices.Architecture]::Arm64) { "aarch64" } else { "x86_64" }
        $installer = Join-Path $script:DownloadRoot "rustup-init.exe"
        Get-File -Url "https://win.rustup.rs/$architecture" -Destination $installer
        Invoke-External -Command $installer -ArgumentList @("-y", "--no-modify-path", "--profile", "minimal", "--default-toolchain", "stable")
    }
    Add-UserPath -Path $cargoBin
    $env:RUSTUP_NO_SELF_UPDATE = "1"
    Invoke-External -Command "rustup.exe" -ArgumentList @("set", "auto-self-update", "disable")
    Invoke-External -Command "rustup.exe" -ArgumentList @("toolchain", "install", "stable", "--profile", "minimal")
    Invoke-External -Command "rustup.exe" -ArgumentList @("default", "stable")
    if ($UseCN) {
        Set-CargoMirror
    }
    Invoke-External -Command "cargo.exe" -ArgumentList @("--version")
    Invoke-External -Command "rustc.exe" -ArgumentList @("--version")
}

function Install-Go {
    $gHome = Join-Path $HOME ".g"
    $gBin = Join-Path $gHome "bin"
    $gExecutable = Join-Path $gBin "g.exe"
    if (-not (Test-Path $gExecutable -PathType Leaf)) {
        $assetName = "g{0}.windows-amd64.zip" -f $script:GManagerVersion
        $archive = Join-Path $script:DownloadRoot $assetName
        $url = "https://github.com/voidint/g/releases/download/v$script:GManagerVersion/$assetName"
        Get-GitHubFile -Url $url -Destination $archive
        if (-not (Test-Path $gBin)) {
            New-Item -ItemType Directory -Path $gBin -Force | Out-Null
        }
        Expand-Archive -Path $archive -DestinationPath $gBin -Force
    }
    $goRoot = Join-Path $gHome "go"
    $goPath = if ($env:GOPATH) { $env:GOPATH } else { Join-Path $HOME "go" }
    Set-UserEnvironmentVariable -Name "GOROOT" -Value $goRoot -Persist
    Set-UserEnvironmentVariable -Name "GOPATH" -Value $goPath -Persist
    Add-UserPath -Path $gBin
    Add-UserPath -Path (Join-Path $goRoot "bin")
    Add-UserPath -Path (Join-Path $goPath "bin")
    try {
        Invoke-External -Command $gExecutable -ArgumentList @("install", $script:GoVersion)
    }
    catch {
        Write-LogWarn "Go binary mirror failed; retrying through the official Go download service."
        Set-UserEnvironmentVariable -Name "G_MIRROR" -Value "official|https://go.dev/dl/" -Persist
        Invoke-External -Command $gExecutable -ArgumentList @("install", $script:GoVersion)
    }
    Invoke-External -Command $gExecutable -ArgumentList @("use", $script:GoVersion)
    Import-ManagedEnvironment
    Invoke-External -Command (Join-Path $goRoot "bin\go.exe") -ArgumentList @("env", "-w", "GO111MODULE=on", "GOPROXY=$($script:Mirrors.GoProxy)")
    Invoke-External -Command (Join-Path $goRoot "bin\go.exe") -ArgumentList @("version")
}

function Install-Java {
    Enable-ScoopBucket -Name "java"
    Install-ScoopPackage -Name "temurin-lts-jdk" -Package "java/temurin-lts-jdk"
    Invoke-Scoop reset temurin-lts-jdk
    Install-ScoopPackage -Name "maven"
    Install-ScoopPackage -Name "gradle"
    $javaHome = Join-Path (Get-ScoopRoot) "apps\temurin-lts-jdk\current"
    $mavenBin = Join-Path (Get-ScoopRoot) "apps\maven\current\bin"
    $gradleBin = Join-Path (Get-ScoopRoot) "apps\gradle\current\bin"
    Set-UserEnvironmentVariable -Name "JAVA_HOME" -Value $javaHome -Persist
    Add-UserPath -Path $mavenBin
    Add-UserPath -Path $gradleBin
    Add-UserPath -Path (Join-Path $javaHome "bin")
    Import-ManagedEnvironment
    Invoke-External -Command (Join-Path $javaHome "bin\java.exe") -ArgumentList @("-version")
    Invoke-External -Command "mvn.cmd" -ArgumentList @("--version")
    Invoke-External -Command "gradle.bat" -ArgumentList @("--version")
}

function Enable-CodeServerBuildTools {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
    $buildTools = @()
    if (Test-Path $vswhere) {
        $buildTools = @(& $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
    }
    if ($buildTools.Count -eq 0) {
        $override = "--quiet --wait --norestart --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.VC.Runtimes.x86.x64.Spectre"
        Install-WingetPackage -Id "Microsoft.VisualStudio.2022.BuildTools" -Override $override
    }
    elseif (-not (& $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Runtimes.x86.x64.Spectre -property installationPath)) {
        $setup = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\setup.exe"
        $argumentLine = "modify --installPath `"$($buildTools[0])`" --add Microsoft.VisualStudio.Component.VC.Runtimes.x86.x64.Spectre --quiet --norestart"
        $process = Start-Process -FilePath $setup -Verb RunAs -ArgumentList $argumentLine -Wait -PassThru
        if ($process.ExitCode -ne 0) {
            throw "Visual Studio Spectre component installation failed with exit code $($process.ExitCode)"
        }
    }
    if (-not (Test-Path $vswhere) -or -not (& $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Runtimes.x86.x64.Spectre -property installationPath)) {
        throw "Visual Studio C++ Spectre libraries are required for code-server."
    }
}

function Install-CodeServer {
    Enable-CodeServerBuildTools
    if (Test-Command "nvm.exe") {
        Use-InstalledNodeLts
    }
    if (-not (Test-Command "npm.cmd")) {
        throw "code-server requires the nvm module and npm."
    }
    Invoke-External -Command "npm.cmd" -ArgumentList @("install", "--global", "code-server@$script:CodeServerVersion", "--registry=https://registry.npmjs.org", "--allow-scripts=code-server,argon2")
    Use-InstalledNodeLts
    $env:EXTENSIONS_GALLERY = '{"serviceUrl": "https://marketplace.visualstudio.com/_apis/public/gallery", "itemUrl": "https://marketplace.visualstudio.com/items"}'
    Invoke-External -Command "code-server.cmd" -ArgumentList @("--install-extension", "github.copilot", "--force")
    Invoke-External -Command "code-server.cmd" -ArgumentList @("--version")
}

function Install-Chsrc {
    Install-ScoopPackage -Name "chsrc"
    Import-ManagedEnvironment
    Invoke-External -Command "chsrc.exe" -ArgumentList @("--version")
}

function Install-XCmd {
    Write-LogInfo "Installing x-cmd and its PowerShell/Git Bash integration"
    $oldProgress = $ProgressPreference
    $oldErrorPreference = $ErrorActionPreference
    $installerError = $null
    try {
        $ProgressPreference = "SilentlyContinue"
        $ErrorActionPreference = "Continue"
        $response = Invoke-WebRequest -UseBasicParsing -Uri "https://get.x-cmd.com/x-cmd.ps1" -TimeoutSec 900 -ErrorAction Stop
        $content = [System.Text.Encoding]::UTF8.GetString($response.RawContentStream.ToArray())
        try {
            Invoke-Expression $content
        }
        catch {
            $installerError = $_
        }
    }
    finally {
        $ProgressPreference = $oldProgress
        $ErrorActionPreference = $oldErrorPreference
    }
    if (-not (Test-Path (Join-Path $HOME ".x-cmd.root")) -or -not (Test-Path (Join-Path $HOME ".x-cmd.root\local\data\pwsh\_index.ps1"))) {
        throw "x-cmd installation or PowerShell integration is incomplete: $installerError"
    }
}

function Install-Ruby {
    Enable-ScoopBucket -Name "versions"
    Install-ScoopPackage -Name "ruby"
    $rubyHome = Join-Path (Get-ScoopRoot) "apps\ruby\current"
    $env:GEM_HOME = Join-Path $rubyHome "gems"
    Add-UserPath -Path (Join-Path $rubyHome "bin")
    Add-UserPath -Path (Join-Path $rubyHome "gems\bin")
    Import-ManagedEnvironment
    if ($UseCN) {
        $sources = Invoke-ExternalCapture -Command "gem.cmd" -ArgumentList @("sources", "--list")
        if ($sources -notlike "*$($script:Mirrors.RubyGems)*") {
            try {
                Invoke-External -Command "gem.cmd" -ArgumentList @("sources", "--add", $script:Mirrors.RubyGems)
                if ($sources -like "*https://rubygems.org/*") {
                    Invoke-External -Command "gem.cmd" -ArgumentList @("sources", "--remove", "https://rubygems.org/")
                }
            }
            catch {
                Write-LogWarn "RubyGems mirror is unavailable; keeping the official gem source."
            }
        }
    }
    Invoke-External -Command "gem.cmd" -ArgumentList @("install", "bundler", "--no-document")
    Invoke-External -Command "ruby.exe" -ArgumentList @("--version")
    Invoke-External -Command "bundle.bat" -ArgumentList @("--version")
}

function Install-Php {
    Install-ScoopPackage -Name "php"
    Invoke-Scoop reset php
    Install-ScoopPackage -Name "composer"
    Import-ManagedEnvironment
    if ($UseCN) {
        Invoke-External -Command "composer.cmd" -ArgumentList @("config", "--global", "repos.packagist", "composer", "https://mirrors.aliyun.com/composer/")
    }
    Invoke-External -Command "php.exe" -ArgumentList @("--version")
    Invoke-External -Command "composer.cmd" -ArgumentList @("--version")
}

function Install-Lua {
    if (-not (Test-Command "uv")) {
        throw "hererocks requires the uv module."
    }
    $localBin = Join-Path $HOME ".local\bin"
    Add-UserPath -Path $localBin
    if (-not (Test-Command "hererocks")) {
        Invoke-External -Command "uv" -ArgumentList @("tool", "install", "hererocks")
        Add-UserPath -Path $localBin
    }
    $luaRoot = Join-Path $script:ManagedStateRoot "lua"
    $versionRoot = Join-Path $luaRoot "5.4"
    $currentRoot = Join-Path $luaRoot "current"
    if (-not (Test-Path (Join-Path $versionRoot "bin\lua.exe")) -or -not (Test-Path (Join-Path $versionRoot "luarocks\luarocks.bat"))) {
        Enable-MinGW
        try {
            Invoke-External -Command "hererocks" -ArgumentList @($versionRoot, "--lua", "5.4", "--luarocks", "latest", "--target", "mingw")
        }
        catch {
            if (-not (Test-Path (Join-Path $versionRoot "bin\lua.exe")) -or -not (Test-Path (Join-Path $versionRoot "luarocks\luarocks.bat"))) {
                throw
            }
            Write-LogWarn "hererocks returned nonzero after installing its files; completing the Windows launchers."
        }
    }
    $luaBin = Join-Path $versionRoot "bin"
    foreach ($launcher in @("luarocks.bat", "luarocks-admin.bat")) {
        $source = Join-Path $versionRoot "luarocks\$launcher"
        if (Test-Path $source) {
            Copy-Item -Path $source -Destination (Join-Path $luaBin $launcher) -Force
        }
    }
    if (-not (Test-Path (Join-Path $luaBin "luarocks.bat"))) {
        throw "hererocks did not install the LuaRocks launcher."
    }
    if (-not (Test-Path $currentRoot)) {
        New-Item -ItemType Junction -Path $currentRoot -Target $versionRoot | Out-Null
    }
    $activeRoot = if (Test-Path (Join-Path $currentRoot "bin\lua.exe")) { $currentRoot } else { $versionRoot }
    Add-UserPath -Path (Join-Path $activeRoot "bin")
    Import-ManagedEnvironment
    Invoke-External -Command (Join-Path $activeRoot "bin\lua.exe") -ArgumentList @("-v")
    Invoke-External -Command (Join-Path $activeRoot "bin\luarocks.bat") -ArgumentList @("--version")
}

function Install-R {
    $localBin = Join-Path $HOME ".local\bin"
    if (-not (Test-Path (Join-Path $localBin "rig.exe")) -and -not (Test-Command "rig.exe")) {
        $installer = Join-Path $script:DownloadRoot "install-rig.ps1"
        Get-File -Url "https://r-lib.github.io/rig/install.ps1" -Destination $installer
        & $installer
    }
    Add-UserPath -Path $localBin
    $rig = (Get-Command rig.exe -ErrorAction Stop).Source
    Invoke-External -Command $rig -ArgumentList @("system", "user-mode")
    Invoke-External -Command $rig -ArgumentList @("add", "release")
    Invoke-External -Command $rig -ArgumentList @("default", "release")
    Invoke-External -Command $rig -ArgumentList @("system", "make-links")
    Import-ManagedEnvironment
    if (-not (Test-Command "Rscript.exe")) {
        $searchRoots = @((Join-Path $HOME "R"), (Join-Path $HOME ".rig"), (Join-Path $env:LOCALAPPDATA "Rig"))
        $rscript = $null
        foreach ($root in $searchRoots) {
            if (Test-Path $root) {
                $rscript = Get-ChildItem -Path $root -Filter "Rscript.exe" -Recurse -File -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
                if ($rscript) { break }
            }
        }
        if (-not $rscript) {
            throw "rig installed R but Rscript.exe was not found."
        }
        Add-UserPath -Path $rscript.DirectoryName
        Import-ManagedEnvironment
    }
    Invoke-External -Command "Rscript.exe" -ArgumentList @("--version")
}

function Install-SQLite {
    Install-ScoopPackage -Name "sqlite"
    Import-ManagedEnvironment
    Invoke-External -Command "sqlite3.exe" -ArgumentList @(":memory:", "select sqlite_version();")
}

function Install-Perl {
    Install-ScoopPackage -Name "perl"
    Invoke-Scoop reset perl
    $perlHome = Join-Path (Get-ScoopRoot) "apps\perl\current"
    $perlBin = Join-Path $perlHome "perl\bin"
    $cBin = Join-Path $perlHome "c\bin"
    $siteBin = Join-Path $perlHome "perl\site\bin"
    Add-UserPath -Path $cBin
    Add-UserPath -Path $perlBin
    if (Test-Path $siteBin) {
        Add-UserPath -Path $siteBin
    }
    Import-ManagedEnvironment
    $env:PERL_MM_USE_DEFAULT = "1"
    $env:PERL_MB_USE_DEFAULT = "1"
    if (-not (Test-Command "cpanm.bat")) {
        $cpan = Join-Path $perlBin "cpan.bat"
        if (Test-Path $cpan) {
            Invoke-External -Command $cpan -ArgumentList @("App::cpanminus")
        }
        else {
            Invoke-External -Command (Join-Path $perlBin "perl.exe") -ArgumentList @((Join-Path $perlBin "cpan"), "App::cpanminus")
        }
        Import-ManagedEnvironment
    }
    Invoke-External -Command (Join-Path $perlBin "perl.exe") -ArgumentList @("-e", "print `$^V")
    Invoke-External -Command "cpanm.bat" -ArgumentList @("--version")
}
