# dev-env-setups

一键式 Linux、macOS 与 Windows native 开发环境搭建工具，面向中国大陆用户友好，自动配置国内镜像加速，并生成统一的 Linux Docker 开发镜像。

[English Documentation](README.md)

## 功能特性

- **一条命令**跨 Linux、macOS、Windows 安装 16 个开发模块：Python、Node.js、Rust、Go、Java、Ruby、PHP、Lua、R、SQLite、Perl、Docker、code-server 等。
- **国内镜像支持**（`--cn`），自动配置 GitHub 代理（含失效节点自动回退）、APT/Homebrew、PyPI、npm、Rust、Go、RubyGems、Composer、CRAN、CPAN 等国内源。
- **macOS 原生适配**：自动识别 Apple Silicon / Intel；新机自动通过国内镜像安装 Homebrew，已有环境安全跳过或升级；采用 MIT 开源非商用 **Colima**（Apple Virtualization `vz` + VirtioFS + Rosetta 2）作为 Docker 引擎，与既有 OrbStack 通过 `docker context` 无缝共存。
- 支持**本地安装模式**和 **Dockerfile 生成模式**（`--docker`）。
- 通过 `--only` / `--skip` 灵活选择模块。
- 附带 GitHub 代理测速工具（`lib/proxy-test.sh`）。

## 快速开始

```bash
# 安装全部模块（国际网络环境）
./setup.sh

# 安装全部模块（中国大陆网络环境，自动配置镜像）
./setup.sh --cn

# 只安装 Python + Node.js
./setup.sh --cn --only uv,nvm

# 安装全部但跳过 Docker
./setup.sh --skip docker

# 生成 Dockerfile 用于构建开发环境镜像
./setup.sh --cn --docker > Dockerfile
docker build -t dev-env:latest .
```

## macOS 原生适配

macOS 复用统一的 `./setup.sh` 入口，自动检测 Darwin 并加载 `macos/` 下的原生模块实现，保留全部 16 个模块 ID，同时 `--docker` 模式依然生成相同的 Linux Dockerfile。

```bash
# 安装全部 macOS 原生模块（自动配置国内镜像，新机自动安装 Homebrew，已有环境安全跳过/升级）
./setup.sh --cn

# 严格模式（任一模块失败即返回非零退出码）
./setup.sh --cn --strict

# 只安装核心语言与非商用 Docker (Colima)
./setup.sh --cn --only base,docker,uv,nvm,rustup,gvm,sdkman

# 预览将执行的 macOS 模块
./setup.sh --dry-run --cn
```

安装完成后重新打开终端（或执行 `source ~/.dev-env-setups/env.sh`），`~/.dev-env-setups/env.sh` 会接入 `~/.zprofile`、`~/.zshrc`、`~/.bash_profile` 与 `~/.bashrc`，确保版本管理器优先于系统 `/usr/bin` 与 Homebrew 原始二进制（包括在 macOS `path_helper` 运行后的全新登录 Shell 中）。

| 模块 ID | macOS 原生实现 |
|---------|----------------|
| `base` | Xcode CLT 检测、新机国内镜像安装 Homebrew、基础编译与 CLI 工具、国内镜像配置 |
| `docker` | **Colima**（MIT 开源非商用，Apple `vz` + VirtioFS + Rosetta 2）+ Docker CLI / Compose / Buildx；保留已有 OrbStack 并通过 `docker context` 共存 |
| `uv` | Homebrew `uv` + 受管 Python 3.11 / 3.13 + 清华 PyPI 镜像 |
| `nvm` | `nvm` + Node.js 24 LTS + TypeScript / Bun / Yarn / pnpm + npmmirror 镜像 |
| `rustup` | `rustup` + `stable` 工具链 + Cargo 稀疏国内镜像（自动保留既有自定义配置） |
| `gvm` | `gvm` + 自动解析最新稳定版 Go（阿里云二进制镜像 + `goproxy.cn`） |
| `sdkman` | 通过内置 `/bin/zsh` 驱动 SDKMAN + 最新 Temurin LTS JDK + Maven + Gradle |
| `code-server` | Homebrew 预编译 `code-server` + GitHub Copilot 扩展 |
| `chsrc` | Homebrew `chsrc`（已安装则安全跳过/升级） |
| `xcmd` | `x-cmd` Shell 工具集（已安装则安全跳过） |
| `rbenv` | Homebrew `rbenv` + `ruby-build` + 最新稳定版 Ruby + Bundler + 清华 RubyGems 镜像 |
| `phpbrew` | Homebrew 最新稳定版 PHP + Composer（阿里云镜像）+ `phpbrew` 版本管理器 |
| `luaenv` | `luaenv` + `lua-build` + Lua 5.4.x + LuaRocks |
| `rig` | Homebrew `r-rig` 版本管理器 + 最新稳定版 R + 清华 CRAN 镜像（免密 sudo 时通过 `rig add release`，否则自动使用 Homebrew 预编译 R） |
| `sqlite3` | Homebrew 最新版 `sqlite`（keg-only 前置 PATH 覆盖 macOS 旧版） |
| `perl` | Homebrew 最新版 Perl + `cpanm`（清华 CPAN 镜像）+ `plenv` / `perl-build` |

## Windows native 与 Linux Docker

Windows 使用独立的 `setup.ps1` 和 PowerShell 模块实现，模块 ID 与 Linux 保持一致。需要 Windows 10/11、PowerShell 5.1+、Git 和 winget；Docker 模式使用 Docker Desktop 的 Linux 容器与 WSL2。

```powershell
# 安装全部 Windows native 模块
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -CN

# 只安装核心语言运行时
.\setup.ps1 -CN -Only base,uv,nvm,rustup,gvm,sdkman

# 预览、跳过和生成 Linux Dockerfile
.\setup.ps1 -DryRun -Only uv,nvm
.\setup.ps1 -CN -Skip docker,code-server
.\setup.ps1 -CN -Docker -BaseImage ubuntu:22.04 -Output Dockerfile
docker build -t dev-env:latest .
```

`-Output` 直接写入无 BOM 的 UTF-8 Dockerfile，避免 Windows PowerShell 5.1 重定向产生 UTF-16 文件。安装完成后重新打开 PowerShell，`~/.dev-env-setups/env.ps1` 会加载所有受管 PATH。

| 模块 ID | Windows native 实现 |
|---------|---------------------|
| `base` | Scoop、Git、压缩工具、MinGW、Make、CMake、Ninja |
| `docker` | Docker Desktop、WSL2、Docker CLI/Compose |
| `uv` | uv + Python 3.11 |
| `nvm` | nvm-windows + Node.js LTS + TypeScript/Bun/Yarn/pnpm |
| `rustup` | rustup + stable 工具链 + Cargo |
| `gvm` | `g` 版本管理器 + Go 1.24.13 |
| `sdkman` | Scoop Java bucket + Temurin LTS + Maven/Gradle，使用 `scoop reset` 切换 |
| `code-server` | npm 安装 code-server + GitHub Copilot 扩展 |
| `chsrc` | Scoop 安装 chsrc |
| `xcmd` | x-cmd PowerShell/Git Bash 集成 |
| `rbenv` | Scoop Ruby 多版本 + RubyGems/Bundler，使用 `scoop reset` 切换 |
| `phpbrew` | Scoop PHP 多版本 + Composer，使用 `scoop reset` 切换 |
| `luaenv` | hererocks + Lua 5.4 + LuaRocks |
| `rig` | rig 用户模式 + 最新稳定 R |
| `sqlite3` | Scoop SQLite |
| `perl` | Scoop 多版本 Strawberry Perl + cpanm |

## 前置要求

- **Linux**：Ubuntu 22.04+ / Debian 11+ / CentOS 7+ / Fedora / Rocky Linux，需要 bash、curl、wget、git，以及 sudo 或 root。
- **macOS**：macOS 13+（Apple Silicon 或 Intel），需要 Xcode Command Line Tools；新机器由 `base` 模块自动通过国内镜像安装 Homebrew，无需预装。
- **Windows native**：Windows 10/11、PowerShell 5.1+、Git、winget；安装 Docker Desktop、切换 nvm-windows 或补装 code-server 所需 MSVC/Spectre 组件时可能需要管理员授权。
- **Docker**：Colima（macOS，MIT 开源非商用）、Docker Desktop（Windows）或 Docker Engine（Linux），使用 Linux 容器。

## 包含模块

| 模块 | 说明 | 安装内容 |
|------|------|---------|
| `base` | 系统基础环境 | build-essential、git、curl、编译工具链、APT 源配置 |
| `docker` | Docker CE | Docker Engine、CLI、Compose、Buildx |
| `uv` | Python 环境 | uv 包管理器 + Python 3.11 |
| `nvm` | Node.js 环境 | nvm 版本管理器 + Node.js LTS + npm 全局包 |
| `rustup` | Rust 环境 | rustup 工具链管理 + Rust stable |
| `gvm` | Go 环境 | gvm 版本管理 + Go 1.24.13（二进制安装） |
| `sdkman` | Java 环境 | sdkman JDK 管理 + Java 25.0.4-tem |
| `code-server` | Web IDE | code-server + GitHub Copilot 扩展 |
| `chsrc` | 换源工具 | chsrc 全平台软件源切换工具 |
| `xcmd` | Shell 工具 | x-cmd Shell 工具集合 |
| `rbenv` | Ruby 环境 | rbenv + ruby-build + 最新稳定版 Ruby（源码编译） |
| `phpbrew` | PHP 环境 | ondrej/php PPA 预编译 PHP + Composer + phpbrew |
| `luaenv` | Lua 环境 | luaenv + lua-build + Lua 5.4.x + LuaRocks |
| `rig` | R 环境 | r-lib/rig 版本管理器 + 最新稳定版 R |
| `sqlite3` | SQLite | SQLite3 系统级安装（apt-get） |
| `perl` | Perl | Perl 系统级安装（apt-get） |

## 命令行选项

```
--only MODULES        只安装指定模块（逗号分隔）
--skip MODULES        跳过指定模块（逗号分隔）
--cn                  启用中国大陆网络环境镜像加速
--docker              生成 Dockerfile 而非本地安装
--base-image IMAGE    Docker 基础镜像（默认：ubuntu:22.04）
--dry-run             仅预览操作，不实际安装
--strict              任一模块失败时返回非零退出码（Docker 默认启用）
-h, --help            显示帮助信息
```

## 国内镜像参数

所有镜像均可通过命令行参数或环境变量覆盖：

| 参数 | 环境变量 | 默认值 | 说明 |
|------|---------|--------|------|
| `--cn-github-proxy` | `MIRROR_FOR_GITHUB` | `https://ghfast.top` | GitHub 代理 |
| `--cn-apt-source` | `MIRROR_APT_SOURCE` | `mirrors.ustc.edu.cn` | APT 源镜像 |
| `--cn-docker-mirror` | `MIRROR_DOCKER` | `Aliyun` | Docker CE 镜像 |
| `--cn-pypi-index` | `MIRROR_PYPI_INDEX` | `https://pypi.tuna.tsinghua.edu.cn/simple` | PyPI 镜像 |
| `--cn-npm-registry` | `MIRROR_NPM_REGISTRY` | `https://registry.npmmirror.com` | npm 镜像 |
| `--cn-node-mirror` | `MIRROR_NODE` | `https://npmmirror.com/mirrors/node` | Node.js 二进制镜像 |
| `--cn-rustup-dist` | `MIRROR_RUSTUP_DIST` | `https://mirrors.tuna.tsinghua.edu.cn/rustup` | Rustup 分发服务器 |
| `--cn-rustup-update` | `MIRROR_RUSTUP_UPDATE` | `https://mirrors.tuna.tsinghua.edu.cn/rustup/rustup` | Rustup 更新服务器 |
| `--cn-cargo-registry` | `MIRROR_CARGO_REGISTRY` | `rsproxy` | Cargo 镜像源 |
| `--cn-go-proxy` | `MIRROR_GO_PROXY` | `https://goproxy.cn,direct` | Go 模块代理 |
| `--cn-go-binary` | `MIRROR_GO_BINARY` | `https://mirrors.aliyun.com/golang/` | Go 二进制下载 |
| `--cn-ruby-build-mirror` | `MIRROR_RUBY_BUILD` | `https://mirrors.aliyun.com/ruby` | Ruby 源码包镜像 |
| `--cn-rubygems-source` | `MIRROR_RUBYGEMS_SOURCE` | `https://gems.ruby-china.com` | RubyGems 镜像 |
| `--cn-php-source` | `MIRROR_PHP_SOURCE` | `https://mirrors.aliyun.com/php-src` | PHP 源码包镜像 |
| `--cn-brew-mirror` | `MIRROR_HOMEBREW_BASE` | `https://mirrors.tuna.tsinghua.edu.cn` | Homebrew 镜像基址（macOS） |
| `--cn-cran-mirror` | `MIRROR_CRAN` | `https://mirrors.tuna.tsinghua.edu.cn/CRAN/` | R CRAN 镜像（macOS） |
| `--cn-cpan-mirror` | `MIRROR_CPAN` | `https://mirrors.tuna.tsinghua.edu.cn/CPAN/` | Perl CPAN 镜像（macOS） |

> 默认 GitHub 代理为公共第三方服务。你可以使用任意前缀式代理覆盖，使用 `--cn-github-proxy direct`（PowerShell：`-CNGitHubProxy direct`）或设置 `MIRROR_FOR_GITHUB=""` 直连 GitHub。

## 镜像机制概述

1. **GitHub 代理类**：在 `github.com` / `raw.githubusercontent.com` 前添加代理前缀（影响 nvm、rustup、gvm、code-server、uv、rbenv、phpbrew、luaenv、rig）。
2. **包管理镜像类**：PyPI 通过 `UV_DEFAULT_INDEX`，npm 通过 `npm config set registry`，Node 二进制通过 `NVM_NODEJS_ORG_MIRROR`。
3. **工具链分发镜像类**：Rust 通过 `RUSTUP_DIST_SERVER` / `RUSTUP_UPDATE_ROOT`，Cargo 通过 `~/.cargo/config.toml`，Go 通过 `GOPROXY` / `GO_BINARY_BASE_URL`。
4. **系统源镜像类**：APT 通过 linuxmirrors 工具，Docker CE 通过 `--mirror` 参数。

详见[设计文档](docs/design.md)。

## 目录结构

```
dev-env-setups/
├── setup.sh                    # Linux / macOS 一键安装与 Dockerfile 生成入口
├── setup.ps1                   # Windows native / Dockerfile 生成入口
├── macos/
│   ├── common.sh               # macOS 公共函数、Homebrew 与受管 env.sh
│   ├── mirrors.sh              # macOS 国内镜像配置与 GitHub 代理自动回退
│   └── modules.sh              # macOS 16 个原生模块实现与校验
├── windows/
│   ├── common.ps1              # Windows 公共函数、PATH 与 Scoop
│   ├── mirrors.ps1             # Windows 镜像配置
│   └── modules.ps1             # Windows 16 个模块实现
├── lib/
│   ├── common.sh               # 公共工具函数
│   ├── modules.sh              # 模块安装逻辑
│   ├── mirrors.sh              # 镜像配置管理
│   └── proxy-test.sh           # GitHub 代理测速工具
├── refs/install_*.sh           # 各工具官方安装脚本（参考副本）
├── docs/
│   ├── design.md               # 设计文档（中文）
│   ├── design.en.md            # 设计文档（英文）
│   ├── user-guide.md           # 用户指南（中文）
│   ├── user-guide.en.md        # 用户指南（英文）
│   ├── handbook.md             # 手动安装手册（中文）
│   └── handbook.en.md          # 手动安装手册（英文）
├── tests/
│   ├── test_local.sh           # Linux/Bash 单元测试
│   ├── test_macos.sh           # macOS 单元测试（Bash 3.2 语法、镜像与幂等性）
│   ├── test_macos_native.sh    # macOS native 全模块端到端集成测试
│   ├── test_windows.ps1        # Windows 单元测试
│   ├── test_windows_native.ps1 # Windows native 集成测试
│   ├── test_docker.sh          # Linux Docker 全模块集成测试
│   ├── test_windows_docker.ps1 # Windows 到 Linux Docker 集成测试
│   ├── verify_linux.sh         # 容器内严格验证
│   ├── test_docker_timed.sh    # Docker 完整构建耗时测试
│   └── analyze_build_log.py    # Docker 构建日志耗时分析
├── docker/
│   └── Dockerfile.example      # 完整开发环境 Dockerfile 示例
├── README.md                   # 英文文档
├── README.zh-CN.md             # 本文档
└── LICENSE
```

## 测试

```powershell
# Windows 单元测试
powershell -ExecutionPolicy Bypass -File tests/test_windows.ps1

# Windows native 实际运行时与编译验证
powershell -ExecutionPolicy Bypass -File tests/test_windows_native.ps1

# Windows 生成、构建并验证完整 Linux 镜像
powershell -ExecutionPolicy Bypass -File tests/test_windows_docker.ps1
```

```bash
# Linux/macOS 单元测试（语法和结构检查）
bash tests/test_local.sh

# macOS 专项单元测试与端到端原生集成测试
bash tests/test_macos.sh
bash tests/test_macos_native.sh

# Linux Docker 全模块集成测试（任一模块缺失即失败）
bash tests/test_docker.sh

# Docker 完整构建耗时测试
bash tests/test_docker_timed.sh

# 手动预览
./setup.sh --dry-run --cn --only base,uv
```

## 贡献

欢迎提交 PR 和 Issue。请保持中英文文档同步更新。

## License

[MIT](LICENSE)
