#!/usr/bin/env bash
# drives a b1.7.3_rewrite server and client for mod testing with client assets from B173_CLIENT_ASSETS or the launcher
#   modtest.sh install <file.bmod>...   copy mods into the test server and client mods folders
#   modtest.sh server                      start the test server, console commands come from cmd.txt
#   modtest.sh client [name]               start a client that joins the test server
#   modtest.sh cmd <console command>       send a console command and print the reply lines
#   modtest.sh run [file]                  a chain of console commands from a file or stdin, `wait <seconds>` between them
#   modtest.sh shot <file.png>             screenshot of the game window only, taken by the client itself
#   modtest.sh log [server|client] [n]     last n lines of a log
#   modtest.sh status                      whether a server and client run, who started them and with which mods
#   modtest.sh stop [--force]              stop the client and the server, refused when another session started them
#   modtest.sh reset [--force]             stop and delete the test world
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
export B173_HOME="${MODTEST_HOME:-$game/target/modtest}"
clientDir="$B173_HOME"
serverDir="$B173_HOME/server"
port="${MODTEST_PORT:-25566}"
assets="${B173_ASSETS:-${B173_CLIENT_ASSETS:-$(launcherData)/assets}}"

# tenths of a second
readonly REPLY_QUIET=3
readonly REPLY_LIMIT=150
readonly STOP_LIMIT=150

mkdir -p "$serverDir/mods" "$clientDir/mods"

stopPid()
{
    local file="$1"
    if alive "$file"; then
        kill "$(cat "$file")" 2>/dev/null || true
    fi
    rm -f "$file"
}

# waits up to the given tenths of a second for a process to end
ended()
{
    local file="$1" tenths="$2"
    for _ in $(seq "$tenths"); do
        alive "$file" || return 0
        sleep 0.1
    done
    return 1
}

own()
{
    local owner
    owner="$(cat "$serverDir/owner" 2> /dev/null || true)"
    if [[ "${1:-}" != --force && -n "$owner" && "$owner" != "$(testOwner)" ]] && alive "$serverDir/server.pid"; then
        fail "the test server belongs to another session ($owner), set MODTEST_HOME and MODTEST_PORT for one of your own"
    fi
}

console()
{
    local before lines last quiet=0
    alive "$serverDir/server.pid" || fail "no test server runs, start it with test.sh deploy"
    before=$(wc -l < "$serverDir/console.txt")
    last=$before
    echo "$*" >> "$serverDir/cmd.txt"
    # up to MODTEST_WAIT seconds for the first line, then until the console falls quiet
    for ((tick = 0; tick < REPLY_LIMIT; tick++)); do
        sleep 0.1
        lines=$(wc -l < "$serverDir/console.txt")
        if ((lines > last)); then last=$lines; quiet=0; else quiet=$((quiet + 1)); fi
        if ((lines > before)); then
            ((quiet < REPLY_QUIET)) || break
        elif awk -v tick="$tick" -v limit="${MODTEST_WAIT:-2}" 'BEGIN { exit !(tick / 10 >= limit) }'; then
            break
        fi
    done
    tail -n +"$((before + 1))" "$serverDir/console.txt" | grep -v "^\s*$" | awk '!seen[$0]++' | sed 's/^[0-9-]* [0-9:]* //' || true
}

case "${1:-}" in
    install)
        shift
        for mod in "$@"; do
            cp "$mod" "$serverDir/mods/"
            cp "$mod" "$clientDir/mods/"
        done
        ;;
    server)
        if [[ ! -f "$serverDir/server.properties" ]]; then
            printf 'level-name=world\nlevel-seed=1234\nview-distance=6\nserver-port=%s\n' "$port" \
                > "$serverDir/server.properties"
        fi
        : > "$serverDir/cmd.txt"
        own
        ! alive "$serverDir/server.pid" || fail "the test server already runs, stop it first"
        testOwner > "$serverDir/owner"
        cd "$serverDir"
        # git bash has no pkill
        # leaves no caller stream open
        (tail -f cmd.txt & echo $! > tail.pid; wait) 2> /dev/null \
            | B173_AUTH_PASSPHRASE="${B173_AUTH_PASSPHRASE:-modtest-vault-key}" B173_ASSETS="$assets" nohup "$game/target/release/beta173_server$exe" > console.txt 2>&1 &
        echo $! > server.pid
        for _ in $(seq 60); do
            grep -q "Done (" console.txt 2>/dev/null && break
            alive server.pid || { tail -30 console.txt; fail "the test server died while starting"; }
            sleep 1
        done
        grep "Done (" console.txt || { tail -30 console.txt; fail "the test server is not up after 60 seconds"; }
        ;;
    client)
        name="${2:-Tester}"
        cd "$clientDir"
        # no test run plays on the desktop's speakers
        touch options.txt
        { grep -vE '^(sound|music):' options.txt || true; printf 'sound:0.0\nmusic:0.0\n'; } > options.part
        mv options.part options.txt
        logins=$(grep -c "logged in" "$serverDir/console.txt" 2> /dev/null || true)
        B173_DEVSHOT=1 B173_ASSETS="$assets" nohup "$game/target/release/beta173$exe" "$name" - "127.0.0.1:$port" > console.txt 2>&1 &
        echo $! > client.pid
        for _ in $(seq 60); do
            (($(grep -c "logged in" "$serverDir/console.txt" 2> /dev/null || true) > logins)) && break
            alive client.pid || { tail -30 console.txt; fail "the test client died while starting"; }
            sleep 1
        done
        grep "logged in\|failed\|refused" "$serverDir/console.txt" | tail -1
        ;;
    cmd)
        shift
        console "$@"
        ;;
    run)
        while IFS= read -r line <&3; do
            case "$line" in
                "" | "#"*) ;;
                "wait "*) sleep "${line#wait }" ;;
                *) echo "> $line"; console "$line" ;;
            esac
        done 3< "${2:-/dev/stdin}"
        ;;
    status)
        for side in server client; do
            dir="$serverDir"
            [[ "$side" == client ]] && dir="$clientDir"
            if alive "$dir/$side.pid"; then
                echo "$side runs, started by $(cat "$serverDir/owner" 2> /dev/null || echo unknown), mods: $(cd "$dir/mods" && echo *.bmod)"
            else
                echo "$side stopped"
            fi
        done
        echo "you are $(testOwner), home $B173_HOME, port $port"
        ;;
    shot)
        target="${2:-$B173_HOME/shots/shot.png}"
        rm -f "$clientDir/devshot.done"
        touch "$clientDir/devshot.request"
        for _ in $(seq 50); do
            [[ -f "$clientDir/devshot.done" ]] && break
            sleep 0.2
        done
        latest=$(ls -t "$clientDir/screenshots/"*.png 2>/dev/null | head -1)
        [[ -n "$latest" ]] && mkdir -p "$(dirname "$target")" && cp "$latest" "$target" && echo "$target"
        ;;
    log)
        side="${2:-server}"
        dir="$serverDir"
        [[ "$side" == client ]] && dir="$clientDir"
        tail -n "${3:-40}" "$dir/console.txt"
        ;;
    stop)
        own "${2:-}"
        stopPid "$clientDir/client.pid"
        if alive "$serverDir/server.pid"; then
            echo stop >> "$serverDir/cmd.txt"
            ended "$serverDir/server.pid" "$STOP_LIMIT" || echo "the server ignored stop, killing it" >&2
        fi
        stopPid "$serverDir/server.pid"
        stopPid "$serverDir/tail.pid"
        rm -f "$serverDir/owner"
        ;;
    reset)
        "$0" stop "${2:-}"
        rm -rf "$serverDir/world"
        ;;
    *)
        sed -n '2,12p' "$0"
        exit 1
        ;;
esac
