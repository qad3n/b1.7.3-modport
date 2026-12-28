# b1.7.3-modport

A Claude Code skill and a few scripts for porting Minecraft Java mods to the
[b1.7.3_rewrite](https://github.com/qad3n/b1.7.3-rust-rewrite) mod loader. A port is a Rust rewrite of the mod that
builds to one `.bmod` file for both client and server.

## Setup

Put this repo and the rewrite side by side in one folder:

```bash
git clone --recurse-submodules https://github.com/qad3n/b1.7.3-rust-rewrite.git b1.7.3_rewrite
git clone https://github.com/qad3n/b1.7.3-modport.git b1.7.3_modport
./b1.7.3_modport/install.sh
```

`install.sh` links the skill and tools into the folder and checks what is missing. Each missing item comes with the
command that fixes it.

On Windows, run the commands in Git Bash, which comes with Git for Windows and is what Claude Code uses there.

## Use

Open Claude Code in that folder and run `/modport` with a mod jar. The scripts in `tools/` also work by hand:

- `new_port.sh <modid> <jar>` starts a port in `ports/<modid>` with a ledger of everything the mod contains
- `ledger.sh <modid> next` shows where the port stands and what to build next
- `api.sh find <word>` finds the loader API for a word or a Java method name
- `test.sh deploy <modid>` builds it and runs it on a test server
- `gates.sh <modid>` runs every check a finished port passes
- `coverage.sh all <modid>` lists source content and behavior the port lacks
- `audit.sh <modid>` lists code that bypasses the loader's names, tags and registries
- `doctor.sh` checks the setup again

No game or mod assets are included. They come from jars you own.

## License

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or [MIT license](LICENSE-MIT) at your
option.
