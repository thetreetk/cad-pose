"""The `cadpose` command.

    cadpose serve [--db PATH] [--host HOST] [--port N]   build the demo database if missing, serve
    cadpose seed PATH                                     build a new demo database

The database defaults to $CADPOSE_DB, else ~/.cadpose/cadpose.db. The screens are served
at / when $CADPOSE_SCREENS (or --screens) points at a built screens folder.
"""

import argparse
import os
import sys
from pathlib import Path

from . import __version__, db


def default_db() -> Path:
    return Path(os.environ.get("CADPOSE_DB") or Path.home() / ".cadpose" / "cadpose.db")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(
        prog="cadpose", description="Pipe builder that prices what you draw."
    )
    ap.add_argument("--version", action="version", version=f"cadpose {__version__}")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("serve", help="serve the API (and the screens, if built)")
    s.add_argument("--db", type=Path, default=None)
    s.add_argument("--screens", default=os.environ.get("CADPOSE_SCREENS"))
    s.add_argument("--host", default="127.0.0.1")
    s.add_argument("--port", type=int, default=8000)
    d = sub.add_parser("seed", help="build a new demo database")
    d.add_argument("path", type=Path)
    args = ap.parse_args(argv)

    if args.cmd == "seed":
        try:
            db.create(args.path)
        except FileExistsError:
            print(f"{args.path} already exists; not touching it", file=sys.stderr)
            return 1
        print(f"created {args.path}")
        return 0

    path = args.db or default_db()
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        db.create(path)
        print(f"created demo database {path}")
    import uvicorn

    from .api import create_app

    print(f"cadpose {__version__}: http://{args.host}:{args.port}  (database {path})")
    uvicorn.run(create_app(path, args.screens), host=args.host, port=args.port)
    return 0


if __name__ == "__main__":
    sys.exit(main())
