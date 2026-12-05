import pytest

from cadpose import db


def test_create_refuses_existing_file(db_path):
    with pytest.raises(FileExistsError):
        db.create(db_path)


def test_health(client):
    assert client.get("/api/health").json()["ok"] is True


def test_parts_have_ports(client):
    parts = client.get("/api/parts").json()
    assert len(parts) == 4
    assert all(p["ports"] for p in parts)


def test_assembly_price(client):
    a = client.get("/api/assemblies").json()[0]
    out = client.get(f"/api/assemblies/{a['assembly_id']}/price").json()
    # pipe 2 ft x 2.73 + elbow 4.42 + valve 18.44 = 28.32, labor 0.5 h x 100
    assert out["parts"] == "28.32"
    assert out["labor"] == "50.00"
    assert out["total"] == "78.32"


def test_assembly_404(client):
    assert client.get("/api/assemblies/999/price").status_code == 404


def test_joint_check(client):
    good = {"size": "1/2", "thread": "NPT", "gender": "male"}
    bad = {"size": "3/4", "thread": "NPT", "gender": "female"}
    assert client.post(
        "/api/joints/check", json={"a": good, "b": {**good, "gender": "female"}}
    ).json()["ok"]
    assert not client.post("/api/joints/check", json={"a": good, "b": bad}).json()["ok"]


def test_estimate(client):
    out = client.post(
        "/api/estimate",
        json={"assemblies": {"1": "2"}, "run_length": "10", "corners": 2, "margin": "0.1"},
    ).json()
    # 2 x 78.32 + 10 x 9.50 + 2 x 6.00 = 263.64, +10 % = 26.36
    assert out["subtotal"] == "263.64"
    assert out["total"] == "290.00"


def test_estimate_rejects_bad_number(client):
    assert client.post("/api/estimate", json={"run_length": "abc"}).status_code == 422
    assert client.post("/api/estimate", json={"margin": "-1"}).status_code == 422


def test_project_quote(client):
    pid = client.post("/api/projects", json={"name": "Demo job"}).json()["project_id"]
    assert (
        client.post(f"/api/projects/{pid}/lines", json={"assembly_id": 1, "qty": "2"}).status_code
        == 201
    )
    assert (
        client.post(f"/api/projects/{pid}/lines", json={"part_id": 3, "qty": "1"}).status_code
        == 201
    )
    q = client.get(f"/api/projects/{pid}/quote").json()
    assert q["parts"] == "62.10"  # 2 x 28.32 + tee 5.46
    assert q["labor"] == "100.00"


def test_project_line_needs_one_target(client):
    pid = client.post("/api/projects", json={"name": "x"}).json()["project_id"]
    assert client.post(f"/api/projects/{pid}/lines", json={"qty": "1"}).status_code == 422
    assert client.post(f"/api/projects/{pid}/lines", json={"part_id": 99}).status_code == 404
    assert client.post("/api/projects/99/lines", json={"part_id": 1}).status_code == 404


def test_missing_database_is_an_error(tmp_path):
    import sqlite3

    with pytest.raises(sqlite3.OperationalError):
        db.connect(tmp_path / "nope.db")
