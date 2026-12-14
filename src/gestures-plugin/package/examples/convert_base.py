"""Convert a selected decimal integer and show the result in WinShun's toast.

Copy this file and winshun_toast.py into the same folder, for example D:/Tools.
QuickPanel action:
    "run": "py -3 \\"D:/Tools/convert_base.py\\" \\"{query}\\""
"""
from __future__ import annotations

import re
import sys

from winshun_toast import show_toast


def convert_decimal(text: str) -> str:
    value = text.strip().replace(",", "").replace("_", "")
    if not re.fullmatch(r"[+-]?\\d+", value):
        raise ValueError("不含有效的十进制整数")
    number = int(value, 10)
    sign = "-" if number < 0 else ""
    absolute = abs(number)
    return (
        f"BIN  {sign}{absolute:b}\\n"
        f"DEC  {number}\\n"
        f"HEX  {sign}{absolute:X}"
    )


def main() -> int:
    if len(sys.argv) != 2:
        show_toast("请先选中一个十进制整数", kind="info")
        return 2
    try:
        result = convert_decimal(sys.argv[1])
    except ValueError as error:
        show_toast(f"[1000] {error}", kind="info")
        return 1
    show_toast(result, kind="result")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
