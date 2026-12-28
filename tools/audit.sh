#!/usr/bin/env bash
# code that bypasses names, tags, states and registries, clean when none
#   audit.sh <port folder>
# a hit that is right to stay goes in PORT_STATUS.md under "## Audit exceptions" as: - <rule> <file>: <reason>
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

[[ $# -eq 1 ]] || { sed -n '2,4p' "$0"; exit 1; }
port="$(portPath "$1")"
src="$port/src"
[[ -d "$src" ]] || fail "no src folder in $1"

found=0
excused="$(awk '/^## / { on = /^## Audit exceptions/ } on && /^- / { print $2, $3 }' "$port/PORT_STATUS.md" 2> /dev/null | sed 's/:$//' || true)"

# drops hits PORT_STATUS.md excuses
report()
{
    local rule="$1" label="$2" hits
    hits="$(awk -F: -v rule="$rule" -v excused="$excused" '
        BEGIN { count = split(excused, rows, "\n"); for (i = 1; i <= count; i++) skip[rows[i]] = 1 }
        !((rule " " $1) in skip)')"
    [[ -n "$hits" ]] || return 0

    found=1
    echo "== $rule: $label ($(wc -l <<< "$hits"))"
    echo "$hits"
}

# rule, label, regex per Rust line
rules=(
    ids "numeric id lookups, use world.is, blockIs or ItemRef::is"
    'resolve\(RegistryKind::(Block|Item)|Blocks\.id\(|Items\.get\([^)]*\)[^;]*\.id\(\)|\b(block|item)Id\(|ids::(block|item)\('
    compare "comparisons against numeric block ids, use world.is or world.tagged"
    '\.block\([^)]*\) *(==|!=) *[1-9a-zA-Z]|(==|!=) *Some\((block|id|here|below|above)\)|(==|!=) *[a-z]*\.block\('
    meta "metadata bits, register named states and use StateData"
    '\b(meta|metadata)[A-Za-z]* *(&|\||>>|<<) *(0x)?[0-9]+|setMeta\(|\.meta\(\)'
    place "blocks placed by number, use world.place or world.setBlockState"
    'setBlock(Quiet)?\(|swapBlock\('
    items "numeric items, use ItemRef::Named"
    'ItemRef::Numeric\([^_)]|ItemStack::of\([0-9]'
    sheet "vanilla textures by sheet slot, use minecraft:block/<sprite> or minecraft:item/<sprite>"
    'minecraft:(terrain|items)/[0-9{]'
    populate "chunk populate handlers and generators on vanilla dimensions, register named features with ctx.worldgen()"
    'on::<ChunkPopulate>|generator\("minecraft:'
    models "models and textures picked by metadata, use ctx.blocks().stateModel and textureFor"
    'fn texture\(&self, [a-z]+: i32, meta: i32\)|metas: (vec!\[[0-9]|[a-z_:]*metas\()'
    decay "leaf decay set by hand, tag logs and leaves or use world.checkLeafDecay"
    'setProperty\([^,]*, *"check_decay"|\| *CHECK_DECAY'
)

for ((i = 0; i < ${#rules[@]}; i += 3)); do
    report "${rules[i]}" "${rules[i + 1]}" < <(grep -rnE --include='*.rs' "${rules[i + 2]}" "$src" | sed "s|^$src/||" || true)
done

# two or more names side by side, one alone on its line is an argument and tags.rs fills the tags
report names "lists of vanilla names, use or add a tag" < <(find "$src" -name '*.rs' ! -name tags.rs -print0 | sort -z | xargs -0 -r awk '
    function flush() { if (run > 1) print file ":" first ": " names; run = 0; names = "" }
    FNR == 1 { flush(); file = FILENAME }
    /^[ \t]*"minecraft:[a-z_\/]+",?[ \t]*$/ {
        name = $0; gsub(/[ \t",]/, "", name)
        if (!run++) first = FNR
        names = names name " "
        next
    }
    { flush() }
    /\[[ \t]*"minecraft:[a-z_\/]+",[ \t]*"minecraft:/ { line = $0; sub(/^[ \t]+/, "", line); print FILENAME ":" FNR ": " line }
    END { flush() }' | sed "s|^$src/||")

report idsfile "private id cache, the SDK caches names and tags per content epoch" < <(find "$src" -name ids.rs | sed "s|^$src/||")

if ((found == 0)); then
    echo "clean"
fi

exit "$found"
