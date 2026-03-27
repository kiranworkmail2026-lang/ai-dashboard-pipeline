#!/usr/bin/env python3
"""
Reload grocery (PDF) and importers (XLSX) data into native ClickHouse.
Run with: python3 scripts/reload_data.py
"""

import os
import sys
import pdfplumber
import openpyxl
import clickhouse_connect
import re

DOWNLOADS = os.path.expanduser("~/Downloads")

# ClickHouse native install: default user, no password
CH = clickhouse_connect.get_client(
    host="localhost",
    port=8123,
    username="default",
    password="",
)

# ─────────────────────────────────────────────────────────────
# PART 1: Alberta Grocery Sales PDF → 'grocery' database
# ─────────────────────────────────────────────────────────────

def clean_cell(val):
    if val is None:
        return None
    s = str(val).strip().replace("\n", " ")
    if s.lower() in ("na", "n/a", "-", ""):
        return None
    return s

def parse_grocery_pdf(pdf_path):
    rows = []
    with pdfplumber.open(pdf_path) as pdf:
        for page in pdf.pages:
            tables = page.extract_tables()
            for table in tables:
                for row in table:
                    cleaned = [clean_cell(c) for c in row]
                    if all(v is None for v in cleaned):
                        continue
                    rows.append(cleaned)
    return rows

def load_grocery():
    pdf_path = os.path.join(DOWNLOADS, "agi-alberta-retail-grocery-sales.pdf")
    if not os.path.exists(pdf_path):
        print("  ✗ Grocery PDF not found:", pdf_path)
        return

    print("[1/2] Parsing Alberta grocery PDF...")
    all_rows = parse_grocery_pdf(pdf_path)
    print(f"  → Parsed {len(all_rows)} raw rows")

    # Find header row (contains "Category" or "Year" or numeric year column)
    header_idx = None
    for i, row in enumerate(all_rows):
        non_null = [c for c in row if c is not None]
        if len(non_null) >= 3 and any(
            c and (c.lower() in ("category", "product", "item", "year") or re.match(r"20\d{2}", c))
            for c in non_null
        ):
            header_idx = i
            break

    if header_idx is None:
        header_idx = 0
        print("  ⚠  Could not detect header row, using row 0")

    headers = all_rows[header_idx]
    data_rows = all_rows[header_idx + 1:]

    # Normalize headers
    def norm(h):
        if h is None:
            return "col"
        return re.sub(r"[^a-zA-Z0-9_]", "_", h.strip().lower())[:60] or "col"

    col_names = []
    seen = {}
    for h in headers:
        n = norm(h)
        if n in seen:
            seen[n] += 1
            n = f"{n}_{seen[n]}"
        else:
            seen[n] = 0
        col_names.append(n)

    print(f"  → Columns: {col_names}")

    # Create database and table
    CH.command("CREATE DATABASE IF NOT EXISTS grocery")
    col_defs = ", ".join(f"`{c}` Nullable(String)" for c in col_names)
    CH.command(f"DROP TABLE IF EXISTS grocery.retail_sales")
    CH.command(f"""
        CREATE TABLE grocery.retail_sales (
            {col_defs}
        ) ENGINE = MergeTree()
        ORDER BY tuple()
    """)

    # Insert rows
    insert_rows = []
    for row in data_rows:
        # Pad or trim to match column count
        padded = (list(row) + [None] * len(col_names))[:len(col_names)]
        insert_rows.append(padded)

    if insert_rows:
        CH.insert("grocery.retail_sales", insert_rows, column_names=col_names)
        print(f"  ✓ Inserted {len(insert_rows)} rows into grocery.retail_sales")
    else:
        print("  ⚠  No data rows to insert")

# ─────────────────────────────────────────────────────────────
# PART 2: Canadian Importers XLSX → 'importers' database
# ─────────────────────────────────────────────────────────────

IMPORTERS_FILES = [
    ("HS10Description2023.xlsx",            "hs10_description"),
    ("HS6Description2023.xlsx",             "hs6_description"),
    ("MajorImportersbyHS102023.xlsx",       "major_importers_hs10"),
    ("MajorImportersbyHS62023.xlsx",        "major_importers_hs6"),
    ("MajorImportersbyHS6byCountry2023.xlsx","major_importers_hs6_country"),
    ("MajorImportersbycity2023.xlsx",       "major_importers_city"),
    ("MajorImportersbyCountry2023.xlsx",    "major_importers_country"),
]

def norm_col(h):
    if h is None:
        return "col"
    return re.sub(r"[^a-zA-Z0-9_]", "_", str(h).strip().lower())[:60] or "col"

def load_xlsx_file(filepath, table_name):
    wb = openpyxl.load_workbook(filepath, read_only=True, data_only=True)
    ws = wb.active

    rows_iter = ws.iter_rows(values_only=True)
    header = next(rows_iter, None)
    if header is None:
        print(f"  ⚠  {table_name}: empty file, skipping")
        return

    # Build unique column names
    col_names = []
    seen = {}
    for h in header:
        n = norm_col(h)
        if n in seen:
            seen[n] += 1
            n = f"{n}_{seen[n]}"
        else:
            seen[n] = 0
        col_names.append(n)

    # Create table
    col_defs = ", ".join(f"`{c}` Nullable(String)" for c in col_names)
    CH.command(f"DROP TABLE IF EXISTS importers.{table_name}")
    CH.command(f"""
        CREATE TABLE importers.{table_name} (
            {col_defs}
        ) ENGINE = MergeTree()
        ORDER BY tuple()
    """)

    # Stream rows in batches
    BATCH = 5000
    batch = []
    total = 0
    for row in rows_iter:
        padded = ([str(v) if v is not None else None for v in row] + [None] * len(col_names))[:len(col_names)]
        batch.append(padded)
        if len(batch) >= BATCH:
            CH.insert(f"importers.{table_name}", batch, column_names=col_names)
            total += len(batch)
            batch = []
    if batch:
        CH.insert(f"importers.{table_name}", batch, column_names=col_names)
        total += len(batch)

    wb.close()
    print(f"  ✓ {table_name}: {total:,} rows")
    return total

def load_importers():
    print("[2/2] Loading Canadian Importers XLSX files...")
    CH.command("CREATE DATABASE IF NOT EXISTS importers")

    grand_total = 0
    for filename, table_name in IMPORTERS_FILES:
        fpath = os.path.join(DOWNLOADS, filename)
        if not os.path.exists(fpath):
            print(f"  ✗ Missing: {filename}")
            continue
        print(f"  → Loading {filename} → importers.{table_name}")
        n = load_xlsx_file(fpath, table_name)
        if n:
            grand_total += n

    print(f"  ✓ Total importers rows loaded: {grand_total:,}")

# ─────────────────────────────────────────────────────────────
# MAIN
# ─────────────────────────────────────────────────────────────

if __name__ == "__main__":
    print("=" * 55)
    print("  RELOADING DATA INTO NATIVE CLICKHOUSE")
    print("=" * 55)

    load_grocery()
    load_importers()

    print("\n" + "=" * 55)
    print("  VERIFICATION")
    print("=" * 55)

    # Verify row counts
    dbs = ["grocery", "importers"]
    for db in dbs:
        try:
            tables = CH.query(f"SHOW TABLES FROM {db}").result_rows
            for (t,) in tables:
                count = CH.query(f"SELECT count() FROM {db}.{t}").result_rows[0][0]
                print(f"  {db}.{t}: {count:,} rows")
        except Exception as e:
            print(f"  ✗ {db}: {e}")

    print("\nDone! ✓")
