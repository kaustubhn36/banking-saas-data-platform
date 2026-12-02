"""
Module 3: the same data as CSV, JSON Lines, Parquet and Delta Lake, side by side.

Runs on your laptop, no Azure needed. It reads the 9 ledger files, writes them in
each format under local_lake/ (ignored by Git), and prints what's different:
size, data types, column and partition pruning, and Delta's transaction log and
time travel.

Usage (from the repository root):
    pip install -r scripts/python/requirements.txt
    python scripts/python/file_formats_demo.py
"""

import glob
import os
import re
import shutil

import pandas as pd
import pyarrow.dataset as ds
import pyarrow.parquet as pq
from deltalake import DeltaTable, write_deltalake

SOURCE = "datasets/files/transactions"
LAKE = "local_lake"


def size_of(path: str) -> int:
    """Total bytes of a file, or of every file under a folder."""
    if os.path.isfile(path):
        return os.path.getsize(path)
    return sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(path) for f in fs)


def title(text: str) -> None:
    print(f"\n=== {text} ===")


def main() -> None:
    if not os.path.isdir(SOURCE):
        raise SystemExit("Run this from the repository root (the folder with README.md).")
    shutil.rmtree(LAKE, ignore_errors=True)
    os.makedirs(LAKE)

    # 1. Read the CSV files. CSV has no types: everything arrives as text. -----------
    title("1. Read 9 ledger CSV files")
    frames = []
    for path in sorted(glob.glob(f"{SOURCE}/transactions_T*_2026-*.csv")):
        df = pd.read_csv(path, dtype=str, keep_default_na=False)
        df["source_file"] = os.path.basename(path)
        frames.append(df)
    raw = pd.concat(frames, ignore_index=True)
    print(f"rows: {len(raw)}   columns: {len(raw.columns)}   files: {len(frames)}")
    print("CSV column types (pandas):", sorted(set(str(t) for t in raw.dtypes)), "<- all text")

    # A multi-tenant check you'll automate in Module 10:
    file_tenant = raw["source_file"].str.extract(r"transactions_(T\d{3})_")[0]
    wrong = raw[raw["tenant_id"] != file_tenant]
    print(f"rows whose tenant_id doesn't match the file's tenant: {len(wrong)}")
    for _, r in wrong.iterrows():
        print(f"   {r['transaction_id']} says {r['tenant_id'] or '(empty)'} but is in {r['source_file']}")

    # 2. Give the data real types (bad values become empty) -------------------------
    title("2. Apply types: amount -> number, transaction_ts -> timestamp")
    typed = raw.drop(columns=["source_file"]).copy()
    typed["amount"] = pd.to_numeric(typed["amount"], errors="coerce")
    typed["transaction_ts"] = pd.to_datetime(typed["transaction_ts"], format="%Y-%m-%d %H:%M:%S",
                                             errors="coerce").dt.tz_localize("UTC")
    bad_amount = typed["amount"].isna() | (typed["amount"] <= 0)
    bad_ts = typed["transaction_ts"].isna()
    print(f"amounts that are not a positive number: {int(bad_amount.sum())}")
    print(f"timestamps not in yyyy-MM-dd HH:mm:ss : {int(bad_ts.sum())}")
    print("(Module 10 sends rows like these to the rejected/ layer with a reason.)")

    # 3. Write the same data in four formats ------------------------------------------
    title("3. Write CSV, JSON Lines, Parquet and Delta")
    csv_path = f"{LAKE}/csv/transactions.csv"
    jsonl_path = f"{LAKE}/jsonl/transactions.jsonl"
    parquet_path = f"{LAKE}/parquet/transactions.parquet"
    parquet_part = f"{LAKE}/parquet_partitioned"
    delta_path = f"{LAKE}/delta/transactions"
    for p in (csv_path, jsonl_path, parquet_path):
        os.makedirs(os.path.dirname(p), exist_ok=True)

    raw.drop(columns=["source_file"]).to_csv(csv_path, index=False, lineterminator="\n")
    typed.to_json(jsonl_path, orient="records", lines=True, date_format="iso")
    typed.to_parquet(parquet_path, index=False, compression="snappy")
    typed.to_parquet(parquet_part, index=False, compression="snappy", partition_cols=["tenant_id"])
    write_deltalake(delta_path, typed, partition_by=["tenant_id"], mode="overwrite")

    rows = [("CSV", csv_path), ("JSON Lines", jsonl_path), ("Parquet (1 file)", parquet_path),
            ("Parquet (by tenant)", parquet_part), ("Delta (by tenant)", delta_path)]
    base = size_of(csv_path)
    print(f"{'format':<22}{'bytes':>10}{'vs CSV':>9}")
    for name, path in rows:
        b = size_of(path)
        print(f"{name:<22}{b:>10,}{b / base:>8.0%}")

    # 4. Parquet stores the schema -----------------------------------------------------
    title("4. Parquet schema (types travel with the file)")
    schema = pq.read_schema(parquet_path)
    for field in schema:
        if field.name in ("transaction_id", "transaction_ts", "amount"):
            print(f"   {field.name:<16} {field.type}")
    meta = pq.ParquetFile(parquet_path).metadata
    print(f"row groups: {meta.num_row_groups}   rows: {meta.num_rows}   columns: {meta.num_columns}")

    # 5. Column pruning and partition pruning ----------------------------------------
    title("5. Read less: column pruning and partition pruning")
    two_cols = pq.read_table(parquet_path, columns=["tenant_id", "amount"])
    print(f"read only 2 of {meta.num_columns} columns: {two_cols.num_rows} rows x {two_cols.num_columns} columns")
    dataset = ds.dataset(parquet_part, format="parquet", partitioning="hive")
    t002 = dataset.to_table(filter=ds.field("tenant_id") == "T002")
    files_read = [f for f in dataset.files if "tenant_id=T002" in f]
    print(f"tenant_id = 'T002': {t002.num_rows} rows from {len(files_read)} of {len(dataset.files)} files")
    print("partition folders:", sorted({re.search(r"tenant_id=T\d{3}", f).group(0) for f in dataset.files}))

    # 6. Delta Lake: a transaction log on top of Parquet ---------------------------------
    title("6. Delta Lake: update, history, time travel")
    dt = DeltaTable(delta_path)
    print(f"version {dt.version()}: {len(dt.file_uris())} Parquet files")
    # A late correction arrives: the bank reversed one payment.
    dt.update(predicate="tenant_id = 'T001' AND transaction_id = 'T100293'",
              updates={"status": "'REVERSED'"})
    dt = DeltaTable(delta_path)
    print(f"version {dt.version()}: after UPDATE of 1 row")
    for h in dt.history():
        print(f"   v{h.get('version')}: {h.get('operation')}")
    def status_at(version=None):
        table = DeltaTable(delta_path, version=version).to_pyarrow_dataset().to_table().to_pandas()
        # Filter on tenant_id too: T100293 exists in all three banks!
        row = table[(table["tenant_id"] == "T001") & (table["transaction_id"] == "T100293")]
        return row["status"].iloc[0]
    print(f"T001/T100293 status today: {status_at()}   at version 0 (time travel): {status_at(0)}")
    log = sorted(os.listdir(f"{delta_path}/_delta_log"))
    print("_delta_log/:", [f for f in log if f.endswith(".json")])

    title("Done")
    print(f"Open the folder {LAKE}/ in VS Code to look at the files.")


if __name__ == "__main__":
    main()
