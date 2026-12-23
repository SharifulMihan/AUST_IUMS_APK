#!/usr/bin/env python3
"""Convert Google Sheets CSV exports into validated AUST IUMS JSON datasets.

Usage:
  python tools/sheet_to_json.py --type calendar --input calendar.csv --output calendar/fall2026.json --term-id fall2026 --term-label "Fall 2026" --ref "No. AUST/..."
  python tools/sheet_to_json.py --type holidays --input holidays.csv --output holidays/2028.json --year 2028 --ref "Ref: AUST/..."

Expected CSV columns:
  calendar: id,title,shortTitle,dateRangeLabel,details,startDate,endDate,isMajorExam
  holidays: id,name,startDate,endDate,dateLabel,dayLabel,monthShort,dayBadge,subjectToMoon
"""

import argparse
import csv
import json
from pathlib import Path


def parse_bool(value: str) -> bool:
    return value.strip().lower() in {"1", "true", "yes", "y"}


def convert_calendar(args: argparse.Namespace) -> dict:
    events = []
    with Path(args.input).open("r", encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            event_id = (row.get("id") or "").strip()
            title = (row.get("title") or "").strip()
            if not event_id or not title:
                continue
            events.append(
                {
                    "id": event_id,
                    "title": title,
                    "shortTitle": (row.get("shortTitle") or title).strip(),
                    "dateRangeLabel": (row.get("dateRangeLabel") or "").strip(),
                    "details": (row.get("details") or "").strip(),
                    "startDate": (row.get("startDate") or "").strip(),
                    "endDate": (row.get("endDate") or "").strip(),
                    "isMajorExam": parse_bool(row.get("isMajorExam") or "false"),
                }
            )
    if not events:
        raise ValueError("No valid calendar rows found in CSV.")
    return {
        "schemaVersion": 1,
        "termId": args.term_id,
        "termLabel": args.term_label,
        "officeOrderRef": args.ref or "",
        "events": events,
    }


def convert_holidays(args: argparse.Namespace) -> dict:
    holidays = []
    with Path(args.input).open("r", encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            h_id = (row.get("id") or "").strip()
            name = (row.get("name") or "").strip()
            if not h_id or not name:
                continue
            holidays.append(
                {
                    "id": h_id,
                    "name": name,
                    "startDate": (row.get("startDate") or "").strip(),
                    "endDate": (row.get("endDate") or "").strip(),
                    "dateLabel": (row.get("dateLabel") or "").strip(),
                    "dayLabel": (row.get("dayLabel") or "").strip(),
                    "monthShort": (row.get("monthShort") or "").strip().upper(),
                    "dayBadge": (row.get("dayBadge") or "").strip(),
                    "subjectToMoon": parse_bool(row.get("subjectToMoon") or "false"),
                }
            )
    if not holidays:
        raise ValueError("No valid holiday rows found in CSV.")
    return {
        "schemaVersion": 1,
        "year": args.year,
        "title": f"AUST Holidays {args.year}",
        "officeOrderRef": args.ref or "",
        "holidays": holidays,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Convert CSV sheets to AUST IUMS JSON.")
    parser.add_argument("--type", choices=["calendar", "holidays"], required=True)
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--term-id", default="spring2026")
    parser.add_argument("--term-label", default="Spring 2026")
    parser.add_argument("--year", type=int, default=2027)
    parser.add_argument("--ref", default="")
    args = parser.parse_args()

    payload = convert_calendar(args) if args.type == "calendar" else convert_holidays(args)
    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {out_path}")


if __name__ == "__main__":
    main()
