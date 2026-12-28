#!/usr/bin/env bash
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

missing=0

check()
{
    local label="$1" test="$2" fix="$3"
    if eval "$test" > /dev/null 2>&1; then
        echo "ok       $label"
    else
        echo "missing  $label: $fix"
        missing=$((missing + 1))
    fi
}

echo "workspace $root"
check "b1.7.3_rewrite" "[[ -f '$game/Cargo.toml' ]]" "git clone --recurse-submodules https://github.com/qad3n/b1.7.3-rust-rewrite.git '$game'"
check "modding SDK submodule" "[[ -f '$sdk/b173_api/Cargo.toml' ]]" "git -C '$game' submodule update --init --recursive"
check "cargo" "command -v cargo" "install Rust from https://rustup.rs"
check "wasm32 target" "rustup target list --installed | grep -q wasm32-unknown-unknown" "rustup target add wasm32-unknown-unknown"
check "nightly rustfmt" "cargo +nightly fmt --version" "rustup toolchain install nightly --component rustfmt"
check "cargo-b173" "command -v cargo-b173 || [[ -x '$sdk/target/release/cargo-b173$exe' ]]" "(cd '$sdk' && cargo build --release -p mod_tool)"
check "game binaries" "[[ -x '$game/target/release/beta173$exe' && -x '$game/target/release/beta173_server$exe' ]]" "(cd '$game' && cargo build --release)"
check "game assets" "[[ -n \"\$(ls -A '$game/assets' | grep -v README.md)\" ]]" "see $game/assets/README.md"
check "java $JAVA_NEEDED+" "(( \$(javaMajor) >= JAVA_NEEDED ))" "install a JDK $JAVA_NEEDED or newer"
check "python 3.8+" "runPython -c pass" "install Python 3 from https://www.python.org"
check "curl" "command -v curl" "install curl"
check "skill installed" "[[ -f '$root/.claude/skills/modport/SKILL.md' ]]" "$kitTools/../install.sh"
check "ports folder" "[[ -d '$ports' ]]" "mkdir -p '$ports'"

if [[ -f "$root/b1.7.3_decomp/tools/bin/vineflower-$VINEFLOWER_VERSION.jar" || -n "${VINEFLOWER:-}" ]]; then
    echo "ok       Vineflower"
else
    echo "info     Vineflower $VINEFLOWER_VERSION downloads from Maven Central on the first new_port.sh"
fi

if [[ -f "${B173_MAPPINGS:-$root/b1.7.3_decomp/mappings/b1.7.3-client.tiny}" && -f "${B173_CLIENT_JAR:-$root/b1.7.3_files/minecraft-b1.7.3-client.jar}" ]]; then
    echo "ok       beta mappings and client jar, ModLoader era mods decompile with MCP names"
else
    echo "info     no beta mappings or client jar: ModLoader era mods decompile obfuscated (B173_MAPPINGS, TINY_REMAPPER, B173_CLIENT_JAR)"
fi

if [[ -e "$mcpNames" ]]; then
    echo "ok       MCP names, func_ and field_ names of a 1.7.10 mod are renamed"
else
    echo "info     no MCP names, a 1.7.10 mod keeps func_ and field_ names: mkdir -p '$kitCache' && curl -fsSL $MCP_NAMES_URL -o '$mcpNames'"
fi

(( missing == 0 )) && echo "ready" || { echo "$missing missing"; exit 1; }
