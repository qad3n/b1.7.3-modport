# b1.7.3-modport

A Claude Code skill and scripts for porting Java Minecraft mods to [b1.7.3-rust-rewrite](https://github.com/qad3n/b1.7.3-rust-rewrite). A port is a Rust rewrite of the mod that builds to one `.bmod` for client and server.

## Setup

Put this repo and the game side by side:

```bash
git clone --recurse-submodules https://github.com/qad3n/b1.7.3-rust-rewrite.git b1.7.3_rewrite
git clone https://github.com/qad3n/b1.7.3-modport.git b1.7.3_modport
./b1.7.3_modport/install.sh
```

`install.sh` links the skill and tools into the folder and prints the fix for anything missing. On Windows, use Git Bash.

## Use

Open Claude Code in that folder and run `/modport` with a mod jar.

The scripts also work by hand, from `tools/modport/`:

| Script | What it does |
|---|---|
| `new_port.sh <modid> <jar>` | starts a port in `ports/<modid>` with a list of everything in the mod |
| `ledger.sh <modid> next` | what to build next |
| `api.sh find <word>` | finds the loader API for a word or Java method |
| `test.sh deploy <modid>` | builds it and runs it on a test server |
| `coverage.sh all <modid>` | what the port still lacks |
| `audit.sh <modid>` | code that bypasses the loader's names, tags and registries |
| `gates.sh <modid>` | every check a finished port has to pass |
| `doctor.sh` | checks the setup |

No game or mod assets are included, they come from jars you own.

## License

MIT or Apache 2.0, at your option.
