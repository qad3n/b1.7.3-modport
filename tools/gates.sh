#!/usr/bin/env bash
# every gate a finished port passes, in one call: gates.sh <port>
#   deploy the port first, the errors and the registry report come from its last start
set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

[[ $# -eq 1 ]] || { sed -n '2,3p' "$0"; exit 1; }
port="$(portPath "$1")" || exit 1
modid="$(basename "$port")"
home="${MODTEST_HOME:-$game/target/modtest}"
failed=0

gate()
{
    local name="$1" passed="$2" output="$3"
    if $passed; then
        echo "pass  $name"
    else
        echo "FAIL  $name"
        failed=$((failed + 1))
    fi
    [[ -z "$output" ]] || sed 's/^/      /' <<< "$output"
}

if compgen -G "$home/server/mods/$modid-*.bmod" > /dev/null; then
    hits="$("$kitTools/test.sh" errors | grep -vE '^==|^none$')"
    gate "no error or loader warning" "$([[ -z "$hits" ]] && echo true || echo false)" "$hits"
else
    gate "no error or loader warning" false "$modid is not the deployed port, run test.sh deploy $modid"
fi

names="$("$kitTools/coverage.sh" names "$port" 2>&1)"
gate "source names" "$(grep -q ' 0 source only' <<< "$names" && ! grep -q '^stale' <<< "$names" && echo true || echo false)" "$names"

audit="$("$kitTools/audit.sh" "$port" 2>&1)" && clean=true || clean=false
gate "names, tags, states and registries" $clean "$($clean || echo "$audit")"

ledger="$("$kitTools/ledger.sh" "$port" check 2>&1)" && clean=true || clean=false
gate "ledger" $clean "$ledger"

echo "read  recipe counts, explain every difference"
"$kitTools/coverage.sh" recipes "$port" 2>&1 | sed 's/^/      /'

((failed == 0)) || { echo "$failed gates failed"; exit 1; }
