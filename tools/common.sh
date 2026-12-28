# shellcheck shell=bash

kitTools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="${B173_ROOT:-$(cd "$kitTools/../.." && pwd)}"
game="$root/b1.7.3_rewrite"
sdk="$game/vendor/b1.7.3-modding-sdk"
ports="$root/ports"

case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) windows=true; exe=".exe" ;;
    *) windows=false; exe="" ;;
esac

readonly VINEFLOWER_VERSION="1.12.0"
readonly VINEFLOWER_SHA256="1dfcfe974395734fa467ce620661c7623d05ba83670de0529b1fbd63ff548b9d"
readonly VINEFLOWER_URL="https://repo1.maven.org/maven2/org/vineflower/vineflower/$VINEFLOWER_VERSION/vineflower-$VINEFLOWER_VERSION.jar"

fail()
{
    echo "$*" >&2
    exit 1
}

absPath()
{
    local path="$1"
    [[ -e "$path" ]] || fail "no such file: $path"
    if [[ -d "$path" ]]; then
        (cd "$path" && pwd)
    else
        echo "$(cd "$(dirname "$path")" && pwd)/$(basename "$path")"
    fi
}

# a port folder or a bare mod id
portPath()
{
    if [[ -d "$1" ]]; then absPath "$1"; elif [[ -d "$ports/$1" ]]; then echo "$ports/$1"; else fail "no port folder or mod id: $1"; fi
}

sha256()
{
    if command -v sha256sum > /dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

apiVersion()
{
    local library="$sdk/mod_protocol/src/lib.rs"
    echo "$(grep -oE 'API_MAJOR: u32 = [0-9]+' "$library" | grep -oE '[0-9]+$').$(grep -oE 'API_MINOR: u32 = [0-9]+' "$library" | grep -oE '[0-9]+$')"
}

kitCache="${XDG_CACHE_HOME:-$HOME/.cache}/b173-modport"
# func_ and field_ names of 1.7.10 and later in readable form, used when present
mcpNames="${MCP_NAMES:-$kitCache/mcp_names.zip}"
readonly MCP_NAMES_URL="https://maven.minecraftforge.net/de/oceanlabs/mcp/mcp_stable/12-1.7.10/mcp_stable-12-1.7.10.zip"
readonly JAVA_NEEDED=17

javaMajor()
{
    "${JAVA:-java}" -version 2>&1 | head -1 | sed -E 's/.*version "([0-9]+).*/\1/'
}

vineflowerJar()
{
    local local="$root/b1.7.3_decomp/tools/bin/vineflower-$VINEFLOWER_VERSION.jar"
    local cached="$kitCache/vineflower-$VINEFLOWER_VERSION.jar"
    if [[ -n "${VINEFLOWER:-}" ]]; then echo "$VINEFLOWER"; return; fi
    if [[ -f "$local" ]]; then echo "$local"; return; fi
    if [[ ! -f "$cached" ]]; then
        mkdir -p "$(dirname "$cached")"
        echo "downloading Vineflower $VINEFLOWER_VERSION from Maven Central" >&2
        curl -fsSL "$VINEFLOWER_URL" -o "$cached.part" || fail "Vineflower download failed, set VINEFLOWER to a local jar"
        [[ "$(sha256 "$cached.part")" == "$VINEFLOWER_SHA256" ]] || { rm -f "$cached.part"; fail "Vineflower checksum mismatch"; }
        mv "$cached.part" "$cached"
    fi
    echo "$cached"
}

# skips the windows store stub
runPython()
{
    local candidate
    for candidate in python3 python py; do
        if command -v "$candidate" > /dev/null && "$candidate" -c 'import sys; sys.exit(sys.version_info < (3, 8))' 2> /dev/null; then
            "$candidate" -I "$@"
            return
        fi
    done
    fail "python 3.8 or newer not found"
}

# matches the rewrite launcher data folder
launcherData()
{
    if $windows; then
        echo "$(cygpath -u "$APPDATA")/beta173"
    elif [[ "$(uname -s)" == Darwin ]]; then
        echo "$HOME/Library/Application Support/beta173"
    else
        echo "${XDG_DATA_HOME:-$HOME/.local/share}/beta173"
    fi
}

unzipTo()
{
    runPython -m zipfile -e "$1" "$2"
}

cargoB173()
{
    if command -v cargo-b173 > /dev/null; then
        cargo-b173 b173 "$@"
        return
    fi
    local built="$sdk/target/release/cargo-b173$exe"
    [[ -x "$built" ]] || (cd "$sdk" && cargo build --release -p mod_tool) || fail "cargo-b173 build failed"
    "$built" b173 "$@"
}

# who started the test server, so a session restarts its own and never one of another session
testOwner()
{
    echo "${MODTEST_OWNER:-${CLAUDE_CODE_SESSION_ID:-user}}"
}

# a pid file can outlive its process, so the pid must still be ours
alive()
{
    local pid
    pid="$(cat "$1" 2> /dev/null)" || return 1
    kill -0 "$pid" 2> /dev/null || return 1
    [[ ! -r "/proc/$pid/cmdline" ]] || tr '\0' ' ' < "/proc/$pid/cmdline" | grep -qE 'beta173|tail -f cmd.txt'
}
