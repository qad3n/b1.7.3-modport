"""The port's ledger: one row per piece of the source mod, kept in <port>/ledger.tsv and only changed through this tool.

    ledger.sh <port> seed                       add a row for everything in reference/src that has none yet
    ledger.sh <port> next [kind]                where the port stands and the rows to build now, the start of every session
    ledger.sh <port> now <text>                 save the current position and next step for whoever continues
    ledger.sh <port> set <rows> <state> [note]  rows are ids (4,7-12) or a name pattern ('ItemTF*')
    ledger.sh <port> add <kind> <what> [note]   a row the scan cannot see, kind bug for a bug to fix later
    ledger.sh <port> find <word>                rows naming the word
    ledger.sh <port> stat                       counts per kind and state
    ledger.sh <port> check                      the final gate, clean when every source piece has a closed row

States: todo, loader (waits for a loader addition), built (written, not proven), ask (waits for the user), and the
closed ones: proven, eyes (built, a person must look), form (beta's form of it), out (left out).
Every closed state and ask need a note with the reason. A proven note says how:
    console: <command and the result it printed>
    read: <source method> = <port function>, <the rules and numbers compared>
    gate: <tool that shows it>
"""

from __future__ import annotations

import fnmatch
import re
import sys
from collections import Counter, defaultdict
from dataclasses import astuple, dataclass
from pathlib import Path

# python runs isolated and leaves this folder off the path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import source as scanner  # noqa: E402

FILE = "ledger.tsv"
NOW = "# now: "
OPEN = ("todo", "loader")
CLOSED = ("proven", "eyes", "form", "out")
STATES = (*OPEN, "built", "ask", *CLOSED)
NOTED = ("ask", *CLOSED)
PROOFS = ("console:", "read:", "gate:")
# build order
KINDS = ("block", "item", "recipe", "config", "effect", "world", "entity", "ai", "render", "particle", "tile", "screen", "packet", "event", "mod", "command", "other", "bug")
SHOWN = 6
LISTED = 30
# content with no class of its own, closed as out when the mod has none
STANDING = [
    ("item", "items and blocks without a class", "coverage.sh names lists them by display name"),
    ("item", "tags the content joins", "ctx.tags(), .tag()"),
    ("recipe", "smelting and fuels", "ctx.recipes().smelting, fuel"),
    ("recipe", "chest loot, block and mob drops", "ctx.loot()"),
    ("world", "ores, plants and trees in vanilla dimensions", "ctx.worldgen()"),
    ("entity", "natural spawns, weights and biomes", "SpawnSpec, modifySpawns"),
    ("event", "key bindings", "ctx.keybinds()"),
    ("event", "HUD and overlays", "ctx.screens().hud"),
    ("other", "achievements, stats and damage types", "ctx.achievements(), stats(), damageTypes()"),
    ("other", "sounds and music", "assets.toml, played as <modid>.<path>"),
    ("other", "names and text", "lang/en_US.lang, translate"),
]


@dataclass
class Row:
    id: int
    kind: str
    what: str
    source: str
    hooks: str
    state: str = "todo"
    note: str = ""


def clean(text: str) -> str:
    return " ".join(text.split())


class Ledger:
    def __init__(self, port: Path):
        self.port = port
        self.path = port / FILE
        self.now = ""
        self.rows: list[Row] = []
        for line in self.path.read_text(encoding="utf-8").splitlines() if self.path.exists() else []:
            if line.startswith(NOW):
                self.now = line[len(NOW):]
            elif line and not line.startswith("#"):
                number, *cells = line.split("\t")
                self.rows.append(Row(int(number), *cells))

    def save(self) -> None:
        lines = [f"{NOW}{self.now}", "# id\tkind\twhat\tsource\tloader\tstate\tnote", *("\t".join(map(str, astuple(row))) for row in self.rows)]
        partial = self.path.with_suffix(".part")
        partial.write_text("\n".join(lines) + "\n", encoding="utf-8")
        partial.replace(self.path)

    def add(self, kind: str, what: str, place: str = "", hooks: str = "", note: str = "") -> Row:
        row = Row(max((row.id for row in self.rows), default=0) + 1, kind, clean(what), place, clean(hooks), note=clean(note))
        self.rows.append(row)
        return row

    def missing(self) -> list[tuple[str, str, str, str]]:
        known = {(row.kind, row.what) for row in self.rows}
        return [piece for piece in pieces(self.port / "reference/src") if (piece[0], clean(piece[1])) not in known]

    def select(self, wanted: str) -> list[Row]:
        if re.fullmatch(r"[\d,\-]+", wanted):
            ids: set[int] = set()
            for part in wanted.split(","):
                first, _, last = part.partition("-")
                ids.update(range(int(first), int(last or first) + 1))
            return [row for row in self.rows if row.id in ids]
        return [row for row in self.rows if fnmatch.fnmatchcase(row.what, wanted)]

    def counts(self) -> str:
        states = Counter(row.state for row in self.rows)
        return f"{len(self.rows)} rows: " + ", ".join(f"{states[state]} {state}" for state in STATES if states[state])


def pieces(root: Path) -> list[tuple[str, str, str, str]]:
    source = scanner.Source(root)
    table = scanner.hooks()
    found = []
    others = defaultdict(list)
    for entry in source.classes:
        if entry.kind == "other":
            others[str(Path(entry.path).parent)].append(entry.name)
        elif entry.form != "interface":
            found.append((entry.kind, entry.name, f"{entry.path}:{entry.line}", source.summary(entry, table)))
    found += [("event", f"{entry.name}.{name}({event})", f"{entry.path}:{source.line(entry, name)}", table["event"].get(event, "")) for entry, name, event in source.events()]
    found += [("config", name, path, f"default {default}") for name, (default, path) in source.config().items()]
    found += [("recipe", f"recipes in {path}", path, f"{count} calls") for path, count in source.recipes().items()]
    found += [("recipe", f"data files {folder}", folder, f"{count} files") for folder, count in source.data().items()]
    found += [("other", f"helpers in {folder}", folder, " ".join(names)) for folder, names in others.items()]
    found += [(kind, what, "", hooks) for kind, what, hooks in STANDING]
    return list({piece[:2]: piece for piece in reversed(found)}.values())[::-1]


def show(row: Row) -> None:
    print(f"{row.id} {row.kind} {row.what} [{row.state}]" + "".join(f"  {part}" for part in (row.source, row.hooks, row.note) if part))


def seed(ledger: Ledger) -> None:
    added = [ledger.add(*piece) for piece in ledger.missing()]
    ledger.rows.sort(key=lambda row: (KINDS.index(row.kind), row.id))
    ledger.save()
    print(f"added {len(added)} rows, {ledger.counts()}")


def following(ledger: Ledger, kind: str | None) -> None:
    print(f"now: {ledger.now or 'nothing saved, set it with: ledger.sh <port> now <text>'}")
    print(ledger.counts())
    waiting = [row for row in ledger.rows if row.state == "ask"]
    for state in OPEN:
        for wanted in [kind] if kind else KINDS:
            rows = [row for row in ledger.rows if row.kind == wanted and row.state == state]
            if rows:
                print(f"== next: {wanted}, {len(rows)} {state}")
                for row in rows[:SHOWN]:
                    show(row)
                return
    unproven = [row for row in ledger.rows if row.state == "built" and kind in (None, row.kind)]
    print(f"== nothing to build, {len(unproven)} to prove, {len(waiting)} waiting for the user")
    for row in (unproven + waiting)[:SHOWN]:
        show(row)


def change(ledger: Ledger, wanted: str, state: str, note: str) -> None:
    if state not in STATES:
        raise SystemExit(f"unknown state {state}, one of: {' '.join(STATES)}")
    if state in NOTED and not note:
        raise SystemExit(f"{state} needs a note with the reason")
    if state == "proven" and not note.startswith(PROOFS):
        raise SystemExit(f"a proven note starts with one of: {' '.join(PROOFS)}")
    rows = ledger.select(wanted)
    if not rows:
        raise SystemExit(f"no row matches {wanted}")
    for row in rows:
        row.state = state
        row.note = clean(note) or row.note
    ledger.save()
    print(f"{len(rows)} {state}: {' '.join(row.what for row in rows[:SHOWN])}{' ...' if len(rows) > SHOWN else ''}")
    print(ledger.counts())


def stat(ledger: Ledger) -> None:
    for kind in KINDS:
        states = Counter(row.state for row in ledger.rows if row.kind == kind)
        if states:
            print(f"{kind}: " + ", ".join(f"{states[state]} {state}" for state in STATES if states[state]))


def check(ledger: Ledger) -> None:
    missing = ledger.missing()
    left = [row for row in ledger.rows if row.state not in CLOSED]
    for kind, what, place, _ in missing[:LISTED]:
        print(f"no row: {kind} {what}  {place}")
    for row in left[:LISTED]:
        show(row)
    print(ledger.counts())
    for state in ("form", "out", "eyes"):
        for note, count in Counter(row.note for row in ledger.rows if row.state == state).most_common():
            print(f"{state} {count}: {note}")
    if missing or left:
        raise SystemExit(f"{len(missing)} source pieces without a row (run seed), {len(left)} rows not closed")
    print("clean")


def main() -> None:
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    ledger = Ledger(Path(sys.argv[1]))
    match sys.argv[2:]:
        case ["seed"]:
            seed(ledger)
        case _ if not ledger.rows:
            raise SystemExit(f"no {FILE} in {ledger.port}, run: ledger.sh <port> seed")
        case ["next", *kind] if len(kind) < 2:
            following(ledger, kind[0] if kind else None)
        case ["now", *words] if words:
            ledger.now = clean(" ".join(words))
            ledger.save()
        case ["set", wanted, state, *note]:
            change(ledger, wanted, state, " ".join(note))
        case ["add", kind, what, *note] if kind in KINDS:
            show(ledger.add(kind, what, note=" ".join(note)))
            ledger.save()
        case ["find", word]:
            for row in ledger.rows:
                if word.lower() in "\t".join(map(str, astuple(row))).lower():
                    show(row)
        case ["stat"]:
            stat(ledger)
        case ["check"]:
            check(ledger)
        case _:
            raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
