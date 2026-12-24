#!/usr/bin/env python3
"""Writes what each course is about, from the Bulletin's course descriptions, to
assets/course_descriptions.json ({"CS F211": "..."}). Run it for each new Bulletin.

Usage: python3 scripts/extract-bulletin-descriptions.py /path/to/Bulletin.pdf
Needs pdftotext (poppler). Prints a few to read before committing."""

import json
import re
import subprocess
import sys
from pathlib import Path

HEADING = re.compile(r"^([A-Z]{2,5}) ([FGU]\d{3}[A-Z]?)\s*:?\s+(\S.*)$")
# A sentence that starts with a code ("CS F211 is a core course") is not a heading.
PROSE = re.compile(r"\b(equivalent|will be|is an?|is the|are)\b", re.I)
NOT_TEXT = re.compile(r"^((pre|co)-?\s?requisites?|equivalents?)\b|^[\d\s]*$|^(BITS,? Pilani|Bulletin|Course Descriptions?)\b.{0,40}$", re.I)
OUT = Path(__file__).resolve().parent.parent / "assets" / "course_descriptions.json"


def tidy(lines: list[str]) -> str:
    text = " ".join(lines)
    text = re.sub(r"\b(?:(?:pre|co)-?\s?requisites?|equivalents?)\s*:.*$", "", text, flags=re.I)
    text = re.sub(r"(\w)-\s+(?=[a-z])", r"\1", text)  # split across lines
    text = re.sub(r"(\w)-\s+(?=[A-Z])", r"\1-", text)
    text = text.replace("‘", "'").replace("’", "'").replace("`", "'")
    text = re.sub(r"\s+([,;:.)])", r"\1", text)
    text = re.sub(r"([;,:])(?=[A-Za-z])", r"\1 ", text)
    text = re.sub(r"\.\s*;", ";", text)
    text = re.sub(r"\s+", " ", text).strip(" ;,")
    # Starts mid-title ("rithms Algorithm Analysis"): the heading ran onto a second line.
    return re.sub(r"^[a-z][^.;:]{0,60}?(?=[A-Z])", "", text) if text[:1].islower() else text


def extract(raw: str) -> dict[str, str]:
    out: dict[str, str] = {}
    code, buf = None, []

    def flush():
        if code:
            text = tidy(buf)
            # The degree charts repeat every code with no text; the real entry is the longest.
            if len(text.split()) >= 12 and code[:3] != "XXX" and len(text) > len(out.get(code, "")):
                out[code] = text
    for line in raw.replace("\f", "\n").split("\n"):
        line = line.strip()
        m = HEADING.match(line)
        if m and len(line) < 110 and not PROSE.search(line):
            flush()
            code, buf = f"{m[1]} {m[2]}", []
        elif code and not NOT_TEXT.search(line):
            buf.append(line)
            if len(buf) > 45:  # ran past the entry into other text
                code, buf = None, []
    flush()
    return dict(sorted(out.items()))


def main() -> None:
    raw = subprocess.run(["pdftotext", "-raw", sys.argv[1], "-"], capture_output=True, text=True, check=True).stdout
    # The on-campus chapter only: earlier charts repeat codes, and off-campus courses reuse them.
    chapter = re.split(r"^COURSE DESCRIPTIONS\s*$", raw, maxsplit=1, flags=re.M)[1]
    chapter = re.split(r"COURSE DESCRIPTIONS\s*\(Off-Campus\)", chapter[5000:], maxsplit=1, flags=re.I)[0]
    found = extract(chapter)
    OUT.write_text(json.dumps(found, ensure_ascii=False, indent=0) + "\n")
    print(f"{len(found)} descriptions, {OUT.stat().st_size // 1024} KB: {OUT}")
    for code in list(found)[:: max(1, len(found) // 12)]:
        print(f"\n{code}: {found[code][:260]}{'…' if len(found[code]) > 260 else ''} [{len(found[code])}]")


if __name__ == "__main__":
    assert extract("CS F211 Data Structures 3 1 4\nLists, trees and graphs; sort-\ning; hashing, heaps, analysis of algorithms, and their many uses.\nPrerequisite: CS F111\nCS F211 is a core course.") == {
        "CS F211": "Lists, trees and graphs; sorting; hashing, heaps, analysis of algorithms, and their many uses. CS F211 is a core course."}
    main()
