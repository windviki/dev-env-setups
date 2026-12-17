[CmdletBinding()]
param(
    [string]$ImageName = "dev-env-windows-test:$(Get-Date -Format yyyyMMddHHmmss)",
    [string]$Modules = "base,docker,uv,nvm,rustup,gvm,sdkman,code-server,chsrc,xcmd,rbenv,phpbrew,luaenv,rig,sqlite3,perl",
    [string]$GitHubProxy = "direct"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$projectRoot = Split-Path $PSScriptRoot -Parent
$logDirectory = Join-Path $projectRoot "logs"
$dockerfile = Join-Path $logDirectory "Dockerfile.windows-generated"
New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null

& (Join-Path $projectRoot "setup.ps1") -CN -CNGitHubProxy $GitHubProxy -Docker -Only $Modules -Output $dockerfile
if ($LASTEXITCODE -ne 0) { throw "Dockerfile generation failed" }

& docker.exe build --progress=plain -t $ImageName -f $dockerfile $projectRoot
if ($LASTEXITCODE -ne 0) { throw "Docker image build failed" }

& docker.exe run --rm -v "${PSScriptRoot}:/tests:ro" $ImageName bash /tests/verify_linux.sh
if ($LASTEXITCODE -ne 0) { throw "Container verification failed" }

Write-Host "Docker integration test passed: $ImageName" -ForegroundColor Green
