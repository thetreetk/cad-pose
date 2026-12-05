import pytest
from fastapi.testclient import TestClient

from cadpose import db
from cadpose.api import create_app


@pytest.fixture
def db_path(tmp_path):
    path = tmp_path / "test.db"
    db.create(path)
    return path


@pytest.fixture
def client(db_path):
    return TestClient(create_app(db_path))
