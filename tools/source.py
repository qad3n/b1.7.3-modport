"""Read a decompiled mod: its classes by kind, gameplay methods, event handlers, config options and recipes.

    py.sh source.py inventory <source folder>    every kind of content, grouped, one line per class or registration
    py.sh source.py handlers <source folder>     gameplay methods and event handlers with the loader hook for each
    py.sh source.py hook <method name>...        the loader hook a source method maps to
    py.sh source.py rename <source folder> <mcp zip or folder>
                                                 func_ and field_ names to MCP names, model classes keep theirs
"""

from __future__ import annotations

import csv
import io
import re
import sys
import zipfile
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from pathlib import Path

METHODS = Path(__file__).with_name("methods.tsv")

# first match wins, tried on the name of the nearest class outside the mod
KINDS = [
    ("tile", r"^(TileEntity|BlockEntity)(?!.*Render)"),
    ("render", r"^Model|Model$|^Render|Render(er)?$|Render(ing)?Handler$"),
    ("particle", r"FX$|Particle"),
    ("ai", r"^EntityAI|Goal$"),
    ("packet", r"Packet|^IMessage|Payload$"),
    ("world", r"WorldGen|WorldProvider|ChunkProvider|ChunkGenerator|ChunkManager|Biome|MapGen|Structure|GenLayer|Teleporter|Dimension|^Feature$"),
    ("screen", r"^Gui|^Container|Container(Screen|Menu)$|Screen$|^Slot|^IGuiHandler$"),
    ("effect", r"^Potion|MobEffect|StatusEffect|^Enchantment"),
    ("command", r"Command"),
    ("mod", r"^BaseMod"),
    ("item", r"^Item(?!Stack)|Item$"),
    ("block", r"^Block|Block$"),
    ("entity", r"^Entity|Entity$|Mob$|Monster$|Animal$|Projectile$"),
]
KIND_PATTERNS = [(kind, re.compile(pattern)) for kind, pattern in KINDS]

CLASS = re.compile(
    r"^[ \t]*(?:(?:public|protected|private|static|final|abstract|sealed|non-sealed|strictfp) +)*"
    r"(class|interface|enum|record) +(\w+)(?:<[^{]*?>)?(?:\([^{]*?\))?(?: +extends +([\w.]+))?[^{;]*?(?: +implements +([\w., <>]+))? *\{",
    re.M,
)
METHOD = re.compile(r"^[ \t]*(?:@\w+ +)*(?:(?:public|protected|final|static|synchronized) +)+(?:<[^>]*> +)?[\w.<>\[\], ?]+? +(\w+)\(", re.M)
EVENT = re.compile(
    r"@(?:SubscribeEvent|ForgeSubscribe|EventHandler|Mod\.EventHandler)\b(?:\([^)]*\))?\s*(?:@\w+(?:\([^)]*\))?\s*)*"
    r"(?:(?:public|private|protected|static|final) +)*\w+ +(\w+)\( *(?:final +)?([\w.]+)"
)
LIFECYCLE = re.compile(r"^FML|ServerStarting|^RegistryEvent|^TextureStitch|^ModelRegistry|^IconRegister")
CONFIG = [
    re.compile(r"\.get\(\s*(?:\"[^\"]*\"|[\w.]+)\s*,\s*\"([^\"]+)\"\s*,\s*([^,;)]+)"),
    re.compile(r"getOrCreate\w*Property\(\s*\"([^\"]+)\"\s*,\s*[\w.\"]+\s*,\s*([^;)]+)"),
    re.compile(r"\.get(?:Boolean|Int|Float|String)\(\s*\"([^\"]+)\"\s*,\s*(?:\"[^\"]*\"|[\w.]+)\s*,\s*([^,;)]+)"),
    re.compile(r"\.getProperty\(\s*\"([^\"]+)\"\s*,\s*([^;)]+)"),
    re.compile(r"\.define(?:InRange|InList|Enum)?\(\s*\"([^\"]+)\"\s*,\s*([^,;)]+)"),
    re.compile(r"@MLProp(?:\([^)]*\))?\s*(?:public +)?(?:static +)?\w+ +(\w+)(?: *= *([^;]+))?"),
]
CONFIG_ID = re.compile(r"\b(id|ID|Id)s?\b|[a-z0-9]I[Dd]s?$|\.(blockId|itemId)$")
RECIPES = re.compile(
    r"\b(?:[aA]dd(?:Shaped|Shapeless|Enchanted|Ore)?Recipe|registerShapeless|[aA]ddSmelting|func_15139[346]_a|func_9200[01]_a|func_77596_b"
    r"|new Shape(?:d|less)OreRecipe)\("
)
REGISTRATIONS = [
    ("registrations", re.compile(r"\bregister\w*\(\s*\"([a-z0-9_:/]+)\"\s*,\s*(?:\(\) *-> *)?new (\w+)")),
    ("set names", re.compile(r"\b(?:setRegistryName|setUnlocalizedName|setBlockName|setItemName|setTranslationKey|func_77655_b|func_149663_c)\(\s*\"([\w.:]+)\"")),
    ("entity ids", re.compile(r"(\w+)\.class\s*,\s*\"([\w.: ]+)\"")),
    ("deferred", re.compile(r"\b([A-Z_]{4,})\.register\(\s*\"([a-z0-9_/]+)\"")),
]
DATA_FILES = ("recipes", "recipe", "loot_tables", "loot_table", "tags", "worldgen", "advancements")
# letters in an obfuscated class name
OBFUSCATED = 3
SRG = re.compile(r"\b(?:func|field)_\d+_\w+\b|\bp_\w?\d+_\d+_\b")


@dataclass
class Class:
    name: str
    path: str
    line: int
    parent: str | None
    form: str
    interfaces: list[str]
    body: str = field(repr=False)
    kind: str = "other"


def hooks() -> dict[str, dict[str, str]]:
    table: dict[str, dict[str, str]] = defaultdict(dict)
    for row in METHODS.read_text(encoding="utf-8").splitlines():
        if row and not row.startswith("#"):
            kind, hook, names = row.split("\t")
            table[kind].update(dict.fromkeys(names.split(), hook))
    return table


def closing(text: str, start: int) -> int:
    depth = 0
    for match in re.finditer(r"\"(?:\\.|[^\"\\\n])*\"|'(?:\\.|[^'\\\n])+'|//[^\n]*|/\*.*?\*/|[{}]", text[start:], re.S):
        depth += {"{": 1, "}": -1}.get(match[0], 0)
        if depth == 0:
            return start + match.end()
    return len(text)


class Source:
    def __init__(self, root: Path):
        self.root = root
        self.files = {path.relative_to(root).as_posix(): path.read_text(encoding="utf-8", errors="replace") for path in sorted(root.rglob("*.java"))}
        if not self.files:
            raise SystemExit(f"no Java source in {root}, run decompile.sh first")
        self.classes: list[Class] = []
        for path, text in self.files.items():
            for match in CLASS.finditer(text):
                body = text[match.start():closing(text, match.end() - 1)]
                parent = match[3].split(".")[-1] if match[3] else None
                interfaces = re.findall(r"\w+", re.sub(r"<[^>]*>|\w+\.", "", match[4] or ""))
                self.classes.append(Class(match[2], path, text.count("\n", 0, match.start(2)) + 1, parent, match[1], interfaces, body))
        self.byName = {found.name: found for found in reversed(self.classes)}
        for found in self.classes:
            # an inner class body belongs to the inner class
            for inner in self.classes:
                if inner is not found and inner.path == found.path and inner.line > found.line and inner.body in found.body:
                    found.body = found.body.replace(inner.body, "", 1)
        for found in self.classes:
            found.kind = self.kind(found)

    def kind(self, found: Class) -> str:
        seen = set()
        ancestor: Class | None = found
        outside = None
        interfaces: list[str] = []
        while ancestor and ancestor.name not in seen:
            seen.add(ancestor.name)
            interfaces += ancestor.interfaces
            outside = ancestor.parent
            ancestor = self.byName.get(outside) if outside else None
        for name in (outside, *interfaces):
            for kind, pattern in KIND_PATTERNS:
                if name and pattern.search(name):
                    return kind
        return "other"

    def methods(self, found: Class, table: dict[str, dict[str, str]]) -> list[tuple[str, str]]:
        known = table.get(found.kind, {})
        names = dict.fromkeys(METHOD.findall(found.body))
        return [(name, known[name]) for name in names if name in known]

    def summary(self, found: Class, table: dict[str, dict[str, str]]) -> str:
        grouped: dict[str, list[str]] = {}
        for name, hook in self.methods(found, table):
            grouped.setdefault(hook, []).append(name)
        return ", ".join(f"{hook.split('::')[-1]}({' '.join(names)})" for hook, names in grouped.items())

    def events(self) -> list[tuple[Class, str, str]]:
        return [(found, name, event.split(".")[-1]) for found in self.classes for name, event in EVENT.findall(found.body) if not LIFECYCLE.search(event)]

    def line(self, found: Class, method: str) -> int:
        text = self.files[found.path]
        start = text.find(found.name)
        match = re.compile(rf"\w +{method}\(").search(text, start)
        return text.count("\n", 0, match.start()) + 1 if match else found.line

    def config(self) -> dict[str, tuple[str, str]]:
        options: dict[str, tuple[str, str]] = {}
        for path, text in self.files.items():
            for pattern in CONFIG:
                for name, default in pattern.findall(text):
                    if not CONFIG_ID.search(name):
                        options.setdefault(name, (default.strip().strip('"'), path))
        return options

    def recipes(self) -> dict[str, int]:
        counts = {path: len(RECIPES.findall(text)) for path, text in self.files.items()}
        return {path: count for path, count in counts.items() if count}

    def data(self) -> Counter:
        counts: Counter = Counter()
        for path in self.root.rglob("data/*/*/**/*.json"):
            parts = path.relative_to(self.root).parts
            folder = parts[parts.index("data") + 2]
            if folder in DATA_FILES:
                counts["/".join(parts[:parts.index("data") + 3])] += 1
        return counts


def section(title: str, rows: list[str]) -> None:
    if rows:
        print(f"== {title} ({len(rows)})")
        print("\n".join(rows))


def inventory(root: Path) -> None:
    source = Source(root)
    outside = [found.parent for found in source.classes if found.parent and found.parent not in source.byName]
    if sum(len(name) <= OBFUSCATED for name in outside) * 2 > len(outside):
        print("warning: parents have obfuscated names and no class can be sorted, see doctor.sh for the mappings and run decompile.sh again")
    kinds = [kind for kind, _ in KINDS] + ["other"]
    for kind in kinds:
        found = [entry for entry in source.classes if entry.kind == kind]
        section(f"{kind} classes", [f"{entry.name} < {entry.parent or ' '.join(entry.interfaces) or entry.form}  {entry.path}:{entry.line}" for entry in found])
    for title, pattern in REGISTRATIONS:
        rows = {" ".join(match) if isinstance(match, tuple) else match for text in source.files.values() for match in pattern.findall(text)}
        section(title, sorted(rows))
    section("event handlers", [f"{found.name}.{name}({event})" for found, name, event in source.events()])
    section("config options", [f"{name} = {default}  {path}" for name, (default, path) in source.config().items()])
    section("recipe calls", [f"{path}: {count}" for path, count in source.recipes().items()])
    section("data files", [f"{folder}: {count}" for folder, count in source.data().items()])
    section("lang files", sorted(path.relative_to(root).as_posix() for path in root.rglob("*") if re.search(r"\.lang$|lang/en_us\.json$", path.as_posix())))


def handlers(root: Path) -> None:
    source = Source(root)
    table = hooks()
    print("== source classes with gameplay methods, as loader hook(source methods)")
    for found in sorted(source.classes, key=lambda entry: (entry.kind, entry.name)):
        methods = source.summary(found, table)
        if methods:
            print(f"{found.kind} {found.name}: {methods}")
    print("== source event handlers")
    for found, name, event in source.events():
        print(f"{found.name}: {name}({event}) {table['event'].get(event, '')}".rstrip())


def hook(names: list[str]) -> None:
    table = hooks()
    for name in names:
        for kind, known in table.items():
            for method, target in known.items():
                if method.lower() == name.lower():
                    print(f"source: {kind} {method} is {target}")


def rename(root: Path, mappings: Path) -> None:
    names = {}
    archive = zipfile.ZipFile(mappings) if mappings.is_file() else None
    for table in ("methods.csv", "fields.csv", "params.csv"):
        text = archive.read(table).decode("utf-8") if archive else (mappings / table).read_text(encoding="utf-8")
        names.update({row[0]: row[1] for row in csv.reader(io.StringIO(text)) if len(row) > 1})
    changed = kept = 0
    source = Source(root)
    models = {found.path for found in source.classes if found.kind == "render" and "addBox" not in found.body and "func_78790_a" in found.body}
    for path, text in source.files.items():
        if path in models:
            kept += 1
            continue
        renamed = SRG.sub(lambda match: names.get(match[0], match[0]), text)
        if renamed != text:
            (root / path).write_text(renamed, encoding="utf-8")
            changed += 1
    print(f"renamed {changed} files to MCP names, {kept} model classes keep SRG names for convert_models.py")


def main() -> None:
    args = sys.argv[1:]
    match args:
        case ["inventory", root]:
            inventory(Path(root))
        case ["handlers", root]:
            handlers(Path(root))
        case ["hook", *names] if names:
            hook(names)
        case ["rename", root, mappings]:
            rename(Path(root), Path(mappings))
        case _:
            raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
