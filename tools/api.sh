#!/usr/bin/env bash
# compact b173 mod API index for porting, one line per item, read this instead of the SDK sources
#   api.sh                      every topic below
#   api.sh version              API and ABI version of this SDK
#   api.sh sdk [file]           pub signatures of b173_api, optionally one file (world, register, screen, terrain, ...)
#   api.sh spec [Struct]        fields of a mod_protocol::spec struct (EntitySpec, BlockSpec, ItemSpec, ...)
#   api.sh enum <Name>          variants of a mod_protocol enum (EntityField, EventKind, ModelOp, WorldRequest, ...)
#   api.sh find <word>...       every SDK signature, trait callback, protocol variant and event naming a word, and the
#                               loader hook of a source method (onItemUse, func_77648_a), the fastest way to an API
#   api.sh templates            block and entity template names
#   api.sh events               EventKind names
#   api.sh console              loader dev console usage
#   api.sh hooks                hook catalog names
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
api="$sdk/b173_api/src"
protocol="$sdk/mod_protocol/src"
loader="$game/crates/modloader"

# file:line, the trait or type it belongs to when asked, then the signature
signatures()
{
    local owned="$1"
    shift
    awk -v owned="$owned" '
        FNR == 1 { owner = ""; trait = 0; file = FILENAME; sub(/^\.\//, "", file) }
        /^(pub )?trait / { owner = $0; sub(/^(pub )?trait /, "", owner); sub(/[^A-Za-z0-9_].*/, "", owner); trait = 1 }
        /^impl/ { owner = $0; sub(/^impl(<[^>]*>)? /, "", owner); sub(/^.* for /, "", owner); sub(/[^A-Za-z0-9_].*/, "", owner); trait = 0 }
        /^}/ { owner = ""; trait = 0 }
        / fn overridden\(/ { next }
        /^ *pub (const )?(fn|struct|enum|trait|type) / || /^ *pub const [A-Z_]+: [A-Za-z]+ =/ || /^impl/ || /^pub use/ || (trait && /^    fn /) {
            line = $0
            gsub(/[ \t]+/, " ", line)
            sub(/^ /, "", line)
            sub(/ ?\{.*$/, "", line)
            sub(/ where .*$/, "", line)
            print file ":" FNR " " (owned && owner != "" && line !~ /^impl/ ? owner ":: " : "") line
        }' "$@"
}

sdkIndex()
{
    local file="$1" owned="${2:-0}"
    cd "$api"
    local -a files
    if [[ -n "$file" ]]; then
        mapfile -t files < <(find . -name "$file.rs" -o -path "./$file/*.rs" | sort)
        ((${#files[@]})) || fail "no SDK file $file, one of: $(find . -name '*.rs' | sed 's|^\./||; s|\.rs$||' | sort | tr '\n' ' ')"
    else
        mapfile -t files < <(find . -name '*.rs' ! -name vanilla.rs ! -name dispatch.rs ! -name rt.rs | sort)
    fi
    signatures "$owned" "${files[@]}"
}

findWord()
{
    local word="$1" hits whole
    # the word on its own or as a camel case part, amount is no hit for mount
    local parts="\\b${word,}|${word^}"
    hits="$({
        "$kitTools/py.sh" source.py hook "$word"
        sdkIndex "" 1 | grep -i -- "$word"
        protocolFiles | tr '\n' '\0' | xargs -0 grep -hiE "^    (pub )?[A-Za-z_]*$word" | sed 's/^ */protocol: /' | cut -c1-200 | sort -u
        grep -E '^name = ' "$loader/hooks.toml" | cut -d'"' -f2 | grep -i -- "$word" | sed 's/^/hook: /'
    } || true)"
    if [[ -z "$hits" ]]; then
        hits="$(cd "$api" && grep -rniE --include='*.rs' "^ *//[/!].*$word" . | sed -E 's|^\./||; s/: *\/\/[\/!] ?/ doc: /' | cut -c1-240 | head -12 || true)"
    fi
    whole="$(grep -E -- "$parts|^source: " <<< "$hits" || true)"
    hits="${whole:-$hits}"
    echo "${hits:-nothing names $word, try the beta or loader word for it (api.sh events, templates, spec) before calling it a loader gap}"
}

protocolFiles()
{
    find "$protocol" -name '*.rs' | sort
}

enumVariants()
{
    if [[ "$1" == HostCall ]]; then
        printf 'HostCall is one enum per group, ask for a group: '
        protocolFiles | tr '\n' '\0' | xargs -0 grep -ohE '^pub enum [A-Za-z]+Request' | cut -d' ' -f3 | tr '\n' ' '
        echo
        return
    fi
    protocolFiles | tr '\n' '\0' | xargs -0 awk -v name="$1" 'FNR == 1 { on = 0 } $0 ~ "pub enum " name "( |$)" { on = 1; next } on && /^}/ { on = 0 } on' \
        | grep -vE '^[[:space:]]*//' | grep -oE '^    [A-Z][A-Za-z0-9]*( \{[^}]*\}?|\([^)]*\))?' | sed 's/^    //' | tr '\n' ' '
    echo
}

specFields()
{
    protocolFiles | tr '\n' '\0' | xargs -0 awk -v name="$1" 'FNR == 1 { on = 0 } $0 ~ "pub struct " name "( |$)" { on = 1; print; next } on && /^}/ { on = 0 } on && /pub / { gsub(/^ +/, "  "); print }'
}

templateNames()
{
    printf 'blocks: '
    awk '/BLOCK_TEMPLATES/ { on = 1 } on && /^\];/ { exit } on' "$loader/src/content/templates.rs" | grep -oE 'm_name: "[a-z_]+"' | cut -d'"' -f2 | tr '\n' ' '
    printf '\nentities: '
    awk '/ENTITY_TEMPLATES/ { on = 1 } on && /^\];/ { exit } on' "$loader/src/entities.rs" | grep -oE 'm_name: "[a-z_]+"' | cut -d'"' -f2 | tr '\n' ' '
    echo
}

# a topic quoted as one word
[[ $# -eq 1 && "$1" == *" "* ]] && read -ra topic <<< "$1" && set -- "${topic[@]}"

case "${1:-all}" in
    version)
        echo "api $(apiVersion) abi $(grep -oE 'ABI_VERSION: u32 = [0-9]+' "$protocol/abi/mod.rs" | grep -oE '[0-9]+$')"
        ;;
    sdk) sdkIndex "${2:-}" ;;
    spec)
        if [[ -n "${2:-}" ]]; then specFields "$2"; else grep -oE 'pub (struct|enum) [A-Za-z]+' "$protocol/spec.rs" | cut -d' ' -f3 | tr '\n' ' '; echo; fi
        ;;
    enum) enumVariants "${2:?enum name}" ;;
    templates) templateNames ;;
    events) enumVariants EventKind ;;
    console) grep -oE 'const USAGE: &str = "[^"]+"' "$loader/src/devtools.rs" | cut -d'"' -f2 | sed 's/ | /\n/g' ;;
    hooks) grep -E '^name = ' "$loader/hooks.toml" | cut -d'"' -f2 | tr '\n' ' '; echo ;;
    find)
        : "${2:?word}"
        for word in "${@:2}"; do
            [[ $# -eq 2 ]] || echo "== $word"
            findWord "$word"
        done
        ;;
    all)
        echo "== templates"; templateNames
        echo "== events"; enumVariants EventKind
        echo "== entity fields"; enumVariants EntityField
        echo "== console"; "$0" console
        echo "== spec structs"; "$0" spec
        echo "== sdk"; sdkIndex ""
        ;;
    *) sed -n '2,13p' "$0"; exit 1 ;;
esac
