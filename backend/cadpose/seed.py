"""python -m cadpose.seed PATH  builds a new database with the demo data."""

import sys

from .cli import main

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python -m cadpose.seed PATH")
    sys.exit(main(["seed", sys.argv[1]]))
