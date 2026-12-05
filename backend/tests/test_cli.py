from cadpose import cli, db


def test_seed_then_refuse(tmp_path, capsys):
    path = tmp_path / "x.db"
    assert cli.main(["seed", str(path)]) == 0
    db.connect(path).execute("SELECT count(*) FROM parts").fetchone()
    assert cli.main(["seed", str(path)]) == 1
    assert "not touching" in capsys.readouterr().err


def test_default_db_follows_env(monkeypatch, tmp_path):
    monkeypatch.setenv("CADPOSE_DB", str(tmp_path / "a.db"))
    assert cli.default_db() == tmp_path / "a.db"
    monkeypatch.delenv("CADPOSE_DB")
    assert cli.default_db().name == "cadpose.db"
