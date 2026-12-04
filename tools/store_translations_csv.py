#!/usr/bin/env python3
"""Writes store/translations.csv: the Google Play listing in every language,
one row per language (language, code, app name, short description, full
description), for Play Console's "Import translations with AI", which reads
the translations from an uploaded file. Built from store/listing/<code>/.

    python3 tools/store_translations_csv.py
"""
import csv
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent / "store"
NAMES = {
    "en-US": "English (United States)",
    "ru-RU": "Russian",
    "uk": "Ukrainian",
    "es-ES": "Spanish (Spain)",
    "pt-BR": "Portuguese (Brazil)",
    "de-DE": "German",
    "fr-FR": "French",
    "it-IT": "Italian",
    "pl-PL": "Polish",
    "tr-TR": "Turkish",
}
FIELDS = [("App name", "title.txt", 30), ("Short description", "short_description.txt", 80),
          ("Full description", "full_description.txt", 4000)]


def main() -> None:
    out = ROOT / "translations.csv"
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["Language", "Language code"] + [name for name, _, _ in FIELDS])
        for code, name in NAMES.items():
            row = [name, code]
            for field, fn, limit in FIELDS:
                text = (ROOT / "listing" / code / fn).read_text(encoding="utf-8").strip()
                if len(text) > limit:
                    raise SystemExit(f"{code}/{fn}: {len(text)} characters, Google Play allows {limit}")
                row.append(text)
            w.writerow(row)
    print(f"wrote {out} ({len(NAMES)} languages)")


if __name__ == "__main__":
    main()
