#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

[[ $# -ge 1 ]] || runPython "$kitTools/ledger.py"
port="$(portPath "$1")"
shift
runPython "$kitTools/ledger.py" "$port" "$@"
