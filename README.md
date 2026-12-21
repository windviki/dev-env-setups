# dev-env-setups

One-command Linux, macOS, and Windows native development environment setup, designed to be China-mainland friendly with automatic mirror configuration and a common Linux Docker development image.

[中文文档](README.zh-CN.md)

## Features

- **One command** installs 16 development modules across Linux, macOS, and Windows: Python, Node.js, Rust, Go, Java, Ruby, PHP, Lua, R, SQLite, Perl, Docker, code-server, and more.
- **China mirror support** (`--cn`) with automatic fallback for GitHub proxies and mirrors for APT/Homebrew, PyPI, npm, Rust, Go, RubyGems, Composer, CRAN, and CPAN.
- **macOS native support**: auto-detects Apple Silicon / Intel, installs Homebrew via China mirrors on fresh Macs, upgrades or safely skips existing tools, and installs **Colima** (MIT open-source non-commercial Docker runtime with Apple Virtualization `vz` + VirtioFS + Rosetta 2) coexisting cleanly with OrbStack via `docker context`.
- **Local install mode** or **Dockerfile generation mode** (`--docker`).
- **Flexible module selection** with `--only` / `--skip`.
- **Proxy speed detection** helper (`lib/proxy-test.sh`).

## Quick Start

```bash
# Install everything (international network)
./setup.sh

# Install everything (China mainland network, automatic mirrors)
./setup.sh --cn

# Install only Python + Node.js
./setup.sh --cn --only uv,nvm

# Install everything except Docker
./setup.sh --skip docker

# Generate a Dockerfile instead of installing locally
./setup.sh --cn --docker > Dockerfile
docker build -t dev-env:latest .
```

## macOS Native Support

macOS reuses the unified `./setup.sh` entry point, automatically detects Darwin, and dispatches to native implementations under `macos/` while preserving all 16 module IDs. `--docker` continues generating the same Linux Dockerfile.

```bash
# Install all macOS native modules (China mirrors, auto-installs Homebrew on fresh Macs, upgrades or skips existing tools)
./setup.sh --cn

# Strict mode (fail fast on exit status if any module fails verification)
./setup.sh --cn --strict

# Install core runtimes and non-commercial Docker (Colima)
./setup.sh --cn --only base,docker,uv,nvm,rustup,gvm,sdkman

# Preview macOS native actions
./setup.sh --dry-run --cn
```

Reopen your terminal (or run `source ~/.dev-env-setups/env.sh`) after installation. `~/.dev-env-setups/env.sh` is hooked idempotently into `~/.zprofile`, `~/.zshrc`, `~/.bash_profile`, and `~/.bashrc` so managed version managers always take precedence over `/usr/bin` and raw Homebrew binaries even after macOS `path_helper` runs.

| Module ID | macOS native implementation |
|-----------|-----------------------------|
| `base` | Xcode CLT check, Homebrew bootstrap via China mirrors on fresh Macs, core build/CLI tools, mirror config |
| `docker` | **Colima** (MIT open-source non-commercial, Apple `vz` + VirtioFS + Rosetta 2) + Docker CLI / Compose / Buildx; preserves existing OrbStack via `docker context` |
| `uv` | Homebrew `uv` + managed Python 3.11 / 3.13 + TUNA PyPI mirror |
| `nvm` | `nvm` + Node.js 24 LTS + TypeScript / Bun / Yarn / pnpm + npmmirror |
| `rustup` | `rustup` + `stable` toolchain + Cargo sparse China mirror (preserves existing user mirror config) |
| `gvm` | `gvm` + latest stable Go (Aliyun binary mirror + `goproxy.cn`) |
| `sdkman` | SDKMAN driven via built-in `/bin/zsh` + latest Temurin LTS JDK + Maven + Gradle |
| `code-server` | Bottled Homebrew `code-server` + GitHub Copilot extension |
| `chsrc` | Homebrew `chsrc` (skipped/upgraded if already installed) |
| `xcmd` | `x-cmd` shell toolkit (skipped if already installed) |
| `rbenv` | Homebrew `rbenv` + `ruby-build` + latest stable Ruby + Bundler + TUNA RubyGems mirror |
| `phpbrew` | Bottled latest stable PHP + Composer (Aliyun mirror) + `phpbrew` version manager |
| `luaenv` | `luaenv` + `lua-build` + Lua 5.4.x + LuaRocks |
| `rig` | Homebrew `r-rig` + latest stable R + TUNA CRAN mirror (`rig add release` with passwordless sudo, bottled Homebrew R fallback otherwise) |
| `sqlite3` | Homebrew latest `sqlite` (keg-only path prepended ahead of macOS system SQLite) |
| `perl` | Homebrew latest Perl + `cpanm` (TUNA CPAN mirror) + `plenv` / `perl-build` |

## Windows Native and Linux Docker

Windows has a separate `setup.ps1` and PowerShell module implementation while retaining the Linux module IDs. It requires Windows 10/11, PowerShell 5.1+, Git and winget. Docker mode uses Docker Desktop Linux containers with WSL2.

```powershell
# Install all Windows native modules
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -CN

# Install core language runtimes only
.\setup.ps1 -CN -Only base,uv,nvm,rustup,gvm,sdkman

# Preview, skip modules, and generate the Linux Dockerfile
.\setup.ps1 -DryRun -Only uv,nvm
.\setup.ps1 -CN -Skip docker,code-server
.\setup.ps1 -CN -Docker -BaseImage ubuntu:22.04 -Output Dockerfile
docker build -t dev-env:latest .
```

`-Output` writes UTF-8 without BOM, avoiding the UTF-16 files produced by Windows PowerShell 5.1 redirection. Reopen PowerShell after installation; `~/.dev-env-setups/env.ps1` loads all managed PATH entries.

| Module ID | Windows native implementation |
|-----------|--------------------------------|
| `base` | Scoop, Git, archive tools, MinGW, Make, CMake, Ninja |
| `docker` | Docker Desktop, WSL2, Docker CLI/Compose |
| `uv` | uv + Python 3.11 |
| `nvm` | nvm-windows + Node.js LTS + TypeScript/Bun/Yarn/pnpm |
| `rustup` | rustup + stable toolchain + Cargo |
| `gvm` | `g` version manager + Go 1.24.13 |
| `sdkman` | Scoop Java bucket + Temurin LTS + Maven/Gradle; switch with `scoop reset` |
| `code-server` | code-server through npm + GitHub Copilot extension |
| `chsrc` | chsrc through Scoop |
| `xcmd` | x-cmd PowerShell/Git Bash integration |
| `rbenv` | Scoop Ruby versions + RubyGems/Bundler; switch with `scoop reset` |
| `phpbrew` | Scoop PHP versions + Composer; switch with `scoop reset` |
| `luaenv` | hererocks + Lua 5.4 + LuaRocks |
| `rig` | rig user mode + latest stable R |
| `sqlite3` | SQLite through Scoop |
| `perl` | Scoop Strawberry Perl versions + cpanm |

## Requirements

- **Linux**: Ubuntu 22.04+ / Debian 11+ / CentOS 7+ / Fedora / Rocky Linux, with bash, curl, wget, git and sudo or root.
- **macOS**: macOS 13+ (Apple Silicon or Intel) with Xcode Command Line Tools; Homebrew is automatically bootstrapped via China mirrors on fresh Macs.
- **Windows native**: Windows 10/11, PowerShell 5.1+, Git and winget. Docker Desktop installation, nvm-windows switching, or code-server MSVC/Spectre component setup may request administrator approval.
- **Docker**: Colima on macOS (MIT open-source non-commercial), Docker Desktop on Windows, or Docker Engine on Linux, using Linux containers.

## Modules

| Module | Description | Installs |
|--------|-------------|----------|
| `base` | System base environment | build-essential, git, curl, toolchain, APT mirror setup |
| `docker` | Docker CE | Docker Engine, CLI, Compose, Buildx |
| `uv` | Python environment | uv package manager + Python 3.11 |
| `nvm` | Node.js environment | nvm version manager + Node.js LTS + global npm packages |
| `rustup` | Rust environment | rustup toolchain manager + Rust stable |
| `gvm` | Go environment | gvm version manager + Go 1.24.13 (binary) |
| `sdkman` | Java environment | sdkman JDK manager + Java 25.0.4-tem |
| `code-server` | Web IDE | code-server + GitHub Copilot extension |
| `chsrc` | Mirror switcher | chsrc software source switcher |
| `xcmd` | Shell tools | x-cmd shell tool collection |
| `rbenv` | Ruby environment | rbenv + ruby-build + latest stable Ruby (source build) |
| `phpbrew` | PHP environment | ondrej/php PPA PHP + Composer + phpbrew |
| `luaenv` | Lua environment | luaenv + lua-build + Lua 5.4.x + LuaRocks |
| `rig` | R environment | r-lib/rig version manager + latest stable R |
| `sqlite3` | SQLite | SQLite3 system install (apt-get) |
| `perl` | Perl | Perl system install (apt-get) |

## CLI Options

```
--only MODULES        Install only the specified modules (comma-separated)
--skip MODULES        Skip the specified modules (comma-separated)
--cn                  Enable China mainland mirror acceleration
--docker              Generate a Dockerfile instead of installing locally
--base-image IMAGE    Docker base image (default: ubuntu:22.04)
--dry-run             Preview operations without installing
--strict              Return nonzero if any module fails (default for Docker builds)
-h, --help            Show help
```

## China Mirror Configuration

All mirrors can be overridden via command-line options or environment variables.

| Option | Environment Variable | Default | Description |
|--------|----------------------|---------|-------------|
| `--cn-github-proxy` | `MIRROR_FOR_GITHUB` | `https://ghfast.top` | GitHub proxy |
| `--cn-apt-source` | `MIRROR_APT_SOURCE` | `mirrors.ustc.edu.cn` | APT source mirror |
| `--cn-docker-mirror` | `MIRROR_DOCKER` | `Aliyun` | Docker CE mirror |
| `--cn-pypi-index` | `MIRROR_PYPI_INDEX` | `https://pypi.tuna.tsinghua.edu.cn/simple` | PyPI mirror |
| `--cn-npm-registry` | `MIRROR_NPM_REGISTRY` | `https://registry.npmmirror.com` | npm registry |
| `--cn-node-mirror` | `MIRROR_NODE` | `https://npmmirror.com/mirrors/node` | Node.js binaries |
| `--cn-rustup-dist` | `MIRROR_RUSTUP_DIST` | `https://mirrors.tuna.tsinghua.edu.cn/rustup` | Rustup distribution |
| `--cn-rustup-update` | `MIRROR_RUSTUP_UPDATE` | `https://mirrors.tuna.tsinghua.edu.cn/rustup/rustup` | Rustup updater |
| `--cn-cargo-registry` | `MIRROR_CARGO_REGISTRY` | `rsproxy` | Cargo registry |
| `--cn-go-proxy` | `MIRROR_GO_PROXY` | `https://goproxy.cn,direct` | Go module proxy |
| `--cn-go-binary` | `MIRROR_GO_BINARY` | `https://mirrors.aliyun.com/golang/` | Go binary downloads |
| `--cn-ruby-build-mirror` | `MIRROR_RUBY_BUILD` | `https://mirrors.aliyun.com/ruby` | Ruby source tarballs |
| `--cn-rubygems-source` | `MIRROR_RUBYGEMS_SOURCE` | `https://gems.ruby-china.com` | RubyGems source |
| `--cn-php-source` | `MIRROR_PHP_SOURCE` | `https://mirrors.aliyun.com/php-src` | PHP source tarballs |
| `--cn-brew-mirror` | `MIRROR_HOMEBREW_BASE` | `https://mirrors.tuna.tsinghua.edu.cn` | Homebrew mirror base (macOS) |
| `--cn-cran-mirror` | `MIRROR_CRAN` | `https://mirrors.tuna.tsinghua.edu.cn/CRAN/` | R CRAN mirror (macOS) |
| `--cn-cpan-mirror` | `MIRROR_CPAN` | `https://mirrors.tuna.tsinghua.edu.cn/CPAN/` | Perl CPAN mirror (macOS) |

> The default GitHub proxy is a public third-party service. Override it with any prefix-style proxy, use `--cn-github-proxy direct` (PowerShell: `-CNGitHubProxy direct`), or set `MIRROR_FOR_GITHUB=""` to access GitHub directly.

## Mirror Mechanisms

1. **GitHub proxy** — prepend a proxy prefix to `github.com` / `raw.githubusercontent.com` URLs (nvm, rustup, gvm, code-server, uv, rbenv, phpbrew, luaenv, rig).
2. **Package manager mirrors** — PyPI via `UV_DEFAULT_INDEX`, npm via `npm config set registry`, Node binaries via `NVM_NODEJS_ORG_MIRROR`.
3. **Toolchain distribution mirrors** — Rust via `RUSTUP_DIST_SERVER` / `RUSTUP_UPDATE_ROOT`, Cargo via `~/.cargo/config.toml`, Go via `GOPROXY` / `GO_BINARY_BASE_URL`.
4. **System source mirrors** — APT via linuxmirrors, Docker CE via `--mirror`.

See [docs/design.md](docs/design.md) for details.

## Directory Structure

```
dev-env-setups/
├── setup.sh                    # Linux / macOS installer and Dockerfile generator
├── setup.ps1                   # Windows native / Dockerfile generation entry point
├── macos/
│   ├── common.sh               # macOS helpers, Homebrew, and managed env.sh
│   ├── mirrors.sh              # macOS China mirror config and GitHub proxy fallback
│   └── modules.sh              # All 16 macOS native module implementations
├── windows/
│   ├── common.ps1              # Windows utilities, PATH and Scoop integration
│   ├── mirrors.ps1             # Windows mirror configuration
│   └── modules.ps1             # All 16 Windows module implementations
├── lib/
│   ├── common.sh               # Shared utility functions
│   ├── modules.sh              # Module install logic
│   ├── mirrors.sh              # Mirror configuration management
│   └── proxy-test.sh           # GitHub proxy speed detection
├── refs/install_*.sh           # Upstream installer reference copies
├── docs/
│   ├── design.md               # Design documentation (Chinese)
│   ├── design.en.md            # Design documentation (English)
│   ├── user-guide.md           # User guide (Chinese)
│   ├── user-guide.en.md        # User guide (English)
│   ├── handbook.md             # Manual installation handbook (Chinese)
│   └── handbook.en.md          # Manual installation handbook (English)
├── tests/
│   ├── test_local.sh           # Linux/Bash unit tests
│   ├── test_macos.sh           # macOS unit tests (Bash 3.2 syntax, mirrors, idempotency)
│   ├── test_macos_native.sh    # macOS native end-to-end integration tests
│   ├── test_windows.ps1        # Windows unit tests
│   ├── test_windows_native.ps1 # Windows native integration tests
│   ├── test_docker.sh          # Linux Docker full-module integration tests
│   ├── test_windows_docker.ps1 # Windows-to-Linux Docker integration tests
│   ├── verify_linux.sh         # Strict in-container verification
│   ├── test_docker_timed.sh    # Timed full Docker build test
│   └── analyze_build_log.py    # Docker build log timing analyzer
├── docker/
│   └── Dockerfile.example      # Example generated full Dockerfile
├── README.md                   # This file
├── README.zh-CN.md             # Chinese documentation
└── LICENSE
```

## Testing

```powershell
# Windows unit tests
powershell -ExecutionPolicy Bypass -File tests/test_windows.ps1

# Real Windows native runtime and compilation checks
powershell -ExecutionPolicy Bypass -File tests/test_windows_native.ps1

# Generate, build and verify the full Linux image from Windows
powershell -ExecutionPolicy Bypass -File tests/test_windows_docker.ps1
```

```bash
# Linux/macOS unit tests (syntax and structure checks)
bash tests/test_local.sh

# macOS unit tests and native end-to-end integration tests
bash tests/test_macos.sh
bash tests/test_macos_native.sh

# Linux Docker integration test; any missing module fails the run
bash tests/test_docker.sh

# Timed full Docker build with per-module timing
bash tests/test_docker_timed.sh

# Manual dry run
./setup.sh --dry-run --cn --only base,uv
```

## Contributing

Pull requests and issues are welcome. Please keep both Chinese and English documentation in sync.

## License

[MIT](LICENSE)
