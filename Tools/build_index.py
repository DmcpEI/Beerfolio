"""Generate Beerfolio's local reference. Downloads beer and brewery files only."""
from pathlib import Path
import csv, hashlib, io, re, sqlite3, subprocess, sys, tempfile, unicodedata, zipfile

BASE = "https://www.kaggle.com/api/v1/datasets/download/ehallmar/beers-breweries-and-beer-reviews/"
HASH = {
    "beers": "24135601af9d85921a058509e870b4dff8a4b13377ce83853692446e9290af96",
    "breweries": "f6b8c8bec46bf93aca57baf192931597874a86e7179210cd1441efeb5b8aa8e0",
}
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Beerfolio/BeerIndex/reference.sqlite"

def rows(name):
    filename = name + ".csv"
    if len(sys.argv) > 1:
        data = (Path(sys.argv[1]) / (filename + ".zip")).read_bytes()
    else:
        data = subprocess.check_output(["curl", "-fsSL", "--retry", "2", "--max-time", "120", BASE + filename])
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        if archive.getinfo(filename).file_size > 100_000_000:
            raise ValueError("Unexpected file size")
        raw = archive.read(filename)
    if hashlib.sha256(raw).hexdigest() != HASH[name]:
        raise ValueError("Source changed. Inspect the new schema and data before updating the checksum.")
    yield from csv.DictReader(io.TextIOWrapper(io.BytesIO(raw), encoding="utf-8-sig"))

def key(s):
    folded = unicodedata.normalize("NFD", s.casefold())
    return " ".join(re.findall(r"[^\W_]+", "".join(c for c in folded if not unicodedata.combining(c))))

def brewery_key(s):
    noise = set("brewery breweries brewing brauerei brouwerij brasserie cervejaria birrificio bryggeri company co ltd limited inc gmbh ag".split())
    return " ".join(word for word in key(s).split() if word not in noise)

def build(db):
    regions = set(re.findall(r'"([A-Z]{2})": Pin', (ROOT / 'Beerfolio/Geography.swift').read_text()))
    db.executescript("""
        CREATE TABLE producer(id INTEGER PRIMARY KEY, name TEXT, search TEXT, city TEXT, country TEXT, brand TEXT);
        CREATE TABLE beer(id INTEGER PRIMARY KEY, name TEXT, search TEXT, producer INTEGER, style TEXT, abv REAL, retired INTEGER);
        PRAGMA user_version=1;
    """)
    producers = {p["id"]:p for p in rows("breweries")}
    used = set()
    for b in rows("beers"):
        p = producers.get(b["brewery_id"])
        name = b["name"].strip()
        if not p or not p["name"] or not key(name):
            continue
        if p["id"] not in used:
            country = p["country"] if p["country"] in regions else ""
            db.execute("INSERT INTO producer VALUES(?,?,?,?,?,?)",
                       (int(p["id"]), p["name"], key(p["name"]), p["city"], country, brewery_key(p["name"])))
            used.add(p["id"])
        abv = float(b["abv"]) if b["abv"] else None
        if abv is not None and not 0 <= abv <= 100:
            abv = None
        db.execute("INSERT INTO beer VALUES(?,?,?,?,?,?,?)", (
            int(b["id"]), name, key(name), int(p["id"]), b["style"], abv, b["retired"] == "t"))
    db.executescript("""
        CREATE INDEX beerName ON beer(search);
        CREATE INDEX breweryName ON producer(search);
        CREATE INDEX breweryBrand ON producer(brand);
        CREATE INDEX brewedBy ON beer(producer);
        ANALYZE;
    """)
    total = db.execute("SELECT COUNT(*) FROM beer").fetchone()[0]
    countries = db.execute("SELECT COUNT(DISTINCT country) FROM producer WHERE country != ''").fetchone()[0]
    if total < 300000 or countries < 100 or db.execute("PRAGMA quick_check").fetchone() != ("ok",):
        raise ValueError("Incomplete index")
    print(total, "beers,", len(used), "breweries,", countries, "countries/territories")

if __name__ == "__main__":
    with tempfile.TemporaryDirectory(dir=OUT.parent.parent.parent) as tmp:
        target = Path(tmp) / OUT.name
        db = sqlite3.connect(target)
        try:
            build(db)
        finally:
            db.close()
        target.replace(OUT)
