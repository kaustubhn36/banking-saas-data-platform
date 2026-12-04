"""Turn a CSV file into T-SQL that refills a staging table (Module 5).

    python3 scripts/python/csv_to_sql_inserts.py datasets/azure_sql/card_transactions.csv staging.card_transactions_raw

Prints to stdout: TRUNCATE of the table, then INSERT batches of at most 500 rows
(T-SQL allows up to 1000 rows per VALUES list), separated by GO, so sqlcmd can
run it directly. Every value is sent as text (N'...'), exactly as it is in the
file: staging keeps the raw data, and the load procedure does the cleaning and
type checks. Empty fields become NULL. Column names come from the CSV header.

Uses only the Python standard library, so it runs in Cloud Shell as is.
"""
import csv
import sys

BATCH_ROWS = 500


def sql_text(value: str) -> str:
    """A CSV field as a T-SQL Unicode string literal, or NULL when empty."""
    if value == "":
        return "NULL"
    return "N'" + value.replace("'", "''") + "'"


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit("usage: csv_to_sql_inserts.py <file.csv> <schema.table>")
    path, table = sys.argv[1], sys.argv[2]
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.reader(f)
        header = next(reader)
        rows = list(reader)

    columns = ", ".join(f"[{c.strip()}]" for c in header)
    out = sys.stdout
    out.write("SET NOCOUNT ON;\n")
    out.write(f"TRUNCATE TABLE {table};\nGO\n")
    for start in range(0, len(rows), BATCH_ROWS):
        batch = rows[start:start + BATCH_ROWS]
        values = ",\n".join("(" + ", ".join(sql_text(v) for v in row) + ")" for row in batch)
        out.write(f"INSERT INTO {table} ({columns}) VALUES\n{values};\nGO\n")
    out.write(f"PRINT 'copied {len(rows)} rows into {table}';\nGO\n")


if __name__ == "__main__":
    main()
