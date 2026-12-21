# 用户指南

## 快速入门

### 最基本的用法

```bash
# 克隆项目
git clone <repo-url> && cd dev-env-setups

# 安装全部开发环境（国际网络）
./setup.sh
```

### 中国大陆用户

```bash
# 测试网络速度选择最佳代理
# 访问 https://github.akams.cn/ 获取最快的 GitHub 代理地址

# 使用默认镜像一键安装
./setup.sh --cn

# 指定自定义 GitHub 代理
./setup.sh --cn --cn-github-proxy https://ghfast.top

# 自定义多个镜像
./setup.sh --cn \
  --cn-apt-source mirrors.aliyun.com \
  --cn-pypi-index https://mirrors.aliyun.com/pypi/simple/ \
  --cn-cargo-registry tuna
```

### 选择性安装

```bash
# 只安装 Python 和 Node.js
./setup.sh --cn --only uv,nvm

# 安装所有，但不装 Docker 和 Java
./setup.sh --skip docker,sdkman

# 最小化安装：系统基础 + Python + Node.js
./setup.sh --only base,uv,nvm
```

### 预览模式

```bash
# 查看将要执行的操作但不实际安装
./setup.sh --cn --only base,uv,nvm --dry-run
```

## macOS 原生使用

```bash
# 安装全部 macOS 原生模块（中国大陆镜像加速）
./setup.sh --cn

# 严格校验模式（任一模块验证失败即返回非零退出码）
./setup.sh --cn --strict

# 自定义 Homebrew / CRAN / CPAN 镜像
./setup.sh --cn \
  --cn-brew-mirror https://mirrors.bfsu.edu.cn \
  --cn-cran-mirror https://mirrors.tuna.tsinghua.edu.cn/CRAN/

# 仅安装基础工具、Colima Docker 与核心语言
./setup.sh --cn --only base,docker,uv,nvm,rustup,gvm,sdkman
```

安装完成后重新打开终端或执行 `source ~/.dev-env-setups/env.sh`。

```bash
# macOS 版本管理与 Docker 上下文切换示例
nvm install 24 && nvm use 24
gvm install go1.27.5 --binary && gvm use go1.27.5 --default
sdk install java && sdk default java <version>
rbenv install -l && rbenv global <version>
luaenv versions && plenv versions
colima status && docker context use colima      # 切换到 MIT 非商用 Colima 引擎
docker context use orbstack                     # 若本机保留了 OrbStack，可随时切回
```

## Windows native 使用

```powershell
# 完整安装；首次运行使用 Bypass，脚本本身兼容 Windows PowerShell 5.1+
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -CN

# 选择性安装与预览
.\setup.ps1 -CN -Only base,uv,nvm,rustup,gvm,sdkman
.\setup.ps1 -CN -Skip docker,code-server
.\setup.ps1 -DryRun -Only uv,nvm
```

安装完成后重新打开 PowerShell。公共 PATH 由 `~/.dev-env-setups/env.ps1` 加载，避免已有机器级运行时遮挡版本管理器。

Windows 下各模块保持原有 ID，但使用平台原生实现：Python 使用 uv，Node 使用 nvm-windows，Go 使用 `g`，Ruby/PHP/Java 使用 Scoop 多版本和 `scoop reset`，Lua 使用 hererocks，R 使用 rig 用户模式，Perl 也使用 Scoop。

```powershell
# 版本管理示例
nvm install 24; nvm list; nvm use <installed-24.x.x>
g ls-remote stable; g install 1.24.13; g use 1.24.13
rustup toolchain install stable; rustup default stable
scoop reset ruby
scoop reset php
scoop reset temurin-lts-jdk
rig add release; rig default release
scoop reset perl
```

Windows 的 `base` 模块提供 MinGW、Make、CMake 和 Ninja。`sdkman` 模块额外安装 Maven、Gradle；其他语言包管理器包括 npm、Cargo、Go modules、RubyGems/Bundler、Composer、LuaRocks、R packages 和 cpanm。

## Docker 镜像构建

### 生成 Dockerfile

```bash
# 生成完整开发环境 Dockerfile
./setup.sh --cn --docker > Dockerfile

# 指定自定义基础镜像
./setup.sh --cn --docker --base-image debian:12 > Dockerfile

# 只包含 Python + Node.js 的精简镜像
./setup.sh --cn --docker --only base,uv,nvm > Dockerfile
```

### Windows 主机生成

```powershell
# 通过 Git Bash 复用同一个 Linux Dockerfile 生成器
.\setup.ps1 -CN -Docker -BaseImage ubuntu:22.04 -Output Dockerfile
```

`-Output` 是 Windows PowerShell 5.1 下的推荐方式，因为它会生成无 BOM 的 UTF-8 文件。

### 构建镜像

```bash
docker build -t dev-env:latest .
docker run -it dev-env:latest bash
```

## 模块介绍

### base - 系统基础环境

安装编译工具链、网络工具、git 等核心依赖。通过 linuxmirrors 工具替换 APT 源。

**前置**: curl  
**耗时**: ~2分钟

### docker - Docker CE

通过 Docker 官方脚本安装 Docker Engine、CLI、Compose、Buildx。

**前置**: base（curl, ca-certificates）  
**耗时**: ~3分钟  
**注意**: Docker 容器内不会启动 dockerd 服务

### uv - Python 环境

安装 uv Python 包管理器，然后通过 uv 安装 Python 3.11.14。

**前置**: base（curl）  
**耗时**: ~1分钟  
**安装位置**: `~/.local/bin/uv`, `~/.local/share/uv/`

### nvm - Node.js 环境

安装 nvm 版本管理器，安装 Node.js LTS，安装全局 npm 包（typescript, bun, yarn, pnpm）。

**前置**: base（curl, git）  
**耗时**: ~3分钟  
**安装位置**: `~/.nvm/`

### rustup - Rust 环境

安装 rustup 工具链管理器和 Rust stable 工具链。国内环境自动配置 Cargo 镜像。

**前置**: base（curl, build-essential）  
**耗时**: ~3分钟  
**安装位置**: `~/.rustup/`, `~/.cargo/`

### gvm - Go 环境

安装 gvm Go 版本管理器，以二进制模式安装 Go 1.24.13。

**前置**: base（git, curl）  
**耗时**: ~2分钟  
**安装位置**: `~/.gvm/`

### sdkman - Java 环境

安装 sdkman JDK 版本管理器和 Java 25.0.4-tem。

**前置**: base（unzip, zip, curl）  
**耗时**: ~2分钟  
**安装位置**: `~/.sdkman/`

### code-server - Web IDE

安装 code-server（VS Code Web 版）和 GitHub Copilot 扩展。

**前置**: base（curl）  
**耗时**: ~2分钟  
**安装位置**: `~/.local/lib/code-server-<version>/`

### chsrc - 换源工具

安装全平台软件源切换工具，可用于后续手动切换各类软件源。

**前置**: base（curl）  
**耗时**: <1分钟

### xcmd - Shell 工具

安装 x-cmd Shell 工具集合。

**前置**: base（curl）  
**耗时**: <1分钟  
**安装位置**: `~/.x-cmd.root/`

### rbenv - Ruby 环境

安装 rbenv + ruby-build，并从源码编译最新稳定版 Ruby。

**前置**: base（git、curl、编译工具链）  
**耗时**: ~28分钟（首次源码编译，Docker 层缓存后无需重复）  
**安装位置**: `~/.rbenv/`  
**国内镜像**: 源码包使用 `MIRROR_RUBY_BUILD`，Gem 使用 `MIRROR_RUBYGEMS_SOURCE`

### phpbrew - PHP 环境

添加 ondrej/php PPA 安装最新稳定版 PHP 及常用扩展，同时安装 Composer 和 phpbrew 版本管理器。

**前置**: base（curl、apt）  
**耗时**: ~3分钟  
**安装位置**: PHP 系统目录，Composer 在 `/usr/local/bin/`，phpbrew 在 `~/.phpbrew/`  
**国内镜像**: Composer 使用阿里云镜像；phpbrew 源码包使用 `MIRROR_PHP_SOURCE`

### luaenv - Lua 环境

安装 luaenv + lua-build，编译安装最新 Lua 5.4.x 和 LuaRocks。

**前置**: base（git、curl、编译工具链）  
**耗时**: ~3分钟  
**安装位置**: `~/.luaenv/`

### rig - R 环境

安装 r-lib/rig 版本管理器，并通过它安装最新稳定版 R。

**前置**: base（curl、apt）  
**耗时**: ~3分钟  
**安装位置**: rig 在系统目录，R 版本由 rig 管理

### sqlite3 - SQLite

通过 apt-get 安装 SQLite3 和开发库。

**前置**: base（apt）  
**耗时**: <1分钟

### perl - Perl

通过 apt-get 安装 Perl 及开发库。

**前置**: base（apt）  
**耗时**: <1分钟

## 安装后配置

安装完成后，请重新打开终端或执行：

```bash
source ~/.bashrc    # bash
source ~/.zshrc     # zsh
```

以下工具需要手动加载环境后才可使用：
- **nvm**: `nvm use --lts` 或重新打开终端
- **sdkman**: `source "$HOME/.sdkman/bin/sdkman-init.sh"`
- **gvm**: `source "$HOME/.gvm/scripts/gvm"`

## 故障排查

### 1. 网络连接超时

```bash
# 使用国内镜像模式
./setup.sh --cn

# 自定义 GitHub 代理（选择速度最快的）
./setup.sh --cn --cn-github-proxy https://<fast-proxy-url>
```

### 2. 权限不足

```bash
# 确保当前用户有 sudo 权限
sudo -v

# 或在 root 下运行
sudo ./setup.sh --cn
```

### 3. 某个模块安装失败

```bash
# 跳过有问题的模块
./setup.sh --skip <failed-module>

# 单独安装该模块后再全量重试
```

### 4. Docker 容器中运行

```bash
# 容器中需要以 root 运行或使用 `--skip docker`
./setup.sh --skip docker
```

### 5. 查看详细日志

```bash
# 启用 bash 详细输出
bash -x ./setup.sh --cn --only base,uv 2>&1 | tee logs/install.log
```
