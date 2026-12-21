#!/bin/bash
# macOS unit tests for dev-env-setups
# Verifies Bash 3.2 syntax, macOS dispatch, mirror config, idempotency, and Dockerfile generation.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
PASS=0
FAIL=0

green() { printf '\033[32m%s\033[0m\n' "$1"; }
red()   { printf '\033[31m%s\033[0m\n' "$1"; }

run_test() {
    local name="$1"
    local expected="$2"
    shift 2

    local result
    result=$("$@" 2>&1) || true

    if echo "$result" | grep -Eq -- "$expected"; then
        green "  PASS: $name"
        PASS=$((PASS + 1))
    else
        red "  FAIL: $name"
        red "    Expected pattern: $expected"
        red "    Got: $result"
        FAIL=$((FAIL + 1))
    fi
}

echo "=== dev-env-setups macOS Unit Tests ==="
echo ""

cd "$PROJECT_DIR"

echo "[1] Bash 3.2 syntax checks"
for f in setup.sh lib/common.sh lib/mirrors.sh lib/modules.sh lib/proxy-test.sh \
         macos/common.sh macos/mirrors.sh macos/modules.sh \
         tests/test_local.sh tests/test_macos.sh tests/test_macos_native.sh; do
    if /bin/bash -n "$f" 2>&1; then
        green "  PASS: syntax valid ($f)"
        PASS=$((PASS + 1))
    else
        red "  FAIL: syntax invalid ($f)"
        FAIL=$((FAIL + 1))
    fi
done

echo ""
echo "[2] macOS OS detection and dry-run dispatch"
run_test "detect_os returns macos" "^macos$" /bin/bash -c 'source lib/common.sh && detect_os'
run_test "dry-run uses macOS installer functions" "install_uv_macos" /bin/bash setup.sh --dry-run --cn --only uv
run_test "dry-run shows macOS OS header" "操作系统: macos" /bin/bash setup.sh --dry-run --only base
run_test "dry-run supports all 16 modules" "install_perl_macos" /bin/bash setup.sh --dry-run
run_test "help includes --cn-brew-mirror" "--cn-brew-mirror" /bin/bash setup.sh --help

echo ""
echo "[3] macOS mirror helpers and idempotency"
TMP_TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_TEST_DIR"' EXIT

# Idempotent Cargo sparse mirror config
/bin/bash -c '
    source lib/common.sh
    source lib/mirrors.sh
    source macos/common.sh
    source macos/mirrors.sh
    MIRROR_CARGO_REGISTRY="rsproxy"
    macos_configure_cargo_mirror "$1/config.toml"
    macos_configure_cargo_mirror "$1/config.toml"
' _ "$TMP_TEST_DIR" >/dev/null 2>&1

CARGO_COUNT="$(grep -c 'dev-env-setups cargo mirror BEGIN' "$TMP_TEST_DIR/config.toml" || true)"
if [ "$CARGO_COUNT" = "1" ] && grep -q 'sparse+https://rsproxy.cn/index/' "$TMP_TEST_DIR/config.toml"; then
    green "  PASS: Cargo sparse mirror config is idempotent"
    PASS=$((PASS + 1))
else
    red "  FAIL: Cargo sparse mirror config duplicated or invalid (count=$CARGO_COUNT)"
    FAIL=$((FAIL + 1))
fi

# Existing user Cargo mirror should be preserved
cat > "$TMP_TEST_DIR/user-config.toml" <<'EOF'
[source.crates-io]
replace-with = "mirror"

[source.mirror]
registry = "sparse+https://mirrors.aliyun.com/crates.io-index/"
EOF
/bin/bash -c '
    source lib/common.sh
    source lib/mirrors.sh
    source macos/common.sh
    source macos/mirrors.sh
    macos_configure_cargo_mirror "$1/user-config.toml"
' _ "$TMP_TEST_DIR" >/dev/null 2>&1

if grep -q 'mirrors.aliyun.com' "$TMP_TEST_DIR/user-config.toml" && ! grep -q 'dev-env-setups cargo mirror BEGIN' "$TMP_TEST_DIR/user-config.toml"; then
    green "  PASS: Existing user Cargo mirror is preserved"
    PASS=$((PASS + 1))
else
    red "  FAIL: Existing user Cargo mirror was overwritten"
    FAIL=$((FAIL + 1))
fi

# Idempotent shell profile hook and generated env.sh syntax check in bash + zsh
/bin/bash -c '
    source lib/common.sh
    source macos/common.sh
    DEV_ENV_HOME="$1/dev-env"
    DEV_ENV_SCRIPT="$DEV_ENV_HOME/env.sh"
    macos_write_managed_env
    macos_ensure_profile_hook "$1/.zshrc"
    macos_ensure_profile_hook "$1/.zshrc"
' _ "$TMP_TEST_DIR"

HOOK_COUNT="$(grep -c '>>> dev-env-setups >>>' "$TMP_TEST_DIR/.zshrc" || true)"
if [ "$HOOK_COUNT" = "1" ] && /bin/bash -n "$TMP_TEST_DIR/dev-env/env.sh" && zsh -n "$TMP_TEST_DIR/dev-env/env.sh"; then
    green "  PASS: Managed env.sh valid in bash+zsh and profile hook is idempotent"
    PASS=$((PASS + 1))
else
    red "  FAIL: Managed env.sh or profile hook failed (hook_count=$HOOK_COUNT)"
    FAIL=$((FAIL + 1))
fi

# Verify env.sh loads gvm without hijacking `cd` or polluting DYLD_LIBRARY_PATH, and deduplicates PATH
MOCK_HOME="$TMP_TEST_DIR/mock-home"
mkdir -p "$MOCK_HOME/.dev-env-setups/shims" "$MOCK_HOME/.gvm/bin" "$MOCK_HOME/.gvm/scripts/env" \
         "$MOCK_HOME/.gvm/environments" "$MOCK_HOME/.gvm/gos/go1.99/bin" "$MOCK_HOME/dir with space"
printf '1.0.22\n' > "$MOCK_HOME/.gvm/VERSION"
cat > "$MOCK_HOME/.gvm/environments/default" <<'EOF'
export GVM_ROOT="$HOME/.gvm"
export GOROOT="$GVM_ROOT/gos/go1.99"
export GOPATH="$GVM_ROOT/pkgsets/go1.99/global"
export PATH="$GVM_ROOT/gos/go1.99/bin:$GVM_ROOT/bin:$PATH"
export DYLD_LIBRARY_PATH="$GVM_ROOT/overlay/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
export LD_LIBRARY_PATH="$GVM_ROOT/overlay/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export PKG_CONFIG_PATH="$GVM_ROOT/overlay/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
EOF
cat > "$MOCK_HOME/.gvm/scripts/env/gvm" <<'EOF'
gvm() { echo "mock-gvm:$*"; }
EOF
cp "$TMP_TEST_DIR/dev-env/env.sh" "$MOCK_HOME/.dev-env-setups/env.sh"

for sh_bin in /bin/bash /bin/zsh; do
    sh_name="$(basename "$sh_bin")"
    if env -i HOME="$MOCK_HOME" PATH="$MOCK_HOME/dir with space:/usr/bin:/bin:$MOCK_HOME/dir with space" \
        "$sh_bin" -c '
            . "$HOME/.dev-env-setups/env.sh"
            # Verify cd remains a builtin (not overridden by gvm) and fails on nonexistent dirs
            if cd /nonexistent_dir_dev_env_test 2>/dev/null; then echo "cd swallowed error"; exit 1; fi
            # Verify DYLD_LIBRARY_PATH/LD_LIBRARY_PATH/PKG_CONFIG_PATH are not polluted by gvm
            if [ -n "${DYLD_LIBRARY_PATH:-}" ] || [ -n "${LD_LIBRARY_PATH:-}" ] || [ -n "${PKG_CONFIG_PATH:-}" ]; then
                echo "polluted env: DYLD=${DYLD_LIBRARY_PATH:-} LD=${LD_LIBRARY_PATH:-} PKG=${PKG_CONFIG_PATH:-}"
                exit 1
            fi
            # Verify gvm function and GOROOT work
            [ "$(gvm list)" = "mock-gvm:list" ] || { echo "gvm func failed"; exit 1; }
            # Verify PATH has no duplicate entries and preserved dir with spaces
            case ":$PATH:" in
                *":$HOME/dir with space:"*) ;;
                *) echo "lost space dir in PATH: $PATH"; exit 1 ;;
            esac
            dups="$(printf "%s" "$PATH" | tr ":" "\n" | sort | uniq -d)"
            [ -z "$dups" ] || { echo "duplicate PATH entries: $dups"; exit 1; }
        ' 2>&1; then
        green "  PASS: env.sh preserves builtin cd, clean DYLD env, and deduped PATH (${sh_name})"
        PASS=$((PASS + 1))
    else
        red "  FAIL: env.sh runtime check failed (${sh_name})"
        FAIL=$((FAIL + 1))
    fi
done

# Verify macos_sync_brew_node_shims wraps only Homebrew npm CLIs with native *.node addons
MOCK_BREW="$TMP_TEST_DIR/mock-brew"
MOCK_SHIMS="$TMP_TEST_DIR/mock-shims"
mkdir -p "$MOCK_BREW/bin" \
         "$MOCK_BREW/lib/node_modules/@scope/native-cli/bin" \
         "$MOCK_BREW/lib/node_modules/@scope/native-cli/build/Release" \
         "$MOCK_BREW/lib/node_modules/pure-js/bin" \
         "$MOCK_BREW/lib/node_modules/bin-pkg/bin" \
         "$MOCK_SHIMS"
cat > "$MOCK_BREW/bin/node" <<'EOF'
#!/bin/sh
printf 'mock-brew-node:%s\n' "$*"
EOF
chmod +x "$MOCK_BREW/bin/node"
cat > "$MOCK_BREW/lib/node_modules/@scope/native-cli/bin/cli.js" <<'EOF'
#!/usr/bin/env node
console.log("native");
EOF
chmod +x "$MOCK_BREW/lib/node_modules/@scope/native-cli/bin/cli.js"
touch "$MOCK_BREW/lib/node_modules/@scope/native-cli/build/Release/addon.node"
ln -s "../lib/node_modules/@scope/native-cli/bin/cli.js" "$MOCK_BREW/bin/native-cli"

cat > "$MOCK_BREW/lib/node_modules/pure-js/bin/pure.js" <<'EOF'
#!/usr/bin/env node
console.log("pure");
EOF
chmod +x "$MOCK_BREW/lib/node_modules/pure-js/bin/pure.js"
ln -s "../lib/node_modules/pure-js/bin/pure.js" "$MOCK_BREW/bin/pure-cli"

printf '\xfe\xed\xfa\xcf\x00\x00binary' > "$MOCK_BREW/lib/node_modules/bin-pkg/bin/tool.exe"
chmod +x "$MOCK_BREW/lib/node_modules/bin-pkg/bin/tool.exe"
ln -s "../lib/node_modules/bin-pkg/bin/tool.exe" "$MOCK_BREW/bin/bin-tool"

# Pre-seed one stale managed shim and one user custom file
cat > "$MOCK_SHIMS/stale-cli" <<'EOF'
#!/bin/sh
# Auto-generated by dev-env-setups: brew-node-shim
EOF
printf '#!/bin/sh\necho user-custom\n' > "$MOCK_SHIMS/user-custom"

/bin/bash -c '
    source lib/common.sh
    source macos/common.sh
    macos_sync_brew_node_shims "$1" "$2"
' _ "$MOCK_BREW" "$MOCK_SHIMS" >/dev/null 2>&1

SHIM_OUT="$("$MOCK_SHIMS/native-cli" --flag 2>&1 || true)"
if [ -x "$MOCK_SHIMS/native-cli" ] && \
   [ ! -e "$MOCK_SHIMS/pure-cli" ] && \
   [ ! -e "$MOCK_SHIMS/bin-tool" ] && \
   [ ! -e "$MOCK_SHIMS/stale-cli" ] && \
   [ -f "$MOCK_SHIMS/user-custom" ] && \
   [ "$SHIM_OUT" = "mock-brew-node:${MOCK_BREW}/bin/native-cli --flag" ]; then
    green "  PASS: macos_sync_brew_node_shims wraps native-addon CLIs and prunes stale shims"
    PASS=$((PASS + 1))
else
    red "  FAIL: macos_sync_brew_node_shims behavior mismatch (out=$SHIM_OUT)"
    FAIL=$((FAIL + 1))
fi

# Idempotent CRAN mirror config
/bin/bash -c '
    source lib/common.sh
    source lib/mirrors.sh
    source macos/common.sh
    source macos/mirrors.sh
    macos_configure_cran_mirror "$1/.Rprofile"
    macos_configure_cran_mirror "$1/.Rprofile"
' _ "$TMP_TEST_DIR" >/dev/null 2>&1

CRAN_COUNT="$(grep -c 'dev-env-setups CRAN mirror BEGIN' "$TMP_TEST_DIR/.Rprofile" || true)"
if [ "$CRAN_COUNT" = "1" ] && grep -q 'mirrors.tuna.tsinghua.edu.cn/CRAN' "$TMP_TEST_DIR/.Rprofile"; then
    green "  PASS: CRAN mirror config is idempotent"
    PASS=$((PASS + 1))
else
    red "  FAIL: CRAN mirror config duplicated or invalid (count=$CRAN_COUNT)"
    FAIL=$((FAIL + 1))
fi

echo ""
echo "[4] Cross-platform Linux Dockerfile generation from macOS"
run_test "macOS generates Linux Dockerfile" "FROM ubuntu:22.04" /bin/bash setup.sh --cn --docker --only uv,nvm
run_test "macOS respects --cn-github-proxy direct" "MIRROR_FOR_GITHUB= " /bin/bash setup.sh --cn --cn-github-proxy direct --docker --only uv

echo ""
echo "=== macOS Unit Test Results ==="
green "Passed: $PASS"
if [ "$FAIL" -gt 0 ]; then
    red "Failed: $FAIL"
    exit 1
else
    green "All macOS unit tests passed!"
fi
