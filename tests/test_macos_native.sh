#!/bin/bash
# macOS native integration tests for all 16 dev-env-setups modules.
# Runs real runtime, version-manager, compilation, and fresh login shell checks.

set -uo pipefail

PASS=0
FAIL=0

check() {
    local name="$1"
    shift
    local output
    if output=$("$@" 2>&1); then
        PASS=$((PASS + 1))
        printf '\033[32m  PASS: %s\033[0m\n' "$name"
        printf '%s\n' "$output" | head -5 | sed 's/^/        /'
    else
        FAIL=$((FAIL + 1))
        printf '\033[31m  FAIL: %s\033[0m\n' "$name" >&2
        printf '%s\n' "$output" | head -15 | sed 's/^/        /' >&2
    fi
}

TEST_TMP="$(mktemp -d)"
trap 'rm -rf "$TEST_TMP"' EXIT

# Load managed environment into this test process
if [ -f "$HOME/.dev-env-setups/env.sh" ]; then
    # shellcheck disable=SC1091
    . "$HOME/.dev-env-setups/env.sh"
fi

printf '=== macOS Native Integration Tests ===\n'
printf 'OS: macOS %s (%s)\n' "$(sw_vers -productVersion)" "$(uname -m)"

check "1. Base compiler, Homebrew and build tools" /bin/bash -c '
    xcode-select -p && brew --version | head -1 && clang --version | head -1 && cmake --version | head -1 && ninja --version && git --version
'

check "2. Colima (MIT non-commercial Docker) + Compose + Buildx" /bin/bash -c '
    colima version | head -1
    colima status
    docker --context colima version --format "client={{.Client.Version}} server={{.Server.Version}} os={{.Server.Os}}/{{.Server.Arch}}"
    docker compose version
    docker buildx version
'

check "3. uv and managed Python (3.11 + 3.13)" /bin/bash -c '
    uv --version
    uv run --python 3.11 python -c "import sys; assert sys.version_info[:2] == (3, 11); print(\"py311:\", sys.version.split()[0])"
    uv run --python 3.13 python -c "import sys; assert sys.version_info[:2] == (3, 13); print(\"py313:\", sys.version.split()[0])"
'

check "4. nvm, Node.js 24 LTS and global npm ecosystem" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    nvm current
    node -e "if (!process.version.startsWith(\"v24.\")) throw new Error(\"Expected Node 24, got \" + process.version); console.log(\"node:\", process.version)"
    npm --version
    tsc --version
    bun --version
    yarn --version
    pnpm --version
'

check "5. rustup (stable toolchain) and Cargo build/run" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    rustup show active-toolchain
    rustc --version
    cargo new --bin "$1/rust-app" >/dev/null
    cargo run --quiet --manifest-path "$1/rust-app/Cargo.toml"
' _ "$TEST_TMP"

check "6. gvm and Go build/run" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    gvm list
    go version
    printf "package main\nimport \"fmt\"\nfunc main(){fmt.Println(\"go-ok\")}\n" > "$1/hello.go"
    go run "$1/hello.go"
' _ "$TEST_TMP"

check "7. SDKMAN, Java compile/run, Maven and Gradle" /bin/zsh -c '
    . "$HOME/.dev-env-setups/env.sh"
    sdk version | head -2
    java -version 2>&1 | head -1
    printf "public class Hello { public static void main(String[] a) { System.out.println(\"java-ok\"); } }\n" > "$1/Hello.java"
    javac "$1/Hello.java"
    java -cp "$1" Hello
    mvn --version | head -1
    gradle --version | grep "^Gradle "
' _ "$TEST_TMP"

check "8. code-server and GitHub Copilot extension" /bin/bash -c '
    code-server --version
    code-server --list-extensions | grep -E "^github\.copilot(@|$)"
'

check "9. chsrc" chsrc --version

check "10. x-cmd integration (zsh)" zsh -c '
    [ -f "$HOME/.x-cmd.root/X" ] && . "$HOME/.x-cmd.root/X"
    x version
'

check "11. rbenv, Ruby and Bundler" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    rbenv version
    ruby -e "puts \"ruby-ok #{RUBY_VERSION}\""
    gem --version
    bundle --version
'

check "12. PHP, Composer and phpbrew" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    php -r "echo \"php-ok \" . PHP_VERSION . PHP_EOL;"
    composer --version | head -1
    phpbrew --version | head -1
'

check "13. luaenv, Lua 5.4 and LuaRocks" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    luaenv version
    lua -e "assert(_VERSION == \"Lua 5.4\"); print(\"lua-ok\", _VERSION)"
    luarocks --version | head -1
'

check "14. rig and R" /bin/bash -c '
    rig --version | head -1
    Rscript -e "cat(\"r-ok\", R.version.string, \"\n\")"
'

check "15. Homebrew SQLite3 (newer than macOS system sqlite3)" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    which sqlite3
    sqlite3 --version
    test "$(sqlite3 :memory: "select \"sqlite-ok\";")" = "sqlite-ok"
'

check "16. Perl, cpanm and plenv" /bin/bash -c '
    . "$HOME/.dev-env-setups/env.sh"
    which perl
    perl -Mstrict -e "print \"perl-ok $^V\n\""
    cpanm --version | head -1
    plenv --version
'

check "17. Fresh zsh login shell resolves managed runtimes first" zsh -lc '
    echo "node=$(which node) ($(node -v))"
    echo "go=$(which go) ($(go version | awk "{print \$3}"))"
    echo "rustc=$(which rustc) ($(rustc --version | awk "{print \$2}"))"
    echo "java=$(which java)"
    echo "ruby=$(which ruby) ($(ruby -e "print RUBY_VERSION"))"
    echo "lua=$(which lua)"
    echo "sqlite3=$(which sqlite3)"
    case "$(which node)" in *".nvm"*) ;; *) echo "Unexpected node path"; exit 1 ;; esac
    case "$(which go)" in *".gvm"*) ;; *) echo "Unexpected go path"; exit 1 ;; esac
    case "$(which java)" in *".sdkman"*) ;; *) echo "Unexpected java path"; exit 1 ;; esac
    case "$(which ruby)" in *".rbenv"*) ;; *) echo "Unexpected ruby path"; exit 1 ;; esac
    case "$(which lua)" in *".luaenv"*) ;; *) echo "Unexpected lua path"; exit 1 ;; esac
    case "$(which sqlite3)" in *"sqlite/bin/sqlite3") ;; *) echo "Unexpected sqlite3 path"; exit 1 ;; esac
'

printf '\n=== macOS Native Integration Results: %s passed, %s failed ===\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
