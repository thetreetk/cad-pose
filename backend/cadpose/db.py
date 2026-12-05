"""SQLite storage. One file, created from schema.sql, filled from a seed file."""

import json
import sqlite3
from decimal import Decimal
from importlib import resources
from pathlib import Path

from .pricing import Line


def connect(path: str | Path, *, new: bool = False) -> sqlite3.Connection:
    """Open a database. Without `new`, a missing file is an error, not an empty database."""
    uri = f"file:{Path(path).resolve().as_posix()}?mode={'rwc' if new else 'rw'}"
    con = sqlite3.connect(uri, uri=True, check_same_thread=False)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA foreign_keys = ON")
    return con


def _data(name: str) -> str:
    return resources.files("cadpose").joinpath("data", name).read_text()


def create(path: str | Path, seed: dict | None = None) -> None:
    """Build a new database. Refuses to touch a file that already exists."""
    path = Path(path)
    if path.exists():
        raise FileExistsError(path)
    seed = json.loads(_data("demo.json")) if seed is None else seed
    con = connect(path, new=True)
    with con:
        con.executescript(_data("schema.sql"))
        _load(con, seed)
    con.close()


def _ports(con, ports, *, part_id=None, equip_id=None):
    for p in ports:
        con.execute(
            "INSERT INTO ports (part_id, equip_id, name, size, thread, gender)"
            " VALUES (?, ?, ?, ?, ?, ?)",
            (part_id, equip_id, p["name"], p["size"], p["thread"], p["gender"]),
        )


def _load(con: sqlite3.Connection, seed: dict) -> None:
    con.executemany("INSERT INTO settings VALUES (?, ?)", seed.get("settings", {}).items())
    con.executemany(
        "INSERT INTO price_rules VALUES (:category, :markup)", seed.get("price_rules", [])
    )
    for p in seed.get("parts", []):
        cur = con.execute(
            "INSERT INTO parts (sku, name, category, unit, cost, cad_file)"
            " VALUES (?, ?, ?, ?, ?, ?)",
            (
                p["sku"],
                p["name"],
                p["category"],
                p.get("unit", "each"),
                p["cost"],
                p.get("cad_file"),
            ),
        )
        _ports(con, p.get("ports", []), part_id=cur.lastrowid)
    for e in seed.get("equipment", []):
        cur = con.execute(
            "INSERT INTO equipment (model, kind, cad_file) VALUES (?, ?, ?)",
            (e["model"], e["kind"], e.get("cad_file")),
        )
        _ports(con, e.get("ports", []), equip_id=cur.lastrowid)
    for a in seed.get("assemblies", []):
        cur = con.execute(
            "INSERT INTO assemblies (name, labor_hours) VALUES (?, ?)",
            (a["name"], a.get("labor_hours", "0")),
        )
        for item in a["items"]:
            con.execute(
                "INSERT INTO assembly_items SELECT ?, part_id, ? FROM parts WHERE sku = ?",
                (cur.lastrowid, item["qty"], item["sku"]),
            )


def markups(con) -> dict[str, Decimal]:
    return {r["category"]: Decimal(r["markup"]) for r in con.execute("SELECT * FROM price_rules")}


def setting(con, key: str, default: str = "0") -> str:
    row = con.execute("SELECT value FROM settings WHERE key = ?", (key,)).fetchone()
    return row["value"] if row else default


def assembly_lines(con, assembly_id: int, times: Decimal = Decimal("1")) -> list[Line]:
    rows = con.execute(
        "SELECT p.sku, p.name, p.category, p.cost, i.qty FROM assembly_items i"
        " JOIN parts p USING (part_id) WHERE i.assembly_id = ? ORDER BY p.sku",
        (assembly_id,),
    )
    return [
        Line(r["sku"], r["name"], r["category"], Decimal(r["qty"]) * times, Decimal(r["cost"]))
        for r in rows
    ]
