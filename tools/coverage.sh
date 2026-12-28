#!/usr/bin/env bash
# compares what a port registers and handles with what its source mod does, the completeness gate of a port
#   coverage.sh registry <modid> [kind]   what the loader registered for the mod, from the newest log holding its report
#                                         (deploy the port first); kind is block, item, recipe, entity, ...
#   coverage.sh names <port folder>       display names of the source that no registered block, item or lang row carries
#   coverage.sh recipes <port folder>     recipe counts of the source beside the port's registered counts
#   coverage.sh handlers <port folder>    source classes with gameplay methods and event handlers, then the port's
#                                         behaviors and event listeners, to match row by row
#   coverage.sh all <port folder>         names, recipes and handlers
# a line under "source only" is content the port lacks, or beta lacks it and PORT_STATUS.md says so
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

home="${MODTEST_HOME:-$game/target/modtest}"

reportLog()
{
    local modid="$1" log
    while IFS= read -r log; do
        if grep -q "registry::report.*\[$modid\]" "$log" 2> /dev/null; then
            echo "$log"
            return
        fi
    done < <(ls -t "$home/server/console.txt" "$home/console.txt" "$home"/logs/*.log "$game"/target/*/logs/client.log \
        "$game"/target/*/server/console.txt 2> /dev/null)
    fail "no registry report of $modid in a test log: run T/test.sh deploy on the port first"
}

# fills log and rows once per run
readReport()
{
    local modid="$1" newer
    log="$(reportLog "$modid")"
    rows="$({ grep "registry::report" "$log" || true; } | sed -E 's/^.*registry::report:[0-9]+\] //' | { grep -F "[$modid]   " || true; } \
        | sed -E "s/^\[$modid\] +//" | awk '!seen[$0]++')"
    newer="$(find "$ports/$modid/src" "$ports/$modid/data" -type f -newer "$log" 2> /dev/null | head -1 || true)"
    [[ -z "$newer" ]] || echo "stale: ${newer#"$ports/"} changed after $log was written, deploy before trusting this" >&2
}

reportRows()
{
    echo "$rows"
}

registry()
{
    local modid kind="${2:-}"
    modid="$(basename "${1:?modid}")"
    readReport "$modid"
    if [[ -n "$kind" ]]; then
        reportRows | awk -v kind="$kind" '$1 == kind' | cut -d' ' -f2- | cut -c1-200
        return
    fi
    echo "log: $log"
    reportRows | awk '{ count[$1]++; names[$1] = names[$1] " " $2 } END { for (kind in count) printf "== %s (%d)\n%s\n", kind, count[kind], names[kind] }' \
        | sed "s/ $modid:/ /g"
}

portOf()
{
    port="$(portPath "${1:?port folder}")"
    modid="$(basename "$port")"
    src="$port/reference/src"
    [[ -d "$src" ]] || fail "no reference/src in $port"
}

lower()
{
    tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/ /g; s/^ +| +$//g' | sort -u
}

sourceNames()
{
    {
        find "$src" \( -name 'en_US.lang' -o -name 'en_us.lang' \) -print0 | { xargs -0 -r grep -hE '^(item|tile|block|entity)\.[^=]*=' || true; } | cut -d= -f2-
        find "$src" -name 'en_us.json' -print0 | { xargs -0 -r grep -hoE '"(item|block|entity)\.[^"]*": *"[^"]*"' || true; } | sed -E 's/^[^:]*: *"//; s/"$//'
        { grep -rhoE --include='*.java' '(AddName|addName|AddLocalization|addNameForObject)\([^;]*"[^"]+"\)' "$src" || true; } | sed -E 's/.*"([^"]+)"\)$/\1/'
    } | tr -d '\r' | lower
}

portNames()
{
    {
        reportRows | { grep -E '^(block|item|entity) ' || true; } | { grep -oE ' name .*' || true; } \
            | sed -E 's/^ name //; s/ (template|stack|durability|tool|armor|food|block item|record|texture|light|tile entity|material|container|size|health)( .*)?$//'
        reportRows | { grep -E '^(block|item|entity) ' || true; } | cut -d' ' -f2 | sed -E "s/^$modid://; s/_/ /g"
        find "$port/assets" "$game"/target/*/.cache/mods/assets/"$modid" -name 'en_US.lang' -print0 2> /dev/null \
            | { xargs -0 -r grep -hE '^(item|tile|entity)\.[^=]*=' || true; } | cut -d= -f2-
    } | tr -d '\r' | lower
}

names()
{
    local source ported missing listed
    source="$(sourceNames)"
    ported="$(portNames)"
    missing="$(comm -23 <(echo "$source") <(echo "$ported"))"
    # a name PORT_STATUS.md or the ledger accounts for needs no second look
    listed="$({ cat "$port/PORT_STATUS.md" "$port/ledger.tsv" 2> /dev/null || true; } | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/ /g' | tr '\n' ' ')"
    local -i total
    total="$(grep -c . <<< "$missing" || true)"
    missing="$(while IFS= read -r name; do [[ -z "$name" || " $listed " == *" $name "* ]] || echo "$name"; done <<< "$missing")"
    echo "== names: $(grep -c . <<< "$source" || true) in the source, $(grep -c . <<< "$missing" || true) source only, $((total - $(grep -c . <<< "$missing" || true))) more accounted for in PORT_STATUS.md or the ledger"
    [[ -z "$missing" ]] || echo "$missing" | tr '\n' ';' | fold -s -w 160
    echo
}

count()
{
    { grep -rhoE --include='*.java' "$1" "$src" || true; } | wc -l
}

recipes()
{
    echo "== recipes, source calls beside registered rows (helpers and loops make the source count a floor)"
    printf 'source: shaped %s, shapeless %s, smelting %s, other register calls %s\n' \
        "$(count '\b(AddRecipe|addRecipe|addShapedRecipe|addEnchantedRecipe)\(')" \
        "$(count '\b(AddShapelessRecipe|addShapelessRecipe|registerShapeless)\(')" \
        "$(count '\b(AddSmelting|addSmelting|func_151394_a|func_151396_a|func_151393_a)\(')" \
        "$(count '^\s*(register|addRecipe)\("[a-z_0-9]+", *new ItemStack')"
    printf 'port:   shaped %s, shapeless %s, smelting %s, machine jobs and pages %s\n' \
        "$(reportRows | grep -cE '^recipe [^ ]+ #[0-9]+ shaped' || true)" \
        "$(reportRows | grep -cE '^recipe [^ ]+ #[0-9]+ shapeless' || true)" \
        "$(reportRows | grep -c '^smelting ' || true)" \
        "$({ grep -rhoE --include='*.rs' '\bjob\(|\.machines\(\)\.(recipe|job|page)' "$port/src" || true; } | wc -l)"
    echo "list the port's rows: coverage.sh registry $modid recipe"
}

handlers()
{
    "$kitTools/py.sh" source.py handlers "$src"
    echo "== port behaviors"
    { grep -rnE --include='*.rs' 'impl (Item|Block|Entity|Tile|Effect)Behavior for' "$port/src" || true; } \
        | sed -E "s|^$port/src/||; s|:[0-9]+:impl ([A-Za-z]+)Behavior for ([A-Za-z0-9_]+).*| \1 \2|" \
        | awk '{ rows[$2] = rows[$2] " " $3 "(" $1 ")" } END { for (kind in rows) print kind ":" rows[kind] }' | fold -s -w 160
    echo "== port event listeners"
    { grep -rnoE --include='*.rs' 'events\(\)\.on::<[A-Za-z]+>' "$port/src" || true; } \
        | sed -E "s|^$port/src/||; s|:[0-9]+:events\(\)\.on::<([A-Za-z]+)>| \1|" \
        | awk '{ rows[$2] = rows[$2] " " $1 } END { for (event in rows) print event ":" rows[event] }' | sort
}

case "${1:-}" in
    registry) registry "${2:-}" "${3:-}" ;;
    names | recipes | handlers | all)
        portOf "${2:-}"
        [[ "$1" == handlers ]] || readReport "$modid"
        if [[ "$1" == all ]]; then names; recipes; handlers; else "$1"; fi
        ;;
    *) sed -n '2,11p' "$0"; exit 1 ;;
esac
