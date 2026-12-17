[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$script:Pass = 0
$script:Fail = 0
$script:TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) "dev-env-native-$([guid]::NewGuid().ToString('N'))"
$script:PowerShell = Join-Path $PSHOME "powershell.exe"

function Invoke-Check {
    param([string]$Name, [scriptblock]$Check)
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $output = & $Check 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw $output }
        $script:Pass++
        Write-Host "  PASS: $Name" -ForegroundColor Green
        if ($output.Trim()) { Write-Host ($output.Trim()) -ForegroundColor DarkGray }
    }
    catch {
        $script:Fail++
        Write-Host "  FAIL: $Name" -ForegroundColor Red
        Write-Host "        $($_.Exception.Message)" -ForegroundColor Red
    }
    finally {
        $ErrorActionPreference = $oldPreference
    }
}

function Invoke-CommandChecked {
    $command = $args[0]
    $commandArguments = @($args | Select-Object -Skip 1)
    & $command @commandArguments
    if ($LASTEXITCODE -ne 0) { throw "$command exited with $LASTEXITCODE" }
}

$managedEnvironment = Join-Path $HOME ".dev-env-setups/env.ps1"
if (Test-Path $managedEnvironment) { . $managedEnvironment }
New-Item -ItemType Directory -Path $script:TempRoot -Force | Out-Null

try {
    Write-Host "=== Windows native integration tests ==="
    Invoke-Check "Base compiler and build tools" {
        Invoke-CommandChecked gcc.exe --version
        Invoke-CommandChecked cmake.exe --version
        Invoke-CommandChecked ninja.exe --version
    }
    Invoke-Check "Docker Linux engine" {
        Invoke-CommandChecked docker.exe version --format "{{.Server.Os}}/{{.Server.Arch}} {{.Server.Version}}"
    }
    Invoke-Check "uv and Python 3.11" {
        Invoke-CommandChecked uv python list --only-installed
        Invoke-CommandChecked uv run --python 3.11 python -c "import sys; assert sys.version_info[:2] == (3, 11); print(sys.version)"
    }
    Invoke-Check "nvm, Node.js and global npm ecosystem" {
        Invoke-CommandChecked nvm.exe current
        Invoke-CommandChecked node.exe -e "if (!process.version.startsWith('v24.')) { throw new Error('Expected Node 24, got ' + process.version) }; console.log(process.version)"
        Invoke-CommandChecked npm.cmd --version
        Invoke-CommandChecked tsc.cmd --version
        Invoke-CommandChecked bun.cmd --version
        Invoke-CommandChecked yarn.cmd --version
        Invoke-CommandChecked pnpm.cmd --version
    }
    Invoke-Check "rustup and Cargo build" {
        Invoke-CommandChecked rustup.exe show active-toolchain
        $project = Join-Path $script:TempRoot "rust-app"
        Invoke-CommandChecked cargo.exe new --bin $project
        Invoke-CommandChecked cargo.exe run --quiet --manifest-path (Join-Path $project "Cargo.toml")
    }
    Invoke-Check "g and Go build" {
        Invoke-CommandChecked "$HOME/.g/bin/g.exe" ls
        $source = Join-Path $script:TempRoot "hello.go"
        $goSource = 'package main' + "`n" + 'import "fmt"' + "`n" + 'func main() { fmt.Println("go-ok") }' + "`n"
        [System.IO.File]::WriteAllText($source, $goSource)
        Invoke-CommandChecked "$HOME/.g/go/bin/go.exe" run $source
    }
    Invoke-Check "Scoop JDK, Maven, Gradle and Java compile" {
        $source = Join-Path $script:TempRoot "Hello.java"
        [System.IO.File]::WriteAllText($source, "public class Hello { public static void main(String[] args) { System.out.println(`"java-ok`"); } }`n")
        Invoke-CommandChecked javac.exe $source
        Invoke-CommandChecked java.exe -cp $script:TempRoot Hello
        Invoke-CommandChecked mvn.cmd --version
        Invoke-CommandChecked gradle.bat --version
    }
    Invoke-Check "code-server and Copilot extension" {
        Invoke-CommandChecked code-server.cmd --version
        $extensions = & code-server.cmd --list-extensions 2>&1 | Out-String
        if ($extensions -notmatch "github\.copilot") { throw "GitHub Copilot extension is missing: $extensions" }
        $extensions
    }
    Invoke-Check "chsrc" { Invoke-CommandChecked chsrc.exe --version }
    Invoke-Check "x-cmd PowerShell integration" {
        & $script:PowerShell -NoLogo -Command "x version"
        if ($LASTEXITCODE -ne 0) { throw "x-cmd integration exited with $LASTEXITCODE" }
    }
    Invoke-Check "Ruby, RubyGems and Bundler" {
        Invoke-CommandChecked ruby.exe -e "puts RUBY_VERSION"
        Invoke-CommandChecked gem.cmd --version
        Invoke-CommandChecked bundle.bat --version
    }
    Invoke-Check "PHP and Composer" {
        Invoke-CommandChecked php.exe -r "echo PHP_VERSION, PHP_EOL;"
        Invoke-CommandChecked composer.cmd --version
    }
    Invoke-Check "hererocks, Lua 5.4 and LuaRocks" {
        Invoke-CommandChecked lua.exe -e "assert(_VERSION == 'Lua 5.4'); print(_VERSION)"
        Invoke-CommandChecked luarocks.bat --version
    }
    Invoke-Check "rig and R" {
        Invoke-CommandChecked rig.exe list
        Invoke-CommandChecked Rscript.exe -e "cat(R.version.string, '\n')"
    }
    Invoke-Check "SQLite query" {
        $result = & sqlite3.exe :memory: "select 'sqlite-ok';" 2>&1 | Out-String
        if ($result -notmatch "sqlite-ok") { throw $result }
        $result
    }
    Invoke-Check "Managed runtime PATH in a fresh PowerShell" {
        $check = '$go = (Get-Command go.exe -ErrorAction Stop).Source; if ($go -notlike "*\.g\go\bin\go.exe") { throw "Unexpected go: $go" }; $java = (Get-Command java.exe -ErrorAction Stop).Source; if ($java -notlike "*temurin-lts-jdk*") { throw "Unexpected java: $java" }; $perl = (Get-Command perl.exe -ErrorAction Stop).Source; if ($perl -notlike "*scoop\apps\perl*") { throw "Unexpected perl: $perl" }; Write-Output $go; Write-Output $java; Write-Output $perl'
        $encodedCheck = [System.Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($check))
        $freshOutput = & $script:PowerShell -NoLogo -EncodedCommand $encodedCheck 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw $freshOutput }
        $freshOutput
    }
    Invoke-Check "Scoop Strawberry Perl and cpanm" {
        Invoke-CommandChecked scoop.cmd list perl
        Invoke-CommandChecked perl.exe -Mstrict -e "print qq(perl-ok`n)"
        Invoke-CommandChecked cpanm.bat --version
    }
}
finally {
    if (Test-Path $script:TempRoot) {
        Remove-Item -Path $script:TempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "=== Results: $script:Pass passed, $script:Fail failed ==="
if ($script:Fail -gt 0) { exit 1 }
