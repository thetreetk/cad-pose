"""python -m cadpose.seed PATH  builds a new database with the demo data."""

import sys

from .db import create

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python -m cadpose.seed PATH")
    create(sys.argv[1])
    print(f"created {sys.argv[1]}")
