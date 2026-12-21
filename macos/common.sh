#!/bin/bash
# macOS shared helpers, Homebrew management, and shell environment persistence.
# Compatible with macOS /bin/bash (3.2+) and zsh (for generated env.sh).

DEV_ENV_HOME="${DEV_ENV_HOME:-$HOME/.dev-env-setups}"
DEV_ENV_SCRIPT="${DEV_ENV_HOME}/env.sh"
DEV_ENV_MIRRORS_SCRIPT="${DEV_ENV_HOME}/mirrors.sh"

macos_arch() {
    uname -m
}

macos_cpu_count() {
    sysctl -n hw.ncpu 2>/dev/null || echo 4
}

macos_brew_bin() {
    if command_exists brew; then
        command -v brew
    elif [ -x /opt/homebrew/bin/brew ]; then
        echo "/opt/homebrew/bin/brew"
    elif [ -x /usr/local/bin/brew ]; then
        echo "/usr/local/bin/brew"
    else
        return 1
    fi
}

macos_brew_prefix() {
    local brew_bin=""
    if brew_bin="$(macos_brew_bin 2>/dev/null)"; then
        "$brew_bin" --prefix
    elif [ "$(macos_arch)" = "arm64" ]; then
        echo "/opt/homebrew"
    else
        echo "/usr/local"
    fi
}

macos_ensure_brew_env() {
    local brew_bin=""
    if brew_bin="$(macos_brew_bin 2>/dev/null)"; then
        eval "$("$brew_bin" shellenv)"
        return 0
    fi
    return 1
}

macos_brew_formula_installed() {
    local formula="$1"
    brew list --formula --versions "$formula" >/dev/null 2>&1
}

macos_brew_formula_outdated() {
    local formula="$1"
    local out
    out="$(HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew outdated --quiet --formula "$formula" 2>/dev/null || true)"
    [ -n "$out" ]
}

# Install a Homebrew formula if missing; optionally upgrade if outdated.
# Usage: macos_brew_ensure <formula> [upgrade_if_outdated: true|false]
macos_brew_ensure() {
    local formula="$1"
    local upgrade="${2:-false}"

    if macos_brew_formula_installed "$formula"; then
        if [ "$upgrade" = "true" ] && macos_brew_formula_outdated "$formula"; then
            log_info "升级 Homebrew 包: ${formula}"
            HOMEBREW_NO_ASK=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 NONINTERACTIVE=1 brew upgrade "$formula"
        else
            log_info "跳过已安装的 Homebrew 包: ${formula}"
        fi
    else
        log_info "安装 Homebrew 包: ${formula}"
        HOMEBREW_NO_ASK=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 NONINTERACTIVE=1 brew install "$formula"
    fi
}

# Prepend a directory to PATH in the current shell if it exists and is not already first.
macos_prepend_path() {
    local dir="$1"
    [ -d "$dir" ] || return 0
    case ":${PATH}:" in
        ":${dir}:"*) return 0 ;;
        *) export PATH="${dir}:${PATH}" ;;
    esac
}

# Write the unified managed shell environment (~/.dev-env-setups/env.sh).
# Loaded by both zsh and bash login/interactive shells so version managers
# consistently take precedence over macOS system and raw Homebrew runtimes.
macos_write_managed_env() {
    local brew_prefix
    brew_prefix="$(macos_brew_prefix)"

    mkdir -p "$DEV_ENV_HOME"

    cat > "$DEV_ENV_SCRIPT" <<EOF
# Managed by dev-env-setups (macOS). Do not edit directly; re-run setup.sh to update.

if [ -n "\${_DEV_ENV_SETUPS_SOURCED:-}" ]; then
    return 0 2>/dev/null || true
fi
_DEV_ENV_SETUPS_SOURCED=1

_dev_env_had_nounset=0
case "\$-" in
    *u*) _dev_env_had_nounset=1; set +u ;;
esac

_dev_env_prepend_path() {
    [ -d "\$1" ] || return 0
    case ":\${PATH}:" in
        ":\$1:"*) ;;
        *) PATH="\$1:\${PATH}" ;;
    esac
}

# 1. Load China mirror configuration if present
if [ -f "\$HOME/.dev-env-setups/mirrors.sh" ]; then
    . "\$HOME/.dev-env-setups/mirrors.sh"
fi

# 2. Initialize Homebrew
if [ -x "${brew_prefix}/bin/brew" ]; then
    eval "\$(${brew_prefix}/bin/brew shellenv)"
elif [ -x "/opt/homebrew/bin/brew" ]; then
    eval "\$(/opt/homebrew/bin/brew shellenv)"
elif [ -x "/usr/local/bin/brew" ]; then
    eval "\$(/usr/local/bin/brew shellenv)"
fi

_DEV_ENV_BREW_PREFIX="\${HOMEBREW_PREFIX:-${brew_prefix}}"

# 3. Keg-only Homebrew runtimes & user binaries
_dev_env_prepend_path "\${_DEV_ENV_BREW_PREFIX}/opt/sqlite/bin"
_dev_env_prepend_path "\$HOME/.local/bin"

# 4. Rustup & Cargo (ensure rustup proxy wins over raw Homebrew rust formula)
_dev_env_prepend_path "\${_DEV_ENV_BREW_PREFIX}/opt/rustup/bin"
_dev_env_prepend_path "\$HOME/.cargo/bin"

# 5. Perl (plenv + Homebrew Perl)
if [ -d "\$HOME/.plenv/shims" ]; then
    _dev_env_prepend_path "\$HOME/.plenv/shims"
fi
if [ -d "\$HOME/.plenv/bin" ]; then
    _dev_env_prepend_path "\$HOME/.plenv/bin"
fi
if command -v plenv >/dev/null 2>&1; then
    if [ -n "\${ZSH_VERSION:-}" ]; then
        eval "\$(plenv init - zsh 2>/dev/null || plenv init - 2>/dev/null)" || true
    else
        eval "\$(plenv init - bash 2>/dev/null || plenv init - 2>/dev/null)" || true
    fi
fi

# 6. Ruby (rbenv)
export RBENV_ROOT="\${RBENV_ROOT:-\$HOME/.rbenv}"
_dev_env_prepend_path "\$RBENV_ROOT/shims"
_dev_env_prepend_path "\$RBENV_ROOT/bin"
if command -v rbenv >/dev/null 2>&1; then
    if [ -n "\${ZSH_VERSION:-}" ]; then
        eval "\$(rbenv init - zsh 2>/dev/null)" || true
    else
        eval "\$(rbenv init - bash 2>/dev/null)" || true
    fi
fi

# 7. Lua (luaenv)
export LUAENV_ROOT="\${LUAENV_ROOT:-\$HOME/.luaenv}"
_dev_env_prepend_path "\$LUAENV_ROOT/shims"
_dev_env_prepend_path "\$LUAENV_ROOT/bin"
if command -v luaenv >/dev/null 2>&1; then
    eval "\$(luaenv init - 2>/dev/null)" || true
fi

# 8. PHP (phpbrew)
if [ -s "\$HOME/.phpbrew/bashrc" ]; then
    # phpbrew bashrc may assume bash/zsh interactive vars; load safely
    . "\$HOME/.phpbrew/bashrc" 2>/dev/null || true
fi

# 9. Node.js (nvm)
export NVM_DIR="\${NVM_DIR:-\$HOME/.nvm}"
if [ -s "\$NVM_DIR/nvm.sh" ]; then
    . "\$NVM_DIR/nvm.sh"
    if [ -n "\${NVM_BIN:-}" ] && [ -d "\$NVM_BIN" ]; then
        _dev_env_prepend_path "\$NVM_BIN"
    else
        nvm use --silent default >/dev/null 2>&1 || true
        [ -n "\${NVM_BIN:-}" ] && _dev_env_prepend_path "\$NVM_BIN"
    fi
fi

# 10. Go (gvm)
if [ -s "\$HOME/.gvm/scripts/gvm" ]; then
    . "\$HOME/.gvm/scripts/gvm"
    [ -n "\${GOROOT:-}" ] && _dev_env_prepend_path "\$GOROOT/bin"
fi

# 11. Java (SDKMAN requires zsh or Bash 4+; macOS /bin/bash is 3.2)
export SDKMAN_DIR="\${SDKMAN_DIR:-\$HOME/.sdkman}"
if [ -s "\$SDKMAN_DIR/bin/sdkman-init.sh" ]; then
    if [ -n "\${ZSH_VERSION:-}" ] || [ "\${BASH_VERSINFO[0]:-0}" -ge 4 ] 2>/dev/null; then
        . "\$SDKMAN_DIR/bin/sdkman-init.sh"
    fi
    # Always ensure SDKMAN shims precede /usr/bin even after macOS path_helper runs
    _dev_env_prepend_path "\$SDKMAN_DIR/candidates/gradle/current/bin"
    _dev_env_prepend_path "\$SDKMAN_DIR/candidates/maven/current/bin"
    _dev_env_prepend_path "\$SDKMAN_DIR/candidates/java/current/bin"
    if [ -d "\$SDKMAN_DIR/candidates/java/current" ]; then
        export JAVA_HOME="\$SDKMAN_DIR/candidates/java/current"
    fi
fi

# 12. x-cmd (only if not already loaded)
if [ -f "\$HOME/.x-cmd.root/X" ] && ! command -v x >/dev/null 2>&1; then
    . "\$HOME/.x-cmd.root/X" 2>/dev/null || true
fi

export PATH
unset _DEV_ENV_BREW_PREFIX
unset -f _dev_env_prepend_path
if [ "\${_dev_env_had_nounset:-0}" -eq 1 ]; then
    set -u
fi
unset _dev_env_had_nounset
EOF
}

# Add an idempotent source hook to a shell profile file.
macos_ensure_profile_hook() {
    local profile_file="$1"
    local begin_marker="# >>> dev-env-setups >>>"
    local end_marker="# <<< dev-env-setups <<<"

    if [ ! -f "$profile_file" ]; then
        touch "$profile_file"
    fi

    if grep -qF "$begin_marker" "$profile_file" 2>/dev/null; then
        return 0
    fi

    cat >> "$profile_file" <<EOF

${begin_marker}
[ -f "\$HOME/.dev-env-setups/env.sh" ] && . "\$HOME/.dev-env-setups/env.sh"
${end_marker}
EOF
}

macos_install_shell_hooks() {
    macos_write_managed_env

    # Always hook zsh login & interactive profiles (default shell on macOS)
    macos_ensure_profile_hook "$HOME/.zprofile"
    macos_ensure_profile_hook "$HOME/.zshrc"

    # Also hook bash login & interactive profiles
    macos_ensure_profile_hook "$HOME/.bash_profile"
    macos_ensure_profile_hook "$HOME/.bashrc"
}

# Load the managed environment into the current setup.sh session safely.
macos_reload_managed_env() {
    unset _DEV_ENV_SETUPS_SOURCED
    if [ -f "$DEV_ENV_SCRIPT" ]; then
        set +u
        . "$DEV_ENV_SCRIPT"
        set -u
    fi
}
