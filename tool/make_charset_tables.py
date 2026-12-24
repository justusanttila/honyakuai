#!/usr/bin/env python3
"""Writes lib/features/input/domain/text/legacy_charset_tables.dart.

The double-byte encodings older text files come in, taken from Python's own
codecs. Each table is every character from lead byte 81 to FE and trail byte
40 to FE, as UTF-16 (0 where there is none), each stored as the difference
from the one before, compressed and in base64.
"""
import base64
import pathlib
import textwrap
import zlib

TABLES = {
    "shiftJisTable": ("cp932", "Shift_JIS as Windows writes it (code page 932)."),
    "gbkTable": ("gbk", "GBK, for simplified Chinese."),
    "big5Table": ("cp950", "Big5 (code page 950), for traditional Chinese."),
    "koreanTable": ("cp949", "EUC-KR with Windows' additions (code page 949)."),
}


def table(codec):
    units = bytearray()
    last = 0
    for lead in range(0x81, 0xFF):
        for trail in range(0x40, 0xFF):
            try:
                char = bytes([lead, trail]).decode(codec)
                code = ord(char) if len(char) == 1 else 0
            except UnicodeDecodeError:
                code = 0
            units += ((code - last) & 0xFFFF).to_bytes(2, "little")
            last = code
    return base64.b64encode(zlib.compress(bytes(units), 9)).decode()


out = [
    "// Written by tool/make_charset_tables.py; don't edit by hand.",
    "// dart format off",
]
for name, (codec, doc) in TABLES.items():
    out += ["", f"/// {doc}", f"const {name} ="]
    out += [f"    '{line}'" for line in textwrap.wrap(table(codec), 100)]
    out[-1] += ";"
root = pathlib.Path(__file__).resolve().parent.parent
target = root / "lib/features/input/domain/text/legacy_charset_tables.dart"
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text("\n".join(out) + "\n")
