#!/usr/bin/env bash
# port test cycle on top of modtest.sh, which owns the one shared test server and client
#   test.sh deploy <port> [--game] [--force]       build the port, restart your test server with the port alone, print
#                                                  the start's errors
#                                                  --game rebuilds the game binaries and cargo-b173 first (after loader or SDK changes)
#                                                  --force takes over a test server another session started
#   test.sh errors [n]                             last n panic, trap, error, refusal and loader warning lines of the test
#                                                  server and client, a loader warning names content the loader dropped
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
modtest="$kitTools/modtest.sh"
export B173_HOME="${MODTEST_HOME:-$game/target/modtest}"
clientDir="$B173_HOME"
serverDir="$B173_HOME/server"

# the whole output goes to a log, a failure prints its errors
quietly()
{
    local log="$1"
    shift
    if ! "$@" > "$log" 2>&1; then
        grep -E -A14 '^error' "$log" | head -90 || tail -40 "$log"
        fail "build failed, full log $log"
    fi
}

buildGame()
{
    (cd "$game" && cargo build --release --bin beta173 --bin beta173_server)
    (cd "$sdk" && cargo build --release -p mod_tool)
}

deploy()
{
    local port="" withGame=false force="" owner
    for arg in "$@"; do
        case "$arg" in
            --game) withGame=true ;;
            --force) force=--force ;;
            *) port="$(portPath "$arg")" ;;
        esac
    done
    [[ -n "$port" ]] || { sed -n '3,6p' "$0"; exit 1; }
    owner="$(cat "$serverDir/owner" 2> /dev/null || true)"
    if [[ -z "$force" && "$owner" != "$(testOwner)" ]] && alive "$serverDir/server.pid"; then
        fail "another session (${owner:-unknown}) runs the test server; set MODTEST_HOME and MODTEST_PORT for one of your own, or ask the user and pass --force"
    fi
    mkdir -p "$serverDir" "$port/target"
    if $withGame; then
        quietly "$B173_HOME/game-build.log" buildGame
    fi
    quietly "$port/target/build.log" cargoB173 build --path "$port"
    grep -E '^warning: (`|api)' "$port/target/build.log" || true
    local mod
    mod=$(ls -t "$port"/target/*.bmod | head -1)
    "$modtest" stop $force
    rm -f "$serverDir/mods/"*.bmod "$clientDir/mods/"*.bmod
    "$modtest" install "$mod"
    "$modtest" server
    errors 20
}

errors()
{
    local hits
    for dir in "$serverDir" "$clientDir"; do
        # an older client console belongs to another deploy
        [[ -f "$dir/console.txt" && ! "$dir/console.txt" -ot "$serverDir/owner" || "$dir" == "$serverDir" ]] || continue
        echo "== $(basename "$dir") errors"
        hits="$(grep -iE "panic|trap|error|exception|failed|refused|WARN.*\[loader\]|disabled" "$dir/console.txt" | grep -vE "Resource index unavailable|s3\.amazonaws\.com" \
            | tail -n "${1:-20}" || true)"
        echo "${hits:-none}"
    done
}

case "${1:-}" in
    deploy) shift; deploy "$@" ;;
    errors) errors "${2:-}" ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac
