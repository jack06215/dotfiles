#!/usr/bin/env python3
"""Mechanical checks for a repo book. Standard library only, Python 3.9+.

    book.py lint   [--book DIR]             links, citations, ledger, terms, wording
    book.py drift  [--book DIR] [--chapter ID] [--run]
                                            what the code has changed under each chapter
    book.py stamp  [--book DIR] [--chapter ID] [--all]
                                            fill in ledger hashes from the working tree
    book.py pin    [--book DIR] --chapter ID
                                            move a chapter to HEAD once drift is clean

lint and drift change nothing. stamp writes the ledger. pin writes the
chapter, the ledger and book.json. Exit status: 0 clean, 1 findings, 2 usage.

`drift --run` also executes the shell scripts in <book>/.book/checks, so use it
only on a repository whose scripts you would run anyway.
"""
from __future__ import annotations

import argparse
import csv
import fnmatch
import hashlib
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

LEDGER_COLUMNS = ["id", "section", "kind", "source", "lines", "expect", "claim"]
KINDS = {"code", "count", "commit", "doc", "run", "owner"}


class Book:
    def __init__(self, book_dir: str):
        self.dir = Path(book_dir).resolve()
        config = self.dir / ".book" / "book.json"
        if not config.is_file():
            sys.exit(f"book.py: {config} not found; pass --book, or start the book with the plan workflow")
        self.config_path = config
        self.config = json.loads(config.read_text(encoding="utf-8"))
        self.root = Path(self.git("rev-parse", "--show-toplevel", cwd=self.dir).strip())

    def git(self, *args: str, cwd: Path | None = None, check: bool = True) -> str:
        done = subprocess.run(
            ["git", "-c", "core.quotepath=off", *args],
            cwd=cwd or self.root, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )
        if done.returncode and check:
            sys.exit(f"book.py: git {' '.join(args)}: {done.stderr.strip()}")
        return done.stdout if done.returncode == 0 else ""

    def has_commit(self, sha: str) -> bool:
        return bool(self.git("rev-parse", "--verify", "--quiet", f"{sha}^{{commit}}", check=False).strip())

    @property
    def chapters(self) -> list[dict]:
        return self.config["chapters"]

    def chapter(self, cid: str) -> dict:
        for c in self.chapters:
            if c["id"] == cid:
                return c
        sys.exit(f"book.py: no chapter {cid} in {self.config_path}")

    def written(self, cid: str | None = None) -> list[dict]:
        pool = [self.chapter(cid)] if cid else self.chapters
        return [c for c in pool if (self.dir / c["file"]).is_file()]

    def ledger_path(self, chapter: dict) -> Path:
        return self.dir / ".book" / "ledger" / f"{chapter['id']}.tsv"

    def ledger(self, chapter: dict) -> list[dict]:
        path = self.ledger_path(chapter)
        if not path.is_file():
            return []
        with path.open(encoding="utf-8", newline="") as fh:
            return [
                {k: (row.get(k) or "") for k in LEDGER_COLUMNS}
                for row in csv.DictReader(fh, delimiter="\t", quoting=csv.QUOTE_NONE)
            ]

    def save_ledger(self, chapter: dict, rows: list[dict]) -> None:
        lines = ["\t".join(LEDGER_COLUMNS)]
        lines += ["\t".join(r[k].replace("\t", " ").replace("\n", " ") for k in LEDGER_COLUMNS) for r in rows]
        self.ledger_path(chapter).write_text("\n".join(lines) + "\n", encoding="utf-8")

    def source(self, rel: str) -> Path | None:
        """A repository file named in the ledger, or None if it is missing or outside the repository."""
        path = (self.root / rel).resolve()
        inside = path == self.root.resolve() or self.root.resolve() in path.parents
        return path if inside and path.is_file() else None

    def tracked(self) -> list[str]:
        if not hasattr(self, "_tracked"):
            self._tracked = self.git("ls-files").splitlines()
        return self._tracked

    def reader_files(self) -> list[Path]:
        """Everything a reader sees. Term and name checks cover all of it, not only the chapters."""
        return sorted(p for p in self.dir.rglob("*.md") if ".book" not in p.relative_to(self.dir).parts)


# ---------------------------------------------------------------- evidence ---


def block_hash(lines: list[str]) -> str:
    return hashlib.sha256("\n".join(x.rstrip() for x in lines).encode()).hexdigest()[:16]


def parse_range(text: str) -> tuple[int, int] | None:
    m = re.fullmatch(r"(\d+)(?:-(\d+))?", text.strip())
    if not m:
        return None
    a = int(m[1])
    b = int(m[2] or m[1])
    return (a, b) if 1 <= a <= b else None


def read_lines(path: Path) -> list[str]:
    return path.read_text(encoding="utf-8", errors="replace").splitlines()


def matches(path: str, patterns: list[str]) -> bool:
    for p in patterns:
        if p.endswith("/**"):
            if path.startswith(p[:-2]):
                return True
        elif fnmatch.fnmatchcase(path, p):
            return True
    return False


def check_code(book: Book, row: dict) -> tuple[str, str]:
    """OK, MOVED <new range>, CHANGED, GONE or BAD, for one cited block."""
    rng = parse_range(row["lines"])
    if not rng:
        return "BAD", f"lines must look like 12-19, not {row['lines']!r}"
    path = book.source(row["source"])
    if not path:
        return "GONE", "the file no longer exists"
    if not row["expect"]:
        return "BAD", "not stamped yet; run book.py stamp"
    lines = read_lines(path)
    a, b = rng
    if b <= len(lines) and block_hash(lines[a - 1:b]) == row["expect"]:
        return "OK", ""
    n = b - a + 1
    hits = [i + 1 for i in range(len(lines) - n + 1) if block_hash(lines[i:i + n]) == row["expect"]]
    if hits:
        s = min(hits, key=lambda x: abs(x - a))
        return "MOVED", f"{s}-{s + n - 1}"
    return "CHANGED", "the cited lines are different now"


def check_count(book: Book, row: dict) -> tuple[str, str]:
    n = sum(matches(f, row["source"].split()) for f in book.tracked())
    return ("OK", "") if str(n) == row["expect"] else ("CHANGED", f"the book says {row['expect']}, now {n}")


def evaluate(book: Book, row: dict) -> tuple[str, str]:
    if row["kind"] == "code":
        return check_code(book, row)
    if row["kind"] == "count":
        return check_count(book, row)
    if row["kind"] not in KINDS:
        return "BAD", f"unknown kind {row['kind']!r}"
    return "OK", ""


# ------------------------------------------------------------------- drift ---


def cmd_drift(book: Book, args) -> int:
    findings = 0
    head = book.git("rev-parse", "HEAD").strip()
    watched: list[str] = []
    oldest: list[str] = []
    for ch in book.written(args.chapter):
        pin = ch["commit"]
        watch = ch.get("watch", [])
        watched += watch
        rows = book.ledger(ch)
        print(f"## Chapter {ch['id']}: {ch['title']}")
        print(f"pinned {pin[:7]}, HEAD {head[:7]}\n")

        stale = [(r, *evaluate(book, r)) for r in rows]
        stale = [(r, s, d) for r, s, d in stale if s != "OK"]
        if stale:
            print("| claim | status | section | source | detail |\n|---|---|---|---|---|")
            for r, s, d in stale:
                where = r["source"] + (f":{r['lines']}" if r["lines"] else "")
                print(f"| {r['id']} | {s} | #{r['section']} | {where} | {d} |")
            print()
            findings += sum(s != "MOVED" for _, s, _ in stale)
        else:
            print(f"All {len(rows)} ledger rows still hold.\n")

        if not book.has_commit(pin):
            print(f"Commit {pin[:7]} is not in this clone, so changes since it cannot be listed. Fetch more history.\n")
            findings += 1
        elif pin != head:
            oldest.append(pin)
            cited = {r["source"] for r in rows if r["kind"] == "code"}
            names = book.git("diff", "--name-status", "--no-renames", f"{pin}..HEAD").splitlines()
            changed = [tuple(x.split("\t", 1)) for x in names]
            mine = [(s, f) for s, f in changed if matches(f, watch) or f in cited]
            if mine:
                print(f"{len(mine)} watched file(s) changed since the pin. Read these diffs: a change can")
                print("make the chapter incomplete even when every cited line still matches.\n")
                for s, f in mine:
                    print(f"- {s} {f}{' (cited)' if f in cited else ''}")
                    findings += f not in cited
                print("\nCommits:")
                print(book.git("log", "--no-merges", "--format=- %h %s", f"{pin}..HEAD", "--", *[f for _, f in mine]))

        for check in sorted({r["source"] for r in rows if r["kind"] == "run"}):
            script = (book.dir / ".book" / "checks" / check).resolve()
            if script.parent != (book.dir / ".book" / "checks").resolve() or not script.is_file():
                print(f"Check {check} is missing.\n")
                findings += 1
            elif not args.run:
                print(f"Not run: checks/{check} (add --run)\n")
            else:
                done = subprocess.run(["bash", str(script)], capture_output=True, text=True)
                print(f"checks/{check}: {'passed' if done.returncode == 0 else 'FAILED'}")
                print("\n".join(f"    {x}" for x in (done.stdout + done.stderr).strip().splitlines()) + "\n")
                findings += done.returncode != 0

    if not args.chapter and oldest:
        # The chapter with the most changes behind it, so nothing in between is missed.
        base = max(oldest, key=lambda p: int(book.git("rev-list", "--count", f"{p}..HEAD").strip() or 0))
        ignore = book.config.get("ignore", []) + [str(book.dir.relative_to(book.root)) + "/**"]
        loose = [f for f in book.git("diff", "--name-only", f"{base}..HEAD").splitlines()
                 if not matches(f, watched) and not matches(f, ignore)]
        if loose:
            tops = Counter("/".join(f.split("/")[:2]) for f in loose)
            print(f"## Changed files no chapter watches ({len(loose)})\n")
            for top, n in tops.most_common(15):
                print(f"- {top}: {n}")
            print()
    print("Drift found." if findings else "No drift.")
    return 1 if findings else 0


def cmd_stamp(book: Book, args) -> int:
    bad = 0
    for ch in book.written(args.chapter):
        rows = book.ledger(ch)
        for r in rows:
            if r["kind"] != "code" or (r["expect"] and not args.all):
                continue
            path, rng = book.source(r["source"]), parse_range(r["lines"])
            lines = read_lines(path) if path else []
            if not path or not rng or rng[1] > len(lines):
                print(f"{r['id']}: cannot read {r['source']}:{r['lines']}")
                bad += 1
                continue
            r["expect"] = block_hash(lines[rng[0] - 1:rng[1]])
        book.save_ledger(ch, rows)
        print(f"chapter {ch['id']}: {len(rows)} rows")
    return 1 if bad else 0


def cmd_pin(book: Book, args) -> int:
    ch = book.chapter(args.chapter)
    rows = book.ledger(ch)
    results = [(r, *evaluate(book, r)) for r in rows]
    blocked = [(r, s, d) for r, s, d in results if s not in ("OK", "MOVED")]
    if blocked:
        for r, s, d in blocked:
            print(f"{r['id']} {s}: {d}")
        print("Fix these rows first. Pinning now would hide them.")
        return 1
    head = book.git("rev-parse", "HEAD").strip()
    cited = sorted({r["source"] for r, _, _ in results if r["kind"] in ("code", "count")})
    dirty = book.git("status", "--porcelain", "--", *[r for r in cited if "*" not in r]).strip() if cited else ""
    if dirty:
        print("These cited files have uncommitted changes, so a link to HEAD would show something else:\n" + dirty)
        return 1
    if not book.git("branch", "-r", "--contains", head, check=False).strip():
        print("HEAD is not on any remote branch, so links to it would be dead for readers. Push, or check out a pushed commit.")
        return 1
    path = book.dir / ch["file"]
    text = path.read_text(encoding="utf-8")
    old = ch["commit"]
    moves: dict[tuple[str, str], str] = {}
    for r, s, d in results:
        if s == "MOVED":
            moves[(r["source"], r["lines"])] = d
            r["lines"] = d

    def relink(m: re.Match) -> str:
        new = moves.get((m["path"], f"{m['a']}-{m['b'] or m['a']}")) or moves.get((m["path"], m["a"]))
        if not new:
            return m[0]
        a, b = new.split("-")
        label = re.sub(r"\d+(〜\d+)?行", f"{a}行" if a == b else f"{a}〜{b}行", m["label"])
        return f"[{label}]({m['base']}{m['path']}{m['q'] or ''}#L{a}" + ("" if a == b else f"-L{b}") + ")"

    # One pass over the original text, so two moved ranges in one file cannot overwrite each other.
    blob = re.escape(f"{book.config['repo_url']}/blob/{old}/")
    text = re.sub(
        rf"\[(?P<label>[^\]\n]*)\]\((?P<base>{blob})(?P<path>[^)#?\s]+)(?P<q>\?plain=1)?#L(?P<a>\d+)(?:-L(?P<b>\d+))?\)",
        relink, text)
    text = text.replace(old, head).replace(f"`{old[:7]}`", f"`{head[:7]}`")
    path.write_text(text, encoding="utf-8")
    book.save_ledger(ch, rows)
    ch["commit"] = head
    book.config_path.write_text(json.dumps(book.config, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"chapter {ch['id']}: {old[:7]} -> {head[:7]}, {len(moves)} moved range(s)")
    print("Still yours to do: the date at the top of the chapter and the revision history.")
    return 0


# -------------------------------------------------------------------- lint ---

FENCE = re.compile(r"^(```|~~~).*?^\1[ \t]*$", re.S | re.M)

# (pattern, why). These are candidates to read, not verdicts.
JA_WORDING = [
    (r"(?:ここでは|この節では|本節では|本章では|この章では|次に)[^。\n]*(?:説明|紹介|解説)します。", "announces instead of stating the fact"),
    (r"見ていき(?:ます|ましょう)", "announces instead of stating the fact"),
    (r"ましょう[。、]", "classroom tone"),
    (r"(?:^|\n)(?:なお|ちなみに)、", "filler opener"),
    (r"(?:公式|公開)(?:資料|ドキュメント)(?:によると|によれば|では|は)", "reports a source instead of explaining"),
    (r"あなた", "addresses the reader as あなた"),
    (r"後述|前述", "pointer without a link"),
    (r"図[^。\n]*(?:描いていません|省いて(?:い)?ます|省略して(?:い)?ます)", "apologises for the figure"),
    (r"(?:左から右|上から下)(?:へ|に)", "describes the figure's layout, not the mechanism"),
    (r"(?:確認|検証)しました。", "work report, not explanation"),
    (r"することができ", "wordy; できます is enough"),
]
NEGATIVE = re.compile(r"(?:ません|ありません|ないです)。$")


def plain(md: str) -> str:
    md = FENCE.sub("", md)
    md = re.sub(r"<a [^>]*></a>", "", md)
    md = re.sub(r"\[\[\d+\]\]\([^)]*\)", "", md)
    md = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", md)
    return md.replace("**", "").replace("`", "")


def slug(heading: str) -> str:
    h = plain(heading).strip().lower()
    return re.sub(r"[^\w\- ]", "", h).replace(" ", "-")


def anchors(md: str) -> list[str]:
    body = FENCE.sub("", md)
    found = re.findall(r'<a (?:id|name)="([^"]+)"', body)
    return found + [slug(h) for h in re.findall(r"^#{1,6} (.+)$", body, re.M)]


def cmd_lint(book: Book, args) -> int:
    errors: list[str] = []
    notes: list[str] = []
    files = book.reader_files()
    text = {p: p.read_text(encoding="utf-8") for p in files}
    known = {p.resolve(): set(anchors(t)) for p, t in text.items()}

    def rel(p: Path) -> str:
        return str(p.relative_to(book.dir))

    for p, t in text.items():
        explicit = Counter(re.findall(r'<a (?:id|name)="([^"]+)"', FENCE.sub("", t)))
        errors += [f"{rel(p)}: anchor {a} is defined {n} times" for a, n in explicit.items() if n > 1]
        for m in re.finditer(r"\]\(([^)\s]+)\)", FENCE.sub("", t)):
            url = m[1]
            if re.match(r"[a-z]+:", url):
                continue
            name, _, frag = url.partition("#")
            target = (p.parent / name).resolve() if name else p.resolve()
            if not target.exists():
                errors.append(f"{rel(p)}: broken link {url}")
            elif frag and target in known and frag not in known[target]:
                errors.append(f"{rel(p)}: no anchor for {url}")
        for m in re.finditer(r"\b(?:TODO|FIXME)\s*[:：(]|要確認|<!--", FENCE.sub("", t)):
            errors.append(f"{rel(p)}: {m[0]} left in a reader-facing file")

    terms = book.dir / ".book" / "terms.tsv"
    if terms.is_file():
        with terms.open(encoding="utf-8", newline="") as fh:
            for row in csv.DictReader(fh, delimiter="\t", quoting=csv.QUOTE_NONE):
                if not row.get("avoid"):
                    continue
                for p, t in text.items():
                    n = t.count(row["avoid"])
                    if n:
                        errors.append(f"{rel(p)}: 「{row['avoid']}」 x{n}; the book uses 「{row['use']}」")

    private = book.dir / ".book" / "private-names.txt"
    if private.is_file():
        for raw in private.read_text(encoding="utf-8").splitlines():
            name = raw.strip()
            if name and not name.startswith("#"):
                for p, t in text.items():
                    if re.search(re.escape(name), t, re.I):
                        errors.append(f"{rel(p)}: contains a name listed in private-names.txt (line not shown)")
    else:
        notes.append("no .book/private-names.txt, so private names are not checked")

    low, high = book.config.get("length", [0, 0])
    for ch in book.written(args.chapter):
        p = book.dir / ch["file"]
        t = text[p]
        head, _, refs = t.rpartition(f'<a id="ch{ch["id"]}-references"></a>')
        if not head:
            errors.append(f"{rel(p)}: no ch{ch['id']}-references anchor")
            head, refs = t, ""

        used = set(re.findall(rf"\[\[(\d+)\]\]\(#ch{ch['id']}-ref-\1\)", head))
        malformed = len(re.findall(r"\[\[\d+\]\]", head)) - len(re.findall(rf"\[\[(\d+)\]\]\(#ch{ch['id']}-ref-\1\)", head))
        if malformed:
            errors.append(f"{rel(p)}: {malformed} citation(s) whose number and link disagree")
        defined = set(re.findall(rf'<a id="ch{ch["id"]}-ref-(\d+)"', refs))
        errors += [f"{rel(p)}: [{n}] is cited but not listed" for n in sorted(used - defined, key=int)]
        errors += [f"{rel(p)}: [{n}] is listed but never cited" for n in sorted(defined - used, key=int)]

        rows = book.ledger(ch)
        if not rows:
            errors.append(f"{rel(p)}: no ledger")
        ids = Counter(r["id"] for r in rows)
        errors += [f"ledger {ch['id']}: {i} appears {n} times" for i, n in ids.items() if n > 1]
        tracked_ranges = set()
        for r in rows:
            if r["kind"] not in KINDS:
                errors.append(f"ledger {r['id']}: unknown kind {r['kind']!r}")
            if r["section"] not in known[p.resolve()]:
                errors.append(f"ledger {r['id']}: section #{r['section']} is not in {rel(p)}")
            rng = parse_range(r["lines"])
            if r["kind"] == "code" and rng:
                tracked_ranges.add((r["source"], *rng))
        blob = re.escape(book.config["repo_url"]) + r"/blob/([0-9a-f]{40})/([^)#?\s]+)(?:\?plain=1)?#L(\d+)(?:-L(\d+))?"
        for m in re.finditer(blob, t):
            if m[1] != ch["commit"]:
                errors.append(f"{rel(p)}: link to {m[2]} is pinned to {m[1][:7]}, the chapter to {ch['commit'][:7]}")
            if (m[2], int(m[3]), int(m[4] or m[3])) not in tracked_ranges:
                errors.append(f"{rel(p)}: {m[2]}#L{m[3]} is cited but has no ledger row, so drift cannot watch it")

        captions = re.findall(r"^\*\*図(\d+)-(\d+)\*\*", t, re.M)
        want = [(str(int(ch["id"])), str(i + 1)) for i in range(len(captions))]
        if captions != want:
            errors.append(f"{rel(p)}: figure captions are not 図{int(ch['id'])}-1, 2, 3 … in order")
        if len(captions) != len(re.findall(r"^```mermaid", t, re.M)) + len(re.findall(r"^!\[図", t, re.M)):
            errors.append(f"{rel(p)}: every figure needs exactly one caption")

        size = len(re.sub(r"\s|[|#>*-]", "", plain(head)))
        if high and not low <= size <= high:
            notes.append(f"{rel(p)}: {size} characters; the target is {low}-{high}")

        if book.config.get("language") == "ja":
            notes += [f"{rel(p)}: {x}" for x in wording(head)]

    for e in errors:
        print(f"ERROR {e}")
    for n in notes:
        print(f"note  {n}")
    print(f"{len(errors)} error(s), {len(notes)} note(s)")
    return 1 if errors else 0


def wording(md: str) -> list[str]:
    out: list[str] = []
    body = plain(md)
    for pattern, why in JA_WORDING:
        for m in re.finditer(pattern, body):
            out.append(f"「{m[0].strip()[:40]}」: {why}")
    for para in body.split("\n"):
        line = para.strip()
        if not line or line[0] in "|#>" or re.match(r"(?:[-*]|\d+\.) ", line):
            continue
        sentences = re.findall(r"[^。]+。", line)
        out += [f"「{s.strip()[:30]}…」: {len(s)} characters; split it" for s in sentences if len(s) > 120]
        run = 0
        for s in sentences:
            run = run + 1 if NEGATIVE.search(s) else 0
            if run == 3:
                out.append(f"「{s.strip()[:30]}…」: third negative sentence in a row; say what is true first")
    return out


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name, fn in (("lint", cmd_lint), ("drift", cmd_drift), ("stamp", cmd_stamp), ("pin", cmd_pin)):
        s = sub.add_parser(name)
        s.add_argument("--book", default="docs/book")
        s.add_argument("--chapter", required=name == "pin")
        if name == "drift":
            s.add_argument("--run", action="store_true")
        if name == "stamp":
            s.add_argument("--all", action="store_true")
        s.set_defaults(fn=fn)
    args = ap.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    return args.fn(Book(args.book), args)


if __name__ == "__main__":
    sys.exit(main())
