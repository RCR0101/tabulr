#!/usr/bin/env python3
"""Extract per-branch and per-dual-degree elective requirements (HUEL/DEL/OPEL)
from the BITS Bulletin degree-chart pages (PDF pages 211-313 in 2025-26).

Usage:
    python3 scripts/extract-bulletin-electives.py /path/to/Bulletin-2025-2026.pdf \
        [--pages 211-313] [--out scripts/bulletin-electives-2025-26.json]
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

SINGLE_PAGE_RANGE = (211, 238)
DUAL_PAGE_RANGE = (242, 313)

SINGLE_BRANCH_MAP = [
    ("architecture and urban engineering", "AUE"),
    ("biotechnology with specialization", "BIOT_AMB"),
    ("biotechnology", "BIOT"),
    ("chemical with specialization", "A1_EES"),
    ("chemical", "A1"),
    ("civil", "A2"),
    ("computer science", "A7"),
    ("electrical & electronics", "A3"),
    ("electronics & communication", "AA"),
    ("electronics & computer", "AC"),
    ("electronics and instrumentation", "A8"),
    ("environmental and sustainability", "AJ"),
    ("mechanical with specialization", "A4_AERO"),
    ("mechanical", "A4"),
    ("manufacturing", "AB"),
    ("mathematics and computing", "AD"),
    ("robotics", "RIA"),
    ("b. pharm", "A5"),
    ("biological sciences", "B1"),
    ("chemistry", "B2"),
    ("economics", "B3"),
    ("mathematics", "B4"),
    ("physics specialization", "B5_SPACE"),
    ("physics", "B5"),
    ("semiconductor and nanoscience", "B7"),
    ("communication and media", "GS_CM"),
    ("development studies", "GS_DS"),
    ("business administration", "BBA"),
]

DUAL_MSC_MAP = [
    ("biological", "B1"),
    ("chemistry", "B2"),
    ("economics", "B3"),
    ("mathematics", "B4"),
    ("physics", "B5"),
    ("semiconductor", "B7"),
]

DUAL_BE_MAP = [
    ("chemical", "A1"),
    ("civil", "A2"),
    ("electrical", "A3"),
    ("communication", "AA"),
    ("computer engineering", "AC"),
    ("instrumentation", "A8"),
    ("environmental", "AJ"),
    ("manufacturing", "AB"),
    ("computing", "AD"),
    ("mechanical", "A4"),
    ("computer science", "A7"),
    ("robotics", "RIA"),
]


def _clean_text(s: str) -> str:
    s = s.replace("`", "").replace("–", "-").replace("—", "-")
    return re.sub(r"\s+", " ", s).strip()


def _parse_range(raw: str) -> dict[str, int] | None:
    s = _clean_text(raw).lower().replace("(min)", "").strip()
    m = re.fullmatch(r"(\d+)\s*(?:to|/|-|or)\s*(\d+)", s)
    if m:
        return {"min": int(m.group(1)), "max": int(m.group(2))}
    m = re.fullmatch(r"(\d+)", s)
    if m:
        v = int(m.group(1))
        return {"min": v, "max": v}
    return None


def _map_single_code(title: str) -> str | None:
    tl = title.lower()
    for needle, code in SINGLE_BRANCH_MAP:
        if needle in tl:
            return code
    return None


def _map_dual_codes(title: str) -> tuple[str | None, str | None]:
    tl = title.lower()
    msc = next((c for k, c in DUAL_MSC_MAP if k in tl), None)
    be = next((c for k, c in DUAL_BE_MAP if k in tl), None)
    return msc, be


def _page_items(page: ET.Element) -> list[tuple[int, int, int, int, str]]:
    out = []
    for t in page.findall("text"):
        txt = _clean_text("".join(t.itertext()))
        if txt:
            out.append((
                int(t.attrib["top"]),
                int(t.attrib["left"]),
                int(t.attrib["width"]),
                int(t.attrib["height"]),
                txt,
            ))
    return out


def _extract_single(page: ET.Element, pdf_page: int) -> dict | None:
    items = _page_items(page)
    full = "\n".join(x[4] for x in sorted(items))
    # Sort into horizontal line bands (~6px) so slightly raised dashes stay inline.
    flat = " ".join(x[4] for x in sorted(items, key=lambda x: ((x[0] + 3) // 8, x[1])))
    m_title = re.search(
        r"Semester-wise Pattern for Students Admitted to\s+(.+?)\s+(?:Yea|Year)\b",
        flat,
        re.I,
    )
    title = m_title.group(1).strip() if m_title else flat[:80]
    code = _map_single_code(title)
    if not code:
        return None

    dc_m = re.search(
        r"Discipline\s+Core\s*[-:]?\s*(\d+(?:\s*(?:or|to|-)\s*\d+)?)\s*Units?\s*\(\s*(\d+)\s*Courses?",
        flat,
        re.I,
    )
    de_m = re.search(
        r"Discipline\s+Electives?\s*[-:]?\s*(\d+(?:\s*(?:or|to|-)\s*\d+)?)\s*Units?(?:\s*\(min\))?\s*[-:]*\s*\(?\s*(\d+)\s*Courses?",
        flat,
        re.I,
    )

    # General Bulletin Part IV-1 table: HUEL is 3 courses (8 units min) for all
    # Integrated First Degree programmes; OPEL is 15-27 units (5-9 courses).
    # Note the exact total (coursework units min = 129, courses min = 41).
    entry: dict = {
        "code": code,
        "name": title,
        "pdf_page": pdf_page,
        "huel_units_min": 8 if code != "BBA" else None,
        "huel_courses_min": 3 if code != "BBA" else None,
        "del_units_min": int(de_m.group(1).split()[0]) if de_m else None,
        "del_courses_min": int(de_m.group(2)) if de_m else None,
        "dc_units": dc_m.group(1) if dc_m else None,
        "dc_courses": int(dc_m.group(2)) if dc_m else None,
        "opel_units_min": 15 if code != "BBA" else None,
        "opel_courses_min": 5 if code != "BBA" else None,
    }
    return entry


def _extract_dual(page: ET.Element, pdf_page: int) -> dict | None:
    items = _page_items(page)
    # Sort into horizontal line bands (~6px) so slightly raised dashes stay inline.
    flat = " ".join(x[4] for x in sorted(items, key=lambda x: ((x[0] + 3) // 8, x[1])))
    m_title = re.search(r"(M\.Sc\.\s+.+?\s+with\s+.+?)(?:\)|Year\b)", flat, re.I)
    title = m_title.group(1).strip() if m_title else flat[:90]
    msc, be = _map_dual_codes(title)
    if not msc or not be:
        return None

    us = sorted(l for top, l, w, h, txt in items if txt == "U")
    left_u, right_u = (us[0], us[-1]) if len(us) >= 2 else (401, 667)
    mid = left_u + 30

    def h_default(entry: tuple[int, float, int, str]) -> float:
        return max(10.0, (entry[1] - entry[0]) * 2)

    def parse_half(is_right: bool) -> list[tuple[str, int, str]]:
        sub = [x for x in items if (x[1] >= mid if is_right else x[1] < mid)]
        u_col = right_u if is_right else left_u
        nums = [
            (top, top + h / 2, l, int(txt))
            for top, l, w, h, txt in sub
            if abs(l - u_col) <= 45 and re.fullmatch(r"\d+", txt) and 1 <= int(txt) <= 12
        ]
        texts = [
            (top, top + h / 2, l, txt)
            for top, l, w, h, txt in sub
            if abs(l - u_col) > 45
        ]
        texts.sort()
        blocks = []
        used: set[int] = set()
        for i, (top, cy, l, txt) in enumerate(texts):
            if i in used:
                continue
            tl = txt.lower()
            if not any(
                re.search(pat, tl)
                for pat in [
                    r"\bfi+r?st\s+disc",
                    r"\bsecond\s+disc",
                    r"\bhumanities",
                    r"\bopen\s*/?\s*humanities",
                    r"\bopen\s+elective",
                ]
            ):
                continue
            b_top, b_bot = top, top + h_default(texts[i])
            merged = txt
            used.add(i)
            for j in range(i + 1, len(texts)):
                ntop, ncy, nl, ntxt = texts[j]
                if (
                    ntop - b_bot <= 14
                    and abs(nl - l) <= 45
                    and ntxt.lower().strip(".") in (
                        "elective",
                        "electives",
                        "discipline",
                        "discipline elective",
                        "discipline electives",
                    )
                ):
                    merged += " " + ntxt
                    b_bot = ntop + h_default(texts[j])
                    used.add(j)
            ml = merged.lower()
            if "elective" not in ml:
                continue
            if re.search(r"\bfi+r?st\b", ml):
                kind = "first"
            elif re.search(r"\bsecond\b", ml):
                kind = "second"
            elif "open/humanities" in ml:
                kind = "oh"
            elif "humanities" in ml:
                kind = "huel"
            elif "open" in ml:
                kind = "opel"
            else:
                continue
            # Match strictly by vertical center distance against the row's label block.
            mid_y = (b_top + b_bot) / 2
            cands = [
                (abs(ncy - mid_y), val, ntop)
                for ntop, ncy, nl, val in nums
                if b_top - 4 <= ncy <= b_bot + 4
            ]
            if cands:
                cands.sort()
                best = cands[0]
                nums = [x for x in nums if not (x[0] == best[2] and x[3] == best[1])]
                blocks.append((kind, best[1], merged))
        return blocks

    all_blocks = parse_half(False) + parse_half(True)
    sums = {"first": 0, "second": 0, "huel": 0, "opel": 0, "oh": 0}
    parts: dict[str, list[int]] = {k: [] for k in sums}
    for k, v, _ in all_blocks:
        sums[k] += v
        parts[k].append(v)

    # General Bulletin rule (Part IV-2): every dual degree needs 8 HUEL units min (3 courses).
    # One chart (p263, B2_AD) omitted the left-side '3' cell in the printed PDF table.
    huel_units = max(sums["huel"], 8) if sums["huel"] > 0 else 8
    return {
        "key": f"{msc}_{be}",
        "first_branch": msc,
        "second_branch": be,
        "name": title,
        "pdf_page": pdf_page,
        "first_del_units": sums["first"],
        "first_del_parts": parts["first"],
        "second_del_units": sums["second"],
        "second_del_parts": parts["second"],
        "huel_units": huel_units,
        "huel_courses_min": 3,
        "opel_units": sums["opel"],
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("input", help="Path to Bulletin PDF or pre-extracted pdftohtml XML")
    ap.add_argument("--pages", default="211-313")
    ap.add_argument("--out", default="scripts/bulletin-electives-2025-26.json")
    args = ap.parse_args()

    inp = Path(args.input)
    first_page, last_page = (int(x) for x in args.pages.split("-", 1))
    if inp.suffix.lower() == ".xml":
        xml_bytes = inp.read_bytes()
    else:
        proc = subprocess.run(
            ["pdftohtml", "-xml", "-f", str(first_page), "-l", str(last_page), "-stdout", str(inp)],
            check=True,
            capture_output=True,
        )
        xml_bytes = proc.stdout

    root = ET.fromstring(xml_bytes)
    pages = root.findall("page")

    single: dict[str, dict] = {}
    dual: dict[str, dict] = {}
    for offset, page in enumerate(pages):
        pdf_page = first_page + offset
        if SINGLE_PAGE_RANGE[0] <= pdf_page <= SINGLE_PAGE_RANGE[1]:
            rec = _extract_single(page, pdf_page)
            if rec:
                single[rec["code"]] = rec
        elif DUAL_PAGE_RANGE[0] <= pdf_page <= DUAL_PAGE_RANGE[1]:
            rec = _extract_dual(page, pdf_page)
            if rec:
                dual[rec["key"]] = rec

    payload = {
        "source": "BITS Bulletin 2025-26, Part IV (PDF pages 211-313)",
        "general_rules": {
            "single_degree": {
                "huel_units_min": 8,
                "huel_courses_min": 3,
                "del_units_range": [12, 27],
                "del_courses_range": [4, 9],
                "opel_units_range": [15, 27],
                "opel_courses_range": [5, 9],
                "coursework_units_min": 129,
                "coursework_courses_min": 41,
                "total_units_min": 144,
                "total_courses_min": 42,
            },
            "dual_degree": {
                "huel_units_min": 8,
                "huel_courses_min": 3,
                "opel_note": "DELs of either degree fulfill OPELs of the other degree (Bulletin IV-2).",
            },
        },
        "single_degrees": single,
        "dual_degrees": dual,
    }
    out_path = Path(args.out)
    out_path.write_text(json.dumps(payload, indent=2) + "\n")
    print(f"Wrote {out_path}: {len(single)} single degrees, {len(dual)} dual degrees.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
