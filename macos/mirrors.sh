#!/bin/bash
# macOS China mirror configuration and resilient download helpers.
# Compatible with macOS /bin/bash (3.2+).

MIRROR_HOMEBREW_BASE="${MIRROR_HOMEBREW_BASE:-https://mirrors.tuna.tsinghua.edu.cn}"
MIRROR_CRAN="${MIRROR_CRAN:-https://mirrors.tuna.tsinghua.edu.cn/CRAN/}"
MIRROR_CPAN="${MIRROR_CPAN:-https://mirrors.tuna.tsinghua.edu.cn/CPAN/}"
MIRROR_COMPOSER="${MIRROR_COMPOSER:-https://mirrors.aliyun.com/composer/}"
MIRROR_MACOS_RUBYGEMS_FALLBACK="https://mirrors.tuna.tsinghua.edu.cn/rubygems/"

# Fallback China GitHub proxies tried when MIRROR_FOR_GITHUB is unreachable.
MACOS_GITHUB_PROXY_FALLBACKS=(
    "https://gh-proxy.com"
    "https://ghproxy.net"
    "https://gh.llkk.cc"
    "https://gh.ddlc.top"
)

MACOS_GITHUB_PROXY_RESOLVED="false"
MACOS_ACTIVE_GITHUB_PROXY=""

# Probe a prefix-style GitHub proxy with a tiny raw file.
macos_probe_github_proxy() {
    local proxy="$1"
    [ -n "$proxy" ] || return 1
    local probe_url="${proxy}/https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh"
    curl -fsSL --connect-timeout 4 --max-time 8 -o /dev/null "$probe_url" 2>/dev/null
}

# Resolve a working China GitHub proxy once per run (cached on disk so subshells share it).
# Respects --cn-github-proxy direct (MIRROR_FOR_GITHUB="").
macos_resolve_github_proxy() {
    local cache_file="${INSTALL_TMPDIR:-/tmp/dev-env-setups}/active_github_proxy_${$}"
    # Share cache across subshells via a run-scoped file in INSTALL_TMPDIR
    if [ -n "${DEV_ENV_PROXY_CACHE:-}" ] && [ -f "$DEV_ENV_PROXY_CACHE" ]; then
        cat "$DEV_ENV_PROXY_CACHE"
        return 0
    fi
    if [ "$MACOS_GITHUB_PROXY_RESOLVED" = "true" ]; then
        echo "$MACOS_ACTIVE_GITHUB_PROXY"
        return 0
    fi

    MACOS_GITHUB_PROXY_RESOLVED="true"
    local resolved=""

    if [ -z "${MIRROR_FOR_GITHUB:-}" ]; then
        resolved=""
    elif macos_probe_github_proxy "$MIRROR_FOR_GITHUB"; then
        resolved="$MIRROR_FOR_GITHUB"
        log_info "GitHub 代理可用: ${resolved}"
    else
        log_warn "默认 GitHub 代理不可达 (${MIRROR_FOR_GITHUB})，尝试备用国内代理..."
        local candidate
        for candidate in "${MACOS_GITHUB_PROXY_FALLBACKS[@]}"; do
            if [ "$candidate" = "$MIRROR_FOR_GITHUB" ]; then
                continue
            fi
            if macos_probe_github_proxy "$candidate"; then
                resolved="$candidate"
                log_info "已切换至可用国内 GitHub 代理: ${resolved}"
                break
            fi
        done
        if [ -z "$resolved" ]; then
            log_warn "所有国内 GitHub 代理均不可达，将回退至 GitHub 官方地址"
        fi
    fi

    MACOS_ACTIVE_GITHUB_PROXY="$resolved"
    if [ -n "${DEV_ENV_PROXY_CACHE:-}" ]; then
        mkdir -p "$(dirname "$DEV_ENV_PROXY_CACHE")"
        printf '%s' "$resolved" > "$DEV_ENV_PROXY_CACHE"
    fi
    echo "$resolved"
    return 0
}

macos_github_url() {
    local url="$1"
    local use_cn="${2:-false}"

    if [ "$use_cn" != "true" ]; then
        echo "$url"
        return 0
    fi

    local proxy
    proxy="$(macos_resolve_github_proxy)"
    if [ -z "$proxy" ]; then
        echo "$url"
        return 0
    fi

    local result="$url"
    result="${result//https:\/\/github.com/${proxy}/https://github.com}"
    result="${result//https:\/\/raw.githubusercontent.com/${proxy}/https://raw.githubusercontent.com}"
    echo "$result"
}

macos_sed_github_mirror() {
    local file="$1"
    local use_cn="${2:-false}"

    [ "$use_cn" = "true" ] || return 0
    local proxy
    proxy="$(macos_resolve_github_proxy)"
    [ -n "$proxy" ] || return 0

    sed_in_place "s|https://github\.com|${proxy}/https://github.com|g" "$file"
    sed_in_place "s|https://raw\.githubusercontent\.com|${proxy}/https://raw.githubusercontent.com|g" "$file"
}

# Download a GitHub URL via China proxy first, falling back to direct official URL.
macos_download_github() {
    local raw_url="$1"
    local dest="$2"
    local use_cn="${3:-false}"

    local target_url
    target_url="$(macos_github_url "$raw_url" "$use_cn")"

    if curl -fsSL --connect-timeout 15 --max-time 300 --retry 2 "$target_url" -o "$dest"; then
        return 0
    fi

    if [ "$target_url" != "$raw_url" ]; then
        log_warn "代理下载失败，回退至官方地址: ${raw_url}"
        curl -fsSL --connect-timeout 15 --max-time 300 --retry 2 "$raw_url" -o "$dest"
        return $?
    fi
    return 1
}

# Clone a GitHub repo via China proxy first, falling back to direct official URL.
macos_git_clone_github() {
    local raw_url="$1"
    local dest="$2"
    local use_cn="${3:-false}"

    local target_url
    target_url="$(macos_github_url "$raw_url" "$use_cn")"

    if git clone --depth=1 "$target_url" "$dest"; then
        return 0
    fi

    if [ "$target_url" != "$raw_url" ]; then
        rm -rf "$dest"
        log_warn "代理克隆失败，回退至官方地址: ${raw_url}"
        git clone --depth=1 "$raw_url" "$dest"
        return $?
    fi
    return 1
}

# Resolve a working RubyGems China mirror (gems.ruby-china.com can fail TLS on macOS).
macos_resolve_rubygems_mirror() {
    local primary="${MIRROR_RUBYGEMS_SOURCE:-$MIRROR_MACOS_RUBYGEMS_FALLBACK}"
    local candidates=("$primary" "https://mirrors.tuna.tsinghua.edu.cn/rubygems/" "https://mirrors.aliyun.com/rubygems/")
    local url
    for url in "${candidates[@]}"; do
        [ -n "$url" ] || continue
        if curl -fsSI --connect-timeout 5 --max-time 10 "$url" >/dev/null 2>&1; then
            echo "$url"
            return 0
        fi
    done
    echo ""
    return 1
}

# Export Homebrew China mirror env vars in the current process.
macos_apply_homebrew_mirrors() {
    local base="${MIRROR_HOMEBREW_BASE%/}"
    # Preserve an existing custom Homebrew mirror if already set in the user's env
    # unless MIRROR_HOMEBREW_EXPLICIT=true.
    if [ "${MIRROR_HOMEBREW_EXPLICIT:-false}" = "true" ] || [ -z "${HOMEBREW_API_DOMAIN:-}" ]; then
        export HOMEBREW_BREW_GIT_REMOTE="${base}/git/homebrew/brew.git"
        export HOMEBREW_CORE_GIT_REMOTE="${base}/git/homebrew/homebrew-core.git"
        export HOMEBREW_API_DOMAIN="${base}/homebrew-bottles/api"
        export HOMEBREW_BOTTLE_DOMAIN="${base}/homebrew-bottles"
    fi
    export HOMEBREW_INSTALL_FROM_API=1
}

# Write idempotent Cargo sparse-index China mirror config (~/.cargo/config.toml).
# Preserves any user-managed [source.crates-io] block that lacks our marker.
macos_configure_cargo_mirror() {
    local config_path="${1:-$HOME/.cargo/config.toml}"
    local cargo_dir
    cargo_dir="$(dirname "$config_path")"
    mkdir -p "$cargo_dir"

    local registry_name="${MIRROR_CARGO_REGISTRY:-rsproxy}"
    local registry_url=""
    case "$registry_name" in
        rsproxy) registry_url="sparse+https://rsproxy.cn/index/" ;;
        tuna)    registry_url="sparse+https://mirrors.tuna.tsinghua.edu.cn/crates.io-index/" ;;
        ustc)    registry_url="sparse+https://mirrors.ustc.edu.cn/crates.io-index/" ;;
        sjtu)    registry_url="sparse+https://mirrors.sjtug.sjtu.edu.cn/git/crates.io-index/" ;;
        aliyun)  registry_url="sparse+https://mirrors.aliyun.com/crates.io-index/" ;;
        *)
            log_warn "未知 Cargo 镜像 '${registry_name}'，使用 rsproxy"
            registry_url="sparse+https://rsproxy.cn/index/"
            ;;
    esac

    local begin_marker="# dev-env-setups cargo mirror BEGIN"
    local end_marker="# dev-env-setups cargo mirror END"

    if [ -f "$config_path" ]; then
        if ! grep -qF "$begin_marker" "$config_path" 2>/dev/null; then
            if grep -q '\[source\.crates-io\]' "$config_path" 2>/dev/null; then
                log_info "检测到已有 Cargo 镜像配置，保留现有 ${config_path}"
                return 0
            fi
        else
            # Strip previous managed block before rewriting
            local tmp_file="${config_path}.tmp.$$"
            awk -v b="$begin_marker" -v e="$end_marker" '
                $0 == b { skip = 1; next }
                $0 == e { skip = 0; next }
                !skip { print }
            ' "$config_path" > "$tmp_file"
            mv "$tmp_file" "$config_path"
        fi
    fi

    cat >> "$config_path" <<EOF

${begin_marker}
[source.crates-io]
replace-with = 'dev-env-mirror'

[source.dev-env-mirror]
registry = '${registry_url}'

[registries.dev-env-mirror]
index = '${registry_url}'
${end_marker}
EOF
    log_info "Cargo 镜像已配置 (${registry_name}: ${registry_url})"
}

# Write idempotent CRAN China mirror configuration to ~/.Rprofile.
macos_configure_cran_mirror() {
    local rprofile="${1:-$HOME/.Rprofile}"
    local begin_marker="# dev-env-setups CRAN mirror BEGIN"
    local end_marker="# dev-env-setups CRAN mirror END"

    if [ -f "$rprofile" ] && grep -qF "$begin_marker" "$rprofile" 2>/dev/null; then
        local tmp_file="${rprofile}.tmp.$$"
        awk -v b="$begin_marker" -v e="$end_marker" '
            $0 == b { skip = 1; next }
            $0 == e { skip = 0; next }
            !skip { print }
        ' "$rprofile" > "$tmp_file"
        mv "$tmp_file" "$rprofile"
    fi

    cat >> "$rprofile" <<EOF

${begin_marker}
options(repos = c(CRAN = "${MIRROR_CRAN}"))
${end_marker}
EOF
    log_info "R CRAN 镜像已配置: ${MIRROR_CRAN}"
}

# Persist China mirror environment variables into ~/.dev-env-setups/mirrors.sh.
macos_write_mirrors_env() {
    local use_cn="${1:-false}"
    mkdir -p "$DEV_ENV_HOME"

    if [ "$use_cn" != "true" ]; then
        return 0
    fi

    local active_gh_proxy=""
    active_gh_proxy="$(macos_resolve_github_proxy)"
    local brew_base="${MIRROR_HOMEBREW_BASE%/}"

    cat > "$DEV_ENV_MIRRORS_SCRIPT" <<EOF
# China Mirror Configuration (managed by dev-env-setups for macOS)
export HOMEBREW_INSTALL_FROM_API=1
export HOMEBREW_BREW_GIT_REMOTE="\${HOMEBREW_BREW_GIT_REMOTE:-${brew_base}/git/homebrew/brew.git}"
export HOMEBREW_CORE_GIT_REMOTE="\${HOMEBREW_CORE_GIT_REMOTE:-${brew_base}/git/homebrew/homebrew-core.git}"
export HOMEBREW_API_DOMAIN="\${HOMEBREW_API_DOMAIN:-${brew_base}/homebrew-bottles/api}"
export HOMEBREW_BOTTLE_DOMAIN="\${HOMEBREW_BOTTLE_DOMAIN:-${brew_base}/homebrew-bottles}"

export MIRROR_FOR_GITHUB="${active_gh_proxy}"
export UV_DEFAULT_INDEX="${MIRROR_PYPI_INDEX}"
export NVM_NODEJS_ORG_MIRROR="${MIRROR_NODE}"
export RUSTUP_DIST_SERVER="${MIRROR_RUSTUP_DIST}"
export RUSTUP_UPDATE_ROOT="${MIRROR_RUSTUP_UPDATE}"
export GO111MODULE=on
export GOPROXY="${MIRROR_GO_PROXY}"
export GO_BINARY_BASE_URL="${MIRROR_GO_BINARY}"
export RUBY_BUILD_MIRROR_URL="${MIRROR_RUBY_BUILD}"
export PERL_CPANM_OPT="--mirror ${MIRROR_CPAN}"
EOF

    if [ -n "$active_gh_proxy" ]; then
        cat >> "$DEV_ENV_MIRRORS_SCRIPT" <<EOF
export UV_INSTALLER_GHE_BASE_URL="${active_gh_proxy}/https://github.com"
export UV_PYTHON_INSTALL_MIRROR="${active_gh_proxy}/https://github.com/indygreg/python-build-standalone/releases/download"
EOF
    fi
}
