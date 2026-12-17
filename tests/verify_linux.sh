#!/bin/bash
set -uo pipefail

PASS=0
FAIL=0

check() {
    local name="$1"
    shift
    local output
    if output=$("$@" 2>&1); then
        PASS=$((PASS + 1))
        printf '  PASS: %s\n' "$name"
        printf '%s\n' "$output" | head -4
    else
        FAIL=$((FAIL + 1))
        printf '  FAIL: %s\n' "$name" >&2
        printf '%s\n' "$output" >&2
    fi
}

TEST_TMP=$(mktemp -d)
trap 'rm -rf "$TEST_TMP"' EXIT

printf '=== Linux container integration tests ===\n'
printf 'User: %s (%s)\n' "$(whoami)" "$(id -u)"

check "Base compiler and build tools" bash -c 'gcc --version && cmake --version && make --version'
check "Docker CLI and Compose" bash -c 'docker --version && docker compose version'
check "uv and Python 3.11" uv run --python 3.11 python -c 'import sys; assert sys.version_info[:2] == (3, 11); print(sys.version)'
check "nvm and Node.js LTS" bash -c 'set +u; source "$NVM_DIR/nvm.sh"; nvm current; node --version; npm --version'
check "Global npm ecosystem" bash -c 'tsc --version && bun --version && yarn --version && pnpm --version'
check "rustup and Cargo build" bash -c 'rustup show active-toolchain && cargo new --bin "$1/rust-app" && cargo run --quiet --manifest-path "$1/rust-app/Cargo.toml"' _ "$TEST_TMP"
check "gvm and Go build" bash -c 'set +u; source "$HOME/.gvm/scripts/gvm"; gvm list; printf "package main\nimport \"fmt\"\nfunc main(){fmt.Println(\"go-ok\")}\n" > "$1/hello.go"; go run "$1/hello.go"' _ "$TEST_TMP"
check "SDKMAN and Java compile" bash -c 'set +u; source "$SDKMAN_DIR/bin/sdkman-init.sh"; sdk version; printf "public class Hello { public static void main(String[] a) { System.out.println(\"java-ok\"); } }\n" > "$1/Hello.java"; javac "$1/Hello.java"; java -cp "$1" Hello' _ "$TEST_TMP"
check "code-server and Copilot extension" bash -c 'code-server --version && code-server --list-extensions | grep -E "^github\.copilot(@|$)"'
check "chsrc" chsrc --version
check "x-cmd interactive Bash integration" bash -ic 'x version'
check "rbenv, Ruby and Bundler" bash -c 'rbenv version && ruby --version && gem --version && bundle --version'
check "phpbrew, PHP and Composer" bash -c 'phpbrew --version && php --version && composer --version'
check "luaenv, Lua 5.4 and LuaRocks" bash -c 'luaenv version && lua -e "assert(_VERSION == \"Lua 5.4\"); print(_VERSION)" && luarocks --version'
check "rig and R" bash -c 'rig list && Rscript -e "cat(R.version.string, \"\\n\")"'
check "SQLite query" bash -c 'test "$(sqlite3 :memory: "select \"sqlite-ok\";")" = "sqlite-ok" && sqlite3 --version'
check "Perl runtime" perl -Mstrict -e 'print qq(perl-ok\n)'

printf '=== Results: %s passed, %s failed ===\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
