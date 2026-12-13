"""Produce the app's read-only dictionary. No Python or downloads at runtime."""
import csv
import hashlib
from pathlib import Path
import sqlite3
import subprocess
import tempfile

REVISION = "82c9872576b23118d7c42e920c11beb77f510ae2"
SHA256 = "1a6947e04785db63613a92e14903cdae7954f7e84860b10e68e5c7cbb3f9c3cf"
URL = f"https://raw.githubusercontent.com/skywind3000/ECDICT/{REVISION}/ecdict.csv"
ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / ".build" / "Dictionary"
SOURCE = CACHE / "ecdict.csv"
OUTPUT = CACHE / "English.sqlite"
ROWS = 770611


def checksum(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def build(path):
    db = sqlite3.connect(path)
    try:
        db.executescript("""
            PRAGMA user_version = 1;
            CREATE TABLE entries (
                word TEXT COLLATE NOCASE PRIMARY KEY, phonetic TEXT,
                translation TEXT, exchange TEXT
            ) WITHOUT ROWID;
            CREATE TABLE forms (
                form TEXT COLLATE NOCASE, lemma TEXT COLLATE NOCASE,
                PRIMARY KEY (form, lemma)
            ) WITHOUT ROWID;
        """)
        with SOURCE.open(encoding="utf-8-sig", newline="") as stream, db:
            for row in csv.DictReader(stream):
                word = row["word"]
                db.execute("INSERT INTO entries VALUES (?, ?, ?, ?)",
                           (word, row["phonetic"], row["translation"].replace("\\n", "\n"), row["exchange"]))
                for pair in row["exchange"].split("/"):
                    code, _, form = pair.partition(":")
                    if code in ("s", "p", "d", "3", "i", "r", "t") and form and word.lower() != form.lower():
                        db.execute("INSERT OR IGNORE INTO forms VALUES (?, ?)", (form, word))
        db.execute("VACUUM")
        if db.execute("PRAGMA integrity_check").fetchone() != ("ok",):
            raise ValueError("Dictionary integrity check failed")
        if db.execute("SELECT count(*) FROM entries").fetchone() != (ROWS,):
            raise ValueError("Unexpected ECDICT record count")
    finally:
        db.close()


if __name__ == "__main__":
    CACHE.mkdir(parents=True, exist_ok=True)
    stamp = CACHE / "manifest.txt"
    key = f"{SHA256} {checksum(Path(__file__))}"
    with tempfile.TemporaryDirectory(dir=CACHE) as tmp:
        if not SOURCE.exists() or checksum(SOURCE) != SHA256:
            incoming = Path(tmp) / SOURCE.name
            subprocess.run(["/usr/bin/curl", "-fsSL", "--retry", "3", "--max-time", "180",
                            URL, "-o", str(incoming)], check=True)
            if checksum(incoming) != SHA256:
                raise ValueError("ECDICT SHA-256 mismatch")
            incoming.replace(SOURCE)
        if not (OUTPUT.exists() and stamp.exists() and stamp.read_text() == f"{key} {checksum(OUTPUT)}"):
            result = Path(tmp) / OUTPUT.name
            build(result)
            result.replace(OUTPUT)
            stamp.write_text(f"{key} {checksum(OUTPUT)}")
    print(f"ECDICT {REVISION[:8]} · {ROWS:,} records · {OUTPUT.name}")
