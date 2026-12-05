"""HTTP API. Run: CADPOSE_DB=var/cadpose.db uvicorn --factory cadpose.api:from_env"""

import os
from decimal import Decimal, InvalidOperation
from pathlib import Path
from typing import Annotated

from fastapi import FastAPI, HTTPException
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field, field_validator

from . import __version__, db, joints, pricing

Num = Annotated[str, Field(examples=["1.5"])]


def _decimal(v: str) -> str:
    try:
        d = Decimal(v)
    except InvalidOperation:
        raise ValueError(f"not a number: {v!r}") from None
    if not d.is_finite() or d < 0:
        raise ValueError("must be a finite number, zero or more")
    return v


class PortIn(BaseModel):
    name: str = ""
    size: str
    thread: str
    gender: str = Field(pattern="^(male|female|none)$")


class JointIn(BaseModel):
    a: PortIn
    b: PortIn


class EstimateIn(BaseModel):
    assemblies: dict[int, Num] = {}
    run_length: Num = "0"
    corners: int = Field(0, ge=0)
    margin: Num = "0"

    _check = field_validator("run_length", "margin")(_decimal)


class ProjectIn(BaseModel):
    name: str = Field(min_length=1, max_length=200)


class LineIn(BaseModel):
    assembly_id: int | None = None
    part_id: int | None = None
    qty: Num = "1"

    _check = field_validator("qty")(_decimal)


def create_app(db_path: str | os.PathLike, screens: str | None = None) -> FastAPI:
    app = FastAPI(title="cadpose", version=__version__)
    con = db.connect(db_path)

    def assembly_or_404(assembly_id: int):
        row = con.execute(
            "SELECT * FROM assemblies WHERE assembly_id = ?", (assembly_id,)
        ).fetchone()
        if row is None:
            raise HTTPException(404, "no such assembly")
        return row

    def price_assembly(assembly_id: int, times: Decimal = Decimal("1")) -> pricing.Priced:
        row = assembly_or_404(assembly_id)
        return pricing.price(
            db.assembly_lines(con, assembly_id, times),
            db.markups(con),
            Decimal(row["labor_hours"]) * times,
            Decimal(db.setting(con, "labor_rate")),
        )

    @app.get("/api/health")
    def health():
        con.execute("SELECT 1")
        return {"ok": True, "version": __version__}

    @app.get("/api/parts")
    def parts():
        out = [dict(r) for r in con.execute("SELECT * FROM parts ORDER BY sku")]
        for p in out:
            p["ports"] = [
                dict(r)
                for r in con.execute(
                    "SELECT name, size, thread, gender FROM ports WHERE part_id = ?"
                    " ORDER BY port_id",
                    (p["part_id"],),
                )
            ]
        return out

    @app.get("/api/assemblies")
    def assemblies():
        return [dict(r) for r in con.execute("SELECT * FROM assemblies ORDER BY name")]

    @app.get("/api/assemblies/{assembly_id}/price")
    def assembly_price(assembly_id: int):
        return price_assembly(assembly_id).as_dict()

    @app.post("/api/joints/check")
    def joint_check(body: JointIn):
        found = joints.problems(
            joints.Port(**body.a.model_dump()), joints.Port(**body.b.model_dump())
        )
        return {"ok": not found, "problems": found}

    @app.post("/api/estimate")
    def estimate(body: EstimateIn):
        units = sum(
            (price_assembly(i, Decimal(q)).total for i, q in body.assemblies.items()), Decimal("0")
        )
        return pricing.quick_estimate(
            pricing.Estimate(
                units=units,
                run_length=Decimal(body.run_length),
                run_rate=Decimal(db.setting(con, "run_rate")),
                corners=body.corners,
                corner_price=Decimal(db.setting(con, "corner_price")),
                margin=Decimal(body.margin),
            )
        )

    @app.get("/api/projects")
    def projects():
        return [dict(r) for r in con.execute("SELECT * FROM projects ORDER BY project_id")]

    @app.post("/api/projects", status_code=201)
    def new_project(body: ProjectIn):
        with con:
            cur = con.execute("INSERT INTO projects (name) VALUES (?)", (body.name,))
        return {"project_id": cur.lastrowid, "name": body.name}

    @app.post("/api/projects/{project_id}/lines", status_code=201)
    def add_line(project_id: int, body: LineIn):
        if (body.assembly_id is None) == (body.part_id is None):
            raise HTTPException(422, "give exactly one of assembly_id or part_id")
        if not con.execute("SELECT 1 FROM projects WHERE project_id = ?", (project_id,)).fetchone():
            raise HTTPException(404, "no such project")
        with con:
            cur = con.execute(
                "INSERT INTO project_lines (project_id, assembly_id, part_id, qty)"
                " SELECT ?, ?, ?, ? WHERE EXISTS (SELECT 1 FROM assemblies WHERE assembly_id"
                " = ?) OR EXISTS (SELECT 1 FROM parts WHERE part_id = ?)",
                (
                    project_id,
                    body.assembly_id,
                    body.part_id,
                    body.qty,
                    body.assembly_id,
                    body.part_id,
                ),
            )
        if cur.rowcount == 0:
            raise HTTPException(404, "no such assembly or part")
        return {"line_id": cur.lastrowid}

    @app.get("/api/projects/{project_id}/quote")
    def quote(project_id: int):
        if not con.execute("SELECT 1 FROM projects WHERE project_id = ?", (project_id,)).fetchone():
            raise HTTPException(404, "no such project")
        lines: list[pricing.Line] = []
        hours = Decimal("0")
        for r in con.execute(
            "SELECT * FROM project_lines WHERE project_id = ? ORDER BY line_id", (project_id,)
        ):
            qty = Decimal(r["qty"])
            if r["assembly_id"] is not None:
                lines += db.assembly_lines(con, r["assembly_id"], qty)
                hours += Decimal(assembly_or_404(r["assembly_id"])["labor_hours"]) * qty
            else:
                p = con.execute("SELECT * FROM parts WHERE part_id = ?", (r["part_id"],)).fetchone()
                lines.append(
                    pricing.Line(p["sku"], p["name"], p["category"], qty, Decimal(p["cost"]))
                )
        return pricing.price(
            lines, db.markups(con), hours, Decimal(db.setting(con, "labor_rate"))
        ).as_dict()

    if screens and Path(screens).is_dir():
        app.mount("/", StaticFiles(directory=screens, html=True), name="screens")

    return app


def from_env() -> FastAPI:
    """App from CADPOSE_DB (required) and CADPOSE_SCREENS (optional static files)."""
    return create_app(os.environ["CADPOSE_DB"], os.environ.get("CADPOSE_SCREENS"))
