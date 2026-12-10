"""The LISP sheet generator writes balanced, complete data for mmcsheet.lsp."""

import re

import lisp_sheet


def _balanced(text: str) -> bool:
    depth, in_str, esc = 0, False, False
    for line in text.splitlines():
        for ch in line.split(";")[0] if not in_str else line:
            if in_str:
                in_str = not (ch == '"' and not esc)
                esc = ch == "\\" and not esc
            elif ch == '"':
                in_str = True
            elif ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth < 0:
                    return False
    return depth == 0 and not in_str


def test_sheet_lisp_is_complete():
    text = lisp_sheet.sheet_lisp("DRAIN DROP PREFAB", "DEMO")
    assert _balanced(text)
    assert text.count("(cons 'lines") == 1
    balloons = re.search(r"'balloons '\((.*?)\n  \)\)", text, re.DOTALL).group(1)
    assert len(re.findall(r"^\s+\((\d) ", balloons, re.MULTILINE)) == len(
        lisp_sheet.PARTS
    )


def test_library_is_balanced():
    from pathlib import Path

    assert _balanced((Path(lisp_sheet.__file__).parent / "mmcsheet.lsp").read_text())
