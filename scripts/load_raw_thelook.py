"""Load the 7 raw theLook eCommerce CSV files into DuckDB schema `raw` (Bronze layer).

Uses `sample_size=-1` in `read_csv_auto` so DuckDB scans the full file for type
inference (preventing mis-inference like `gender` -> BOOLEAN or sparse timestamps
-> VARCHAR on partial samples).
"""

from pathlib import Path
import duckdb

PROJECT_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = PROJECT_ROOT / "data" / "raw"
DB_PATH = PROJECT_ROOT / "warehouse.duckdb"

RAW_TABLES = [
    "distribution_centers",
    "events",
    "inventory_items",
    "order_items",
    "orders",
    "products",
    "users",
]


def main() -> None:
    if not DATA_DIR.exists():
        raise FileNotFoundError(f"Source CSV directory not found: {DATA_DIR}")

    con = duckdb.connect(str(DB_PATH))
    con.execute("CREATE SCHEMA IF NOT EXISTS raw;")

    for table_name in RAW_TABLES:
        csv_path = DATA_DIR / f"{table_name}.csv"
        if not csv_path.exists():
            raise FileNotFoundError(f"Missing CSV file: {csv_path}")

        con.execute(
            f"""
            CREATE OR REPLACE TABLE raw.{table_name} AS
            SELECT * FROM read_csv_auto(?, header=true, sample_size=-1);
            """,
            [str(csv_path)],
        )
        row_count = con.execute(
            f"SELECT COUNT(*) FROM raw.{table_name};"
        ).fetchone()[0]
        print(f"Loaded raw.{table_name:<24} -> {row_count:>10,} rows")

    con.close()
    print(f"\nDone! Bronze warehouse ready at: {DB_PATH}")


if __name__ == "__main__":
    main()
