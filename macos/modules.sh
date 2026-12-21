#!/bin/bash
# macOS native module implementations for dev-env-setups.
# Keeps the exact same 16 module IDs as Linux and Windows while using
# macOS-native version managers, Homebrew bottles, Colima (MIT non-commercial Docker),
# and China mainland mirrors.

MACOS_MODULE_DESC=(
    "base:Xcode CLT + Homebrew（新机自动装）+ 国内镜像 + 基础编译/CLI工具"
    "docker:Colima（MIT 开源非商用）+ Docker CLI / Compose / Buildx"
    "uv:uv 包管理器 + Python 3.11 及最新稳定版 Python"
    "nvm:nvm 版本管理器 + Node.js 24 LTS + TypeScript/Bun/Yarn/pnpm"
    "rustup:rustup 工具链管理器 + Rust stable 工具链 + Cargo 稀疏镜像"
    "gvm:gvm 版本管理器 + 最新稳定版 Go（二进制国内镜像）"
    "sdkman:SDKMAN JDK 版本管理器 + 最新 Temurin JDK + Maven + Gradle"
    "code-server:code-server（Homebrew 预编译）+ GitHub Copilot 扩展"
    "chsrc:chsrc 全平台换源工具"
    "xcmd:x-cmd Shell 工具集合"
    "rbenv:rbenv + ruby-build + 最新稳定版 Ruby + Bundler"
    "phpbrew:Homebrew 最新稳定版 PHP + Composer + phpbrew 版本管理器"
    "luaenv:luaenv + lua-build + Lua 5.4.x + LuaRocks"
    "rig:r-lib/rig 版本管理器 + 最新稳定版 R + CRAN 国内镜像"
    "sqlite3:Homebrew 最新版 SQLite3（覆盖 macOS 旧版）"
    "perl:Homebrew 最新版 Perl + cpanm + plenv/perl-build 版本管理器"
)

# ============================================================================
# Module: base - Xcode CLT, Homebrew (fresh macOS), China mirrors, core tools
# ============================================================================
install_base_macos() {
    local use_cn="${1:-false}"

    log_step "配置 macOS 基础开发环境 (base)..."

    # 1. Xcode Command Line Tools
    if ! xcode-select -p >/dev/null 2>&1; then
        log_warn "未检测到 Xcode Command Line Tools，正在尝试触发安装..."
        xcode-select --install 2>/dev/null || true
        log_error "请在弹出的系统窗口中完成 Xcode Command Line Tools 安装后重新运行脚本"
        return 1
    else
        log_info "跳过 Xcode Command Line Tools（已安装: $(xcode-select -p)）"
    fi

    # 2. Configure Homebrew China mirrors before installing/using brew
    if [ "$use_cn" = "true" ]; then
        macos_apply_homebrew_mirrors
        log_info "Homebrew 国内镜像已激活: ${HOMEBREW_API_DOMAIN}"
    fi

    # 3. Install Homebrew on fresh Macs; skip safely if already installed
    if ! macos_ensure_brew_env; then
        log_info "未检测到 Homebrew，开始安装 Homebrew..."
        if [ "$use_cn" = "true" ]; then
            local brew_install_repo="${MIRROR_HOMEBREW_BASE%/}/git/homebrew/install.git"
            local brew_install_dir="${INSTALL_TMPDIR}/brew-install"
            rm -rf "$brew_install_dir"
            log_info "使用国内镜像安装 Homebrew: ${brew_install_repo}"
            git clone --depth=1 "$brew_install_repo" "$brew_install_dir"
            NONINTERACTIVE=1 /bin/bash "${brew_install_dir}/install.sh"
        else
            NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        fi
        macos_ensure_brew_env || {
            log_error "Homebrew 安装后未能加载 brew shellenv"
            return 1
        }
        log_info "Homebrew 安装完成: $(brew --version | head -1)"
    else
        log_info "跳过 Homebrew 安装（已安装: $(brew --version | head -1)）"
    fi

    # 4. Install core build & CLI tools (skip already-installed formulas)
    local base_packages=(
        git curl wget cmake ninja pkgconf
        autoconf automake libtool bison
        openssl@3 readline libyaml gmp libffi
        xz p7zip jq vim
    )
    local pkg
    for pkg in "${base_packages[@]}"; do
        macos_brew_ensure "$pkg" "false"
    done

    # 5. Persist China mirrors & managed shell hooks
    macos_write_mirrors_env "$use_cn"
    macos_install_shell_hooks

    log_info "macOS 基础环境配置完成"
}

# ============================================================================
# Module: docker - Colima (MIT non-commercial) + Docker CLI / Compose / Buildx
# ============================================================================
install_docker_macos() {
    local use_cn="${1:-false}"

    log_step "安装非商用开源 Docker 环境 (Colima + Docker CLI/Compose/Buildx)..."
    macos_ensure_brew_env || { log_error "需要 Homebrew，请先运行 base 模块"; return 1; }
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    if command_exists orb || docker context inspect orbstack >/dev/null 2>&1; then
        log_info "检测到本机已安装 OrbStack（将完整保留，并通过独立 docker context 与 Colima 共存）"
    fi

    # Install / upgrade open-source MIT-licensed Colima + Docker CLI + Compose + Buildx + Keychain helper
    macos_brew_ensure "colima" "true"
    macos_brew_ensure "docker" "true"
    macos_brew_ensure "docker-compose" "true"
    macos_brew_ensure "docker-buildx" "true"
    macos_brew_ensure "docker-credential-helper" "true"

    # Wire Docker CLI plugins so `docker compose` and `docker buildx` work out of the box
    local brew_prefix
    brew_prefix="$(macos_brew_prefix)"
    local cli_plugins_dir="$HOME/.docker/cli-plugins"
    mkdir -p "$cli_plugins_dir"

    if [ -x "${brew_prefix}/opt/docker-compose/bin/docker-compose" ]; then
        ln -sfn "${brew_prefix}/opt/docker-compose/bin/docker-compose" "${cli_plugins_dir}/docker-compose"
    fi
    if [ -x "${brew_prefix}/opt/docker-buildx/bin/docker-buildx" ]; then
        ln -sfn "${brew_prefix}/opt/docker-buildx/bin/docker-buildx" "${cli_plugins_dir}/docker-buildx"
    fi

    # Start Colima VM if not already running
    if colima status >/dev/null 2>&1; then
        log_info "Colima 已在运行，跳过启动"
    else
        local host_cpus
        host_cpus="$(macos_cpu_count)"
        local vm_cpus=4
        if [ "$host_cpus" -lt 4 ]; then
            vm_cpus="$host_cpus"
        fi

        local vm_args=(--cpu "$vm_cpus" --memory 4)
        if [ "$(macos_arch)" = "arm64" ]; then
            # Apple Virtualization.framework + VirtioFS (+ Rosetta 2 if available)
            vm_args+=(--vm-type=vz --mount-type=virtiofs)
            if /usr/bin/pgrep -q oahd 2>/dev/null || [ -f /Library/Apple/usr/share/rosetta/rosetta ]; then
                vm_args+=(--vz-rosetta)
            fi
        else
            vm_args+=(--vm-type=vz --mount-type=virtiofs)
        fi

        log_info "启动 Colima (MIT 开源 Docker Engine): colima start ${vm_args[*]}"
        if ! colima start "${vm_args[@]}"; then
            log_warn "使用 vz/rosetta 启动失败，回退至默认 Colima 配置重试..."
            colima start --cpu "$vm_cpus" --memory 4
        fi
    fi

    log_info "Docker CLI: $(docker --version)"
    log_info "Docker Compose: $(docker compose version 2>&1)"
    log_info "Docker Buildx: $(docker buildx version 2>&1)"
    log_info "提示: 可使用 'docker context use colima' 或 'docker context use orbstack' 随时切换引擎"
}

# ============================================================================
# Module: uv (Python)
# ============================================================================
install_uv_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 uv (Python 版本与包管理器)..."
    macos_ensure_brew_env || true
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    if command_exists uv; then
        if macos_brew_formula_installed "uv"; then
            macos_brew_ensure "uv" "true"
        else
            log_info "跳过 uv 安装（已安装: $(uv --version)）"
        fi
    else
        if command_exists brew; then
            macos_brew_ensure "uv" "false"
        else
            local uv_installer="${INSTALL_TMPDIR}/install_uv.sh"
            curl -LsSf "https://astral.sh/uv/install.sh" -o "$uv_installer"
            macos_sed_github_mirror "$uv_installer" "$use_cn"
            chmod +x "$uv_installer"
            bash "$uv_installer"
        fi
    fi

    macos_prepend_path "$HOME/.local/bin"

    local active_gh_proxy=""
    if [ "$use_cn" = "true" ]; then
        export UV_DEFAULT_INDEX="${MIRROR_PYPI_INDEX}"
        active_gh_proxy="$(macos_resolve_github_proxy)"
        if [ -n "$active_gh_proxy" ]; then
            export UV_PYTHON_INSTALL_MIRROR="${active_gh_proxy}/https://github.com/indygreg/python-build-standalone/releases/download"
            log_info "uv 使用 PyPI 镜像 (${UV_DEFAULT_INDEX}) 与 GitHub 代理 (${active_gh_proxy})"
        else
            log_info "uv 使用 PyPI 镜像 (${UV_DEFAULT_INDEX})"
        fi
    fi

    # Ensure Python 3.11 (cross-platform baseline) and latest stable Python (3.13)
    local py_ver
    for py_ver in 3.11 3.13; do
        if uv python find --managed-python "$py_ver" >/dev/null 2>&1; then
            log_info "跳过 Python ${py_ver}（uv 已管理该版本: $(uv python find --managed-python "$py_ver")）"
        else
            log_info "通过 uv 安装 Python ${py_ver}..."
            if ! uv python install "$py_ver"; then
                log_warn "uv Python ${py_ver} 镜像下载失败，回退至官方地址重试..."
                env -u UV_PYTHON_INSTALL_MIRROR -u UV_INSTALLER_GHE_BASE_URL \
                    uv python install "$py_ver"
            fi
        fi
    done

    macos_write_mirrors_env "$use_cn"
    macos_install_shell_hooks
    log_info "Python 环境配置完成: $(uv --version)"
}

# ============================================================================
# Module: nvm (Node.js)
# ============================================================================
install_nvm_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 nvm (Node.js 版本管理器)..."

    export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"

    if [ -s "$NVM_DIR/nvm.sh" ]; then
        log_info "跳过 nvm 安装（已存在于 ${NVM_DIR}）"
    else
        local nvm_raw_url="https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh"
        local nvm_installer="${INSTALL_TMPDIR}/install_nvm.sh"
        macos_download_github "$nvm_raw_url" "$nvm_installer" "$use_cn"
        macos_sed_github_mirror "$nvm_installer" "$use_cn"
        chmod +x "$nvm_installer"

        if [ "$use_cn" = "true" ]; then
            export NVM_NODEJS_ORG_MIRROR="${MIRROR_NODE}"
            log_info "NVM 使用 Node.js 国内镜像: ${MIRROR_NODE}"
        fi

        # PROFILE=/dev/null keeps ~/.zshrc clean; ~/.dev-env-setups/env.sh loads nvm
        env PROFILE=/dev/null \
            NVM_DIR="$NVM_DIR" \
            NVM_NODEJS_ORG_MIRROR="${NVM_NODEJS_ORG_MIRROR:-}" \
            METHOD=script \
            bash "$nvm_installer"
    fi

    if [ "$use_cn" = "true" ]; then
        export NVM_NODEJS_ORG_MIRROR="${MIRROR_NODE}"
    fi

    set +u
    setup_nvm_env
    local installed_24
    installed_24="$(nvm version 24 2>/dev/null || true)"
    if [ -n "$installed_24" ] && [ "$installed_24" != "N/A" ]; then
        log_info "Node.js 24 LTS 已安装 (${installed_24})，检查并切换为默认版本..."
        nvm use 24
        nvm alias default 24
    else
        log_info "安装 Node.js 24 LTS..."
        nvm install 24
        nvm use 24
        nvm alias default 24
    fi
    set -u

    if [ "$use_cn" = "true" ]; then
        log_info "配置 npm 使用国内镜像: ${MIRROR_NPM_REGISTRY}"
        npm config set registry "${MIRROR_NPM_REGISTRY}"
    fi

    log_info "安装/更新全局 npm 生态包 (typescript, bun, yarn, pnpm)..."
    if ! npm install -g --allow-scripts=bun,yarn typescript bun yarn pnpm@latest-11 2>/dev/null; then
        npm install -g typescript bun yarn pnpm@latest-11
    fi

    macos_write_mirrors_env "$use_cn"
    macos_install_shell_hooks
    log_info "Node.js 环境完成: node $(node -v), npm $(npm -v)"
}

# ============================================================================
# Module: rustup (Rust)
# ============================================================================
install_rustup_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 rustup (Rust 工具链管理器)..."
    macos_ensure_brew_env || true

    local brew_prefix
    brew_prefix="$(macos_brew_prefix)"

    # Prefer rustup proxy binaries over raw Homebrew rust formula
    macos_prepend_path "${brew_prefix}/opt/rustup/bin"
    macos_prepend_path "$HOME/.cargo/bin"

    if [ "$use_cn" = "true" ]; then
        export RUSTUP_DIST_SERVER="${MIRROR_RUSTUP_DIST}"
        export RUSTUP_UPDATE_ROOT="${MIRROR_RUSTUP_UPDATE}"
        log_info "Rustup 使用国内镜像: ${RUSTUP_DIST_SERVER}"
    fi

    if command_exists rustup; then
        log_info "检测到已有 rustup: $(command -v rustup) ($(rustup --version 2>&1 | head -1))"
    else
        log_info "安装官方 rustup..."
        local rustup_installer="${INSTALL_TMPDIR}/install_rustup.sh"
        curl --proto '=https' --tlsv1.2 -sSf "https://sh.rustup.rs" -o "$rustup_installer"
        macos_sed_github_mirror "$rustup_installer" "$use_cn"
        chmod +x "$rustup_installer"
        env RUSTUP_DIST_SERVER="${RUSTUP_DIST_SERVER:-}" \
            RUSTUP_UPDATE_ROOT="${RUSTUP_UPDATE_ROOT:-}" \
            bash "$rustup_installer" -y --no-modify-path
        macos_prepend_path "$HOME/.cargo/bin"
    fi

    # Install or update rustup-managed stable toolchain (upgrades from Homebrew-only `system` toolchain)
    if rustup toolchain list 2>/dev/null | grep -q '^stable-'; then
        log_info "升级已安装的 Rust stable 工具链..."
        rustup update stable
    else
        log_info "安装 Rust stable 工具链..."
        rustup toolchain install stable
    fi
    rustup default stable

    if [ "$use_cn" = "true" ]; then
        macos_configure_cargo_mirror "$HOME/.cargo/config.toml"
    fi

    macos_write_mirrors_env "$use_cn"
    macos_install_shell_hooks
    log_info "Rust 环境完成: $(rustc --version) / $(cargo --version)"
}

# ============================================================================
# Module: gvm (Go)
# ============================================================================
macos_latest_stable_go() {
    local use_cn="${1:-false}"
    local dl_json_url="https://go.dev/dl/?mode=json"
    if [ "$use_cn" = "true" ]; then
        dl_json_url="https://golang.google.cn/dl/?mode=json"
    fi

    local ver=""
    ver="$(curl -fsSL --connect-timeout 8 --max-time 15 "$dl_json_url" 2>/dev/null | \
        python3 -c 'import sys, json; data = json.load(sys.stdin); stable = [x["version"] for x in data if x.get("stable")]; print(stable[0] if stable else "")' 2>/dev/null || true)"
    if [ -n "$ver" ]; then
        echo "$ver"
    else
        echo "go1.25.7"
    fi
}

install_gvm_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 gvm (Go 版本管理器)..."
    macos_ensure_brew_env || true

    if [ -s "$HOME/.gvm/scripts/gvm" ]; then
        log_info "跳过 gvm 安装（已存在于 ~/.gvm）"
    else
        local gvm_raw_url="https://raw.githubusercontent.com/moovweb/gvm/master/binscripts/gvm-installer"
        local gvm_installer="${INSTALL_TMPDIR}/install_gvm.sh"
        macos_download_github "$gvm_raw_url" "$gvm_installer" "$use_cn"
        macos_sed_github_mirror "$gvm_installer" "$use_cn"
        chmod +x "$gvm_installer"

        # GVM_NO_UPDATE_PROFILE=1 avoids macOS `finger` lookup in upstream installer;
        # ~/.dev-env-setups/env.sh handles profile loading for both zsh and bash.
        set +u
        if ! env GVM_NO_UPDATE_PROFILE=1 bash "$gvm_installer"; then
            log_warn "gvm 代理克隆失败，回退至官方 GitHub 重试..."
            rm -rf "$HOME/.gvm"
            curl -fsSL "$gvm_raw_url" -o "$gvm_installer"
            chmod +x "$gvm_installer"
            env GVM_NO_UPDATE_PROFILE=1 bash "$gvm_installer"
        fi
        set -u
    fi

    if [ "$use_cn" = "true" ]; then
        if [ -f "$HOME/.gvm/scripts/install" ]; then
            macos_sed_github_mirror "$HOME/.gvm/scripts/install" "$use_cn"
        fi
        export GO111MODULE=on
        export GOPROXY="${MIRROR_GO_PROXY}"
        # gvm appends "/goX.Y.Z.darwin-arm64.tar.gz" so trim trailing slash cleanly
        export GO_BINARY_BASE_URL="${MIRROR_GO_BINARY%/}"
        log_info "Go 模块代理: ${GOPROXY}"
        log_info "Go 二进制镜像: ${GO_BINARY_BASE_URL}"
    fi

    local target_go="${GO_VERSION:-$(macos_latest_stable_go "$use_cn")}"
    case "$target_go" in
        go*) ;;
        *)   target_go="go${target_go}" ;;
    esac

    set +eu
    setup_gvm_env || true
    if [ -x "$HOME/.gvm/gos/${target_go}/bin/go" ]; then
        log_info "跳过 ${target_go} 安装（gvm 已存在）"
    else
        log_info "安装最新稳定版 Go: ${target_go}（binary 模式）..."
        if ! gvm install "$target_go" --binary; then
            log_warn "通过镜像安装 ${target_go} 失败，尝试官方源重试..."
            env -u GO_BINARY_BASE_URL gvm install "$target_go" --binary
        fi
    fi
    gvm use "$target_go" --default
    local gvm_rc=$?
    set -eu
    [ "$gvm_rc" -eq 0 ] || return "$gvm_rc"

    if [ "$use_cn" = "true" ]; then
        go env -w GO111MODULE=on "GOPROXY=${MIRROR_GO_PROXY}" 2>/dev/null || true
    fi

    macos_write_mirrors_env "$use_cn"
    macos_install_shell_hooks
    log_info "Go 环境完成: $(go version)"
}

# ============================================================================
# Module: sdkman (Java + Maven + Gradle)
# Note: SDKMAN requires Zsh or Bash 4+. macOS /bin/bash is 3.2, so execute
# SDKMAN installation and commands via macOS's built-in /bin/zsh.
# ============================================================================
install_sdkman_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 SDKMAN (JDK / Maven / Gradle 版本管理器)..."

    export SDKMAN_DIR="${SDKMAN_DIR:-$HOME/.sdkman}"

    if [ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]; then
        log_info "跳过 SDKMAN 安装（已存在于 ${SDKMAN_DIR}）"
    else
        local sdkman_installer="${INSTALL_TMPDIR}/install_sdkman.sh"
        curl -fsSL "https://get.sdkman.io?rcupdate=false" -o "$sdkman_installer"
        chmod +x "$sdkman_installer"
        /bin/zsh "$sdkman_installer"
    fi

    local sdkman_config="$SDKMAN_DIR/etc/config"
    if [ -f "$sdkman_config" ]; then
        if ! grep -q "sdkman_curl_connect_timeout" "$sdkman_config" 2>/dev/null; then
            cat >> "$sdkman_config" <<'SDKMAN_CONFIG'

# Performance tuning (added by dev-env-setups)
sdkman_curl_connect_timeout=30
sdkman_curl_max_time=600
sdkman_auto_answer=true
sdkman_selfupdate_feature=false
SDKMAN_CONFIG
        fi
    fi

    /bin/zsh -c '
        export SDKMAN_DIR="$1"
        JAVA_VER="$2"
        source "$SDKMAN_DIR/bin/sdkman-init.sh"

        if [ -n "$JAVA_VER" ]; then
            if [ -d "$SDKMAN_DIR/candidates/java/${JAVA_VER}" ]; then
                echo "[INFO]  跳过 Java ${JAVA_VER}（SDKMAN 已安装）" >&2
            else
                echo "[INFO]  安装 Java ${JAVA_VER}..." >&2
                sdk install java "$JAVA_VER" || exit 1
            fi
            sdk default java "$JAVA_VER" || exit 1
            sdk use java "$JAVA_VER" || exit 1
        else
            if [ -x "$SDKMAN_DIR/candidates/java/current/bin/java" ]; then
                echo "[INFO]  跳过 Java（SDKMAN 已安装默认版本: $(readlink "$SDKMAN_DIR/candidates/java/current" 2>/dev/null || echo current)）" >&2
            else
                echo "[INFO]  通过 SDKMAN 安装最新默认 LTS JDK..." >&2
                sdk install java || exit 1
            fi
        fi

        if [ -x "$SDKMAN_DIR/candidates/maven/current/bin/mvn" ]; then
            echo "[INFO]  跳过 Maven（SDKMAN 已安装）" >&2
        else
            echo "[INFO]  通过 SDKMAN 安装最新 Maven..." >&2
            sdk install maven || echo "[WARN]  SDKMAN 安装 Maven 失败，将保留 Homebrew Maven" >&2
        fi

        if [ -x "$SDKMAN_DIR/candidates/gradle/current/bin/gradle" ]; then
            echo "[INFO]  跳过 Gradle（SDKMAN 已安装）" >&2
        else
            echo "[INFO]  通过 SDKMAN 安装最新 Gradle..." >&2
            sdk install gradle || echo "[WARN]  SDKMAN 安装 Gradle 失败" >&2
        fi
    ' _ "$SDKMAN_DIR" "${JAVA_VERSION:-}"

    macos_prepend_path "$SDKMAN_DIR/candidates/gradle/current/bin"
    macos_prepend_path "$SDKMAN_DIR/candidates/maven/current/bin"
    macos_prepend_path "$SDKMAN_DIR/candidates/java/current/bin"
    macos_install_shell_hooks
    log_info "Java 环境完成: $(java -version 2>&1 | head -1)"
}

# ============================================================================
# Module: code-server
# ============================================================================
install_code_server_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 code-server..."
    macos_ensure_brew_env || { log_error "需要 Homebrew，请先运行 base 模块"; return 1; }
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    macos_brew_ensure "code-server" "true"

    if command_exists code-server; then
        export EXTENSIONS_GALLERY='{"serviceUrl": "https://marketplace.visualstudio.com/_apis/public/gallery", "itemUrl": "https://marketplace.visualstudio.com/items"}'
        if code-server --list-extensions 2>/dev/null | grep -qE '^github\.copilot(@|$)'; then
            log_info "跳过 GitHub Copilot 扩展（已安装）"
        else
            log_info "安装 GitHub Copilot 扩展..."
            code-server --install-extension github.copilot --force || \
                log_warn "GitHub Copilot 扩展安装失败（可稍后手动安装）"
        fi
    fi

    log_info "code-server 完成: $(code-server --version 2>&1 | head -1)"
}

# ============================================================================
# Module: chsrc
# ============================================================================
install_chsrc_macos() {
    local use_cn="${1:-false}"

    log_step "安装/检查 chsrc (全平台换源工具)..."
    macos_ensure_brew_env || true
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    if command_exists chsrc; then
        if macos_brew_formula_installed "chsrc"; then
            macos_brew_ensure "chsrc" "true"
        else
            log_info "跳过 chsrc 安装（已安装: $(chsrc --version 2>&1 | head -1)）"
        fi
    elif command_exists brew; then
        macos_brew_ensure "chsrc" "false"
    else
        curl -fsSL "https://chsrc.run/posix" -o "${INSTALL_TMPDIR}/install_chsrc.sh"
        bash "${INSTALL_TMPDIR}/install_chsrc.sh"
    fi

    log_info "chsrc 完成: $(chsrc --version 2>&1 | head -1)"
}

# ============================================================================
# Module: xcmd
# ============================================================================
install_xcmd_macos() {
    log_step "安装/检查 x-cmd (Shell 工具集合)..."

    if [ -d "$HOME/.x-cmd.root" ] && [ -f "$HOME/.x-cmd.root/X" ]; then
        log_info "跳过 x-cmd 安装（已存在于 ~/.x-cmd.root）"
    else
        curl -fsSL "https://get.x-cmd.com" -o "${INSTALL_TMPDIR}/install_xcmd.sh"
        chmod +x "${INSTALL_TMPDIR}/install_xcmd.sh"
        bash "${INSTALL_TMPDIR}/install_xcmd.sh"
    fi

    macos_install_shell_hooks
    log_info "x-cmd 完成"
}

# ============================================================================
# Module: rbenv (Ruby)
# ============================================================================
install_rbenv_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 rbenv (Ruby 版本管理器)..."
    macos_ensure_brew_env || { log_error "需要 Homebrew，请先运行 base 模块"; return 1; }
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    macos_brew_ensure "rbenv" "true"
    macos_brew_ensure "ruby-build" "true"
    macos_brew_ensure "openssl@3" "false"
    macos_brew_ensure "readline" "false"
    macos_brew_ensure "libyaml" "false"
    macos_brew_ensure "gmp" "false"

    export RBENV_ROOT="${RBENV_ROOT:-$HOME/.rbenv}"
    macos_prepend_path "$RBENV_ROOT/shims"
    macos_prepend_path "$RBENV_ROOT/bin"
    eval "$(rbenv init - bash)"

    # Pick latest stable Ruby (3.x / 4.x) listed by ruby-build
    local latest_ruby
    latest_ruby="${RUBY_VERSION:-$(rbenv install -l 2>/dev/null | grep -E '^[[:space:]]*[34]\.[0-9]+\.[0-9]+$' | xargs -n1 | sort -V | tail -1)}"
    if [ -z "$latest_ruby" ]; then
        latest_ruby="3.4.4"
    fi

    if rbenv versions --bare 2>/dev/null | grep -qx "$latest_ruby"; then
        log_info "跳过 Ruby ${latest_ruby} 编译（rbenv 已安装）"
    else
        log_info "编译安装最新稳定版 Ruby ${latest_ruby}（Apple Silicon 约 2-3 分钟）..."
        local openssl_dir libyaml_dir readline_dir gmp_dir
        openssl_dir="$(brew --prefix openssl@3)"
        libyaml_dir="$(brew --prefix libyaml)"
        readline_dir="$(brew --prefix readline)"
        gmp_dir="$(brew --prefix gmp)"

        export RUBY_CONFIGURE_OPTS="--with-openssl-dir=${openssl_dir} --with-libyaml-dir=${libyaml_dir} --with-readline-dir=${readline_dir} --with-gmp-dir=${gmp_dir} --disable-install-doc"
        export MAKE_OPTS="-j$(macos_cpu_count)"
        # Apple CLT clang may warn about missing /usr/local/lib on Apple Silicon,
        # which causes Ruby configure's LDFLAGS check to reject valid flags.
        local ruby_ldflags="${LDFLAGS:-}"
        if [ ! -d /usr/local/lib ]; then
            ruby_ldflags="${ruby_ldflags:+${ruby_ldflags} }-Wl,-w"
        fi

        # Only pass RUBY_BUILD_MIRROR_URL if reachable; otherwise let ruby-build use cache.ruby-lang.org directly
        local rb_mirror=""
        if [ "$use_cn" = "true" ] && [ -n "${MIRROR_RUBY_BUILD:-}" ]; then
            if curl -fsSI --connect-timeout 4 --max-time 6 "${MIRROR_RUBY_BUILD}/" >/dev/null 2>&1; then
                rb_mirror="${MIRROR_RUBY_BUILD}"
                log_info "Ruby 源码镜像可用: ${rb_mirror}"
            else
                log_warn "Ruby 源码镜像不可用 (${MIRROR_RUBY_BUILD})，使用官方源编译"
            fi
        fi

        if [ -n "$rb_mirror" ]; then
            LDFLAGS="$ruby_ldflags" RUBY_BUILD_MIRROR_URL="$rb_mirror" rbenv install -s "$latest_ruby"
        else
            LDFLAGS="$ruby_ldflags" env -u RUBY_BUILD_MIRROR_URL rbenv install -s "$latest_ruby"
        fi
    fi

    rbenv global "$latest_ruby"
    rbenv rehash

    if [ "$use_cn" = "true" ]; then
        local gem_mirror
        gem_mirror="$(macos_resolve_rubygems_mirror || true)"
        if [ -n "$gem_mirror" ]; then
            log_info "配置 RubyGems 国内镜像: ${gem_mirror}"
            gem sources --add "$gem_mirror" --remove https://rubygems.org/ 2>/dev/null || true
            if command_exists bundle; then
                bundle config set --global mirror.https://rubygems.org "$gem_mirror" 2>/dev/null || true
            fi
        else
            log_warn "RubyGems 国内镜像暂不可达，保留默认官方源"
        fi
    fi

    if ! command_exists bundle; then
        gem install bundler --no-document
        rbenv rehash
    fi
    if [ "$use_cn" = "true" ]; then
        local gem_mirror_after
        gem_mirror_after="$(macos_resolve_rubygems_mirror || true)"
        if [ -n "$gem_mirror_after" ] && command_exists bundle; then
            bundle config set --global mirror.https://rubygems.org "$gem_mirror_after" 2>/dev/null || true
        fi
    fi

    macos_install_shell_hooks
    log_info "Ruby 环境完成: $(ruby --version) / $(bundle --version)"
}

# ============================================================================
# Module: phpbrew (PHP + Composer + phpbrew)
# ============================================================================
install_phpbrew_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 PHP + Composer + phpbrew..."
    macos_ensure_brew_env || { log_error "需要 Homebrew，请先运行 base 模块"; return 1; }
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    macos_brew_ensure "php" "true"
    macos_brew_ensure "composer" "true"
    macos_brew_ensure "phpbrew" "true"

    if [ ! -f "$HOME/.phpbrew/bashrc" ]; then
        log_info "初始化 phpbrew..."
        phpbrew init >/dev/null 2>&1 || log_warn "phpbrew init 返回非零（不影响已安装 PHP 使用）"
    fi

    if [ "$use_cn" = "true" ]; then
        log_info "配置 Composer 国内镜像: ${MIRROR_COMPOSER}"
        composer config -g repo.packagist composer "${MIRROR_COMPOSER}"
    fi

    macos_install_shell_hooks
    log_info "PHP 环境完成: $(php --version | head -1) / $(composer --version 2>&1 | head -1)"
}

# ============================================================================
# Module: luaenv (Lua + LuaRocks)
# ============================================================================
install_luaenv_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 luaenv (Lua 版本管理器 + LuaRocks)..."
    macos_ensure_brew_env || true

    export LUAENV_ROOT="${LUAENV_ROOT:-$HOME/.luaenv}"

    if [ ! -d "$LUAENV_ROOT" ]; then
        macos_git_clone_github "https://github.com/cehoffman/luaenv.git" "$LUAENV_ROOT" "$use_cn"
    else
        log_info "跳过 luaenv 克隆（已存在于 ${LUAENV_ROOT}）"
    fi

    if [ ! -d "$LUAENV_ROOT/plugins/lua-build" ]; then
        mkdir -p "$LUAENV_ROOT/plugins"
        macos_git_clone_github "https://github.com/cehoffman/lua-build.git" "$LUAENV_ROOT/plugins/lua-build" "$use_cn"
    fi

    macos_prepend_path "$LUAENV_ROOT/shims"
    macos_prepend_path "$LUAENV_ROOT/bin"
    eval "$(luaenv init -)"

    local lua_version
    lua_version="$(luaenv install -l 2>/dev/null | grep -E '^[[:space:]]*5\.4\.[0-9]+$' | xargs -n1 | sort -V | tail -1 || true)"
    if [ -z "$lua_version" ]; then
        lua_version="5.4.7"
    fi

    if luaenv versions --bare 2>/dev/null | grep -qx "$lua_version"; then
        log_info "跳过 Lua ${lua_version} 安装（luaenv 已存在）"
    else
        log_info "编译安装 Lua ${lua_version}..."
        luaenv install "$lua_version"
    fi
    luaenv global "$lua_version"
    luaenv rehash

    local lua_prefix="$LUAENV_ROOT/versions/${lua_version}"
    if [ -x "${lua_prefix}/bin/luarocks" ]; then
        log_info "跳过 LuaRocks 安装（已存在于 ${lua_prefix}/bin/luarocks）"
    else
        log_info "编译安装 LuaRocks..."
        local luarocks_version="3.11.1"
        local luarocks_url="https://luarocks.org/releases/luarocks-${luarocks_version}.tar.gz"
        curl -fsSL --retry 3 -o "${INSTALL_TMPDIR}/luarocks.tar.gz" "$luarocks_url"
        rm -rf "${INSTALL_TMPDIR}/luarocks-${luarocks_version}"
        tar -xzf "${INSTALL_TMPDIR}/luarocks.tar.gz" -C "${INSTALL_TMPDIR}/"
        (
            cd "${INSTALL_TMPDIR}/luarocks-${luarocks_version}"
            ./configure --prefix="${lua_prefix}" \
                --with-lua="${lua_prefix}" \
                --lua-suffix=""
            make -j"$(macos_cpu_count)"
            make install
        )
        luaenv rehash
    fi

    macos_install_shell_hooks
    log_info "Lua 环境完成: $(lua -v) / $(luarocks --version | head -1)"
}

# ============================================================================
# Module: rig (R)
# ============================================================================
install_rig_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 rig (R 版本管理器) 与最新稳定版 R..."
    macos_ensure_brew_env || { log_error "需要 Homebrew，请先运行 base 模块"; return 1; }
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    # Note: Homebrew core formula is `r-rig` (not `rig`, which is Random Identity Generator)
    macos_brew_ensure "r-rig" "true"

    if command_exists Rscript; then
        log_info "跳过 R 安装（已安装: $(Rscript --version 2>&1 | head -1)）"
    else
        # `rig add release` on macOS installs CRAN's .pkg into /Library/Frameworks/R.framework via sudo.
        # Use it automatically when passwordless sudo is available; otherwise install bottled Homebrew R
        # so unattended setup never blocks on a password prompt.
        local rig_installed_r="false"
        if sudo -n true 2>/dev/null; then
            log_info "通过 rig 安装最新稳定版 R（CRAN macOS Framework）..."
            if rig add release && rig default release; then
                rig_installed_r="true"
            else
                log_warn "rig add release 未完成，回退至 Homebrew 预编译 R..."
            fi
        else
            log_info "未检测到免密 sudo，使用 Homebrew 预编译最新稳定版 R（如需用 rig 管理多版本，可运行 'sudo rig add release'）..."
        fi

        if [ "$rig_installed_r" != "true" ]; then
            macos_brew_ensure "r" "true"
        fi
    fi

    if [ "$use_cn" = "true" ]; then
        macos_configure_cran_mirror "$HOME/.Rprofile"
    fi

    log_info "R 环境完成: $(rig --version 2>&1 | head -1) / $(Rscript --version 2>&1 | head -1)"
}

# ============================================================================
# Module: sqlite3
# ============================================================================
install_sqlite3_macos() {
    local use_cn="${1:-false}"

    log_step "安装/升级 SQLite3 (Homebrew 最新版)..."
    macos_ensure_brew_env || { log_error "需要 Homebrew，请先运行 base 模块"; return 1; }
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    macos_brew_ensure "sqlite" "true"
    local sqlite_bin
    sqlite_bin="$(brew --prefix sqlite)/bin"
    macos_prepend_path "$sqlite_bin"

    macos_install_shell_hooks
    log_info "SQLite3 完成: $(sqlite3 --version)"
}

# ============================================================================
# Module: perl (Homebrew latest Perl + cpanm + plenv/perl-build)
# ============================================================================
install_perl_macos() {
    local use_cn="${1:-false}"

    log_step "安装/配置 Perl (Homebrew 最新版 + cpanm + plenv)..."
    macos_ensure_brew_env || { log_error "需要 Homebrew，请先运行 base 模块"; return 1; }
    [ "$use_cn" = "true" ] && macos_apply_homebrew_mirrors

    macos_brew_ensure "perl" "true"
    macos_brew_ensure "cpanminus" "true"
    macos_brew_ensure "plenv" "true"
    macos_brew_ensure "perl-build" "true"

    mkdir -p "$HOME/.plenv"
    macos_write_mirrors_env "$use_cn"
    macos_install_shell_hooks

    log_info "Perl 完成: $(perl -e 'print $^V') / $(cpanm --version | head -1) / $(plenv --version)"
}

# ============================================================================
# macOS Module Dispatch & Verification
# ============================================================================
run_install_macos() {
    local module="$1"
    local use_cn="$2"

    case "$module" in
        base)        install_base_macos "$use_cn" ;;
        docker)      install_docker_macos "$use_cn" ;;
        uv)          install_uv_macos "$use_cn" ;;
        nvm)         install_nvm_macos "$use_cn" ;;
        rustup)      install_rustup_macos "$use_cn" ;;
        gvm)         install_gvm_macos "$use_cn" ;;
        sdkman)      install_sdkman_macos "$use_cn" ;;
        code-server) install_code_server_macos "$use_cn" ;;
        chsrc)       install_chsrc_macos "$use_cn" ;;
        xcmd)        install_xcmd_macos "$use_cn" ;;
        rbenv)       install_rbenv_macos "$use_cn" ;;
        phpbrew)     install_phpbrew_macos "$use_cn" ;;
        luaenv)      install_luaenv_macos "$use_cn" ;;
        rig)         install_rig_macos "$use_cn" ;;
        sqlite3)     install_sqlite3_macos "$use_cn" ;;
        perl)        install_perl_macos "$use_cn" ;;
        *)           log_error "未知模块: $module"; return 1 ;;
    esac
}

verify_module_macos() {
    local module="$1"
    macos_ensure_brew_env >/dev/null 2>&1 || true

    case "$module" in
        base)
            xcode-select -p >/dev/null 2>&1 && command_exists brew && \
            command_exists clang && command_exists make && command_exists cmake && command_exists git
            ;;
        docker)
            command_exists colima && command_exists docker && \
            docker compose version >/dev/null 2>&1 && docker buildx version >/dev/null 2>&1
            ;;
        uv)
            command_exists uv && uv python find 3.11 >/dev/null 2>&1
            ;;
        nvm)
            set +u; setup_nvm_env; set -u
            command_exists nvm && command_exists node && command_exists npm && \
            command_exists tsc && command_exists bun && command_exists yarn && command_exists pnpm
            ;;
        rustup)
            local brew_prefix
            brew_prefix="$(macos_brew_prefix)"
            macos_prepend_path "${brew_prefix}/opt/rustup/bin"
            macos_prepend_path "$HOME/.cargo/bin"
            command_exists rustup && command_exists rustc && command_exists cargo && \
            rustup toolchain list 2>/dev/null | grep -q '^stable-'
            ;;
        gvm)
            local gvm_ok=1
            set +eu
            setup_gvm_env || true
            if command_exists gvm && command_exists go && [ -n "$(gvm list 2>/dev/null | grep 'go1\.' || true)" ]; then
                gvm_ok=0
            fi
            set -eu
            return "$gvm_ok"
            ;;
        sdkman)
            /bin/zsh -c '
                export SDKMAN_DIR="${SDKMAN_DIR:-$HOME/.sdkman}"
                [ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ] && source "$SDKMAN_DIR/bin/sdkman-init.sh"
                command -v sdk >/dev/null 2>&1 && \
                [ -x "$SDKMAN_DIR/candidates/java/current/bin/java" ] && \
                [ -x "$SDKMAN_DIR/candidates/java/current/bin/javac" ]
            '
            ;;
        code-server)
            command_exists code-server
            ;;
        chsrc)
            command_exists chsrc
            ;;
        xcmd)
            [ -d "$HOME/.x-cmd.root" ] && [ -f "$HOME/.x-cmd.root/X" ]
            ;;
        rbenv)
            export RBENV_ROOT="${RBENV_ROOT:-$HOME/.rbenv}"
            macos_prepend_path "$RBENV_ROOT/shims"
            macos_prepend_path "$RBENV_ROOT/bin"
            command_exists rbenv && [ -n "$(rbenv versions --bare 2>/dev/null || true)" ] && \
            command_exists ruby && command_exists gem && command_exists bundle
            ;;
        phpbrew)
            command_exists phpbrew && command_exists php && command_exists composer
            ;;
        luaenv)
            export LUAENV_ROOT="${LUAENV_ROOT:-$HOME/.luaenv}"
            macos_prepend_path "$LUAENV_ROOT/shims"
            macos_prepend_path "$LUAENV_ROOT/bin"
            command_exists luaenv && [ -n "$(luaenv versions --bare 2>/dev/null || true)" ] && \
            command_exists lua && command_exists luarocks
            ;;
        rig)
            command_exists rig && command_exists Rscript
            ;;
        sqlite3)
            local sqlite_bin
            sqlite_bin="$(macos_brew_prefix)/opt/sqlite/bin"
            macos_prepend_path "$sqlite_bin"
            command_exists sqlite3
            ;;
        perl)
            command_exists perl && command_exists cpanm && command_exists plenv
            ;;
        *)
            return 1
            ;;
    esac
}
