#!/usr/bin/env bash
# sets up a port: manifests, assets.toml, decompile, inventory and a seeded ledger
#   new_port.sh <modid> <jar> [name] [more archives]
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
[[ $# -ge 2 ]] || { sed -n '2,3p' "$0"; exit 1; }
modid="$1"
jar="$(absPath "$2")"
name="${3:-$modid}"
port="$ports/$modid"

[[ "$modid" =~ ^[a-z0-9_]{2,64}$ ]] || fail "mod id $modid must match [a-z0-9_]{2,64}"
[[ -e "$port" ]] && fail "$port exists, continue it with: ledger.sh $modid next (no ledger yet: decompile.sh $port <jar>, then ledger.sh $modid seed)"
(($(javaMajor) >= JAVA_NEEDED)) || fail "java $JAVA_NEEDED or newer needed to decompile"
for archive in "${@:4}"; do absPath "$archive" > /dev/null; done
monorepo=false
[[ -d "$ports" ]] && git -C "$ports" rev-parse --is-inside-work-tree > /dev/null 2>&1 && monorepo=true
mkdir -p "$port/src" "$port/tools" "$port/reference/src"
cd "$port"

cat > Cargo.toml <<EOF
[package]
name = "$modid"
version = "0.1.0"
edition = "2024"
publish = false

[lib]
crate-type = ["cdylib"]

[dependencies]
b173_api = { path = "../../b1.7.3_rewrite/vendor/b1.7.3-modding-sdk/b173_api" }
serde = { version = "1", default-features = false, features = ["alloc", "derive"] }

[lints.rust]
non_snake_case = "allow"

[lints.clippy]
too_many_arguments = "allow"

[profile.release]
opt-level = "s"
lto = true
codegen-units = 1
panic = "abort"
strip = "debuginfo"

[workspace]
EOF

cat > mod.toml <<EOF
id = "$modid"
version = "0.1.0"
name = "$name"
description = "Port of $name to b1.7.3"
authors = ["original authors", "b173 port"]
license = "see the original mod, art built from the player's own download"
api = "$(apiVersion)"
side = "both"

[depends]
loader = ">=0.1"
EOF

cat > src/lib.rs <<'EOF'
use b173_api::prelude::*;

#[mod_main]
fn register(_ctx: &mut RegisterCtx) -> Result<()>
{
    Ok(())
}
EOF

$monorepo || printf 'target/\nreference/\nCargo.lock\n' > .gitignore
cat > rustfmt.toml <<'EOF'
edition = "2024"
unstable_features = true
max_width = 120
use_small_heuristics = "Max"
single_line_if_else_max_width = 50
tab_spaces = 4
newline_style = "Unix"
brace_style = "AlwaysNextLine"
control_brace_style = "AlwaysNextLine"
fn_single_line = true
where_single_line = true
empty_item_single_line = true
hex_literal_case = "Upper"
imports_granularity = "Module"
group_imports = "One"
use_field_init_shorthand = true
blank_lines_upper_bound = 1
EOF

cat > README.md <<EOF
# $name

Port of $name to the b1.7.3_rewrite mod loader. One \`.bmod\` runs on the client and the server.

## Assets

The textures, sounds and lang files belong to the original authors and are not in this repository or in the \`.bmod\`.
Put your own \`$(basename "$jar")\` in the game's \`mods/${modid}_assets/\` folder. On its next launch the client builds
the mod's art from it, following \`assets.toml\`.
EOF

cat > PORT_STATUS.md <<EOF
# $name port status

Source: $(basename "$jar") (\`reference/src\`, Vineflower decompile, never committed).
Target: b1.7.3_rewrite mod loader, one \`$modid-<version>.bmod\` for client and server.
Assets: \`assets.toml\` builds the art from \`mods/${modid}_assets/$(basename "$jar")\`, never committed or packed.

The rows are in \`ledger.tsv\`, read and changed with \`tools/modport/ledger.sh $modid\` only.

## Design

## Beta differences

## Source bugs fixed

## Loader additions

## Audit exceptions

## Not checked
EOF

echo "== assets.toml"
runPython "$kitTools/recipe.py" "$jar" "$modid"

$monorepo || git init -q

"$kitTools/decompile.sh" "$port" "$jar" "${@:4}"
echo "== ledger"
"$kitTools/ledger.sh" "$port" seed
