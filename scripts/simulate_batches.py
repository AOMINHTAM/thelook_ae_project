"""Simulate daily incremental batches (Day 0 -> Day 3) into DuckDB `landing` schema.

Reads static Bronze tables (`raw.events`, `raw.users`) and produces synthetic
daily batches with `_batch_date`, `_loaded_at`, and `_updated_at_utc` matching
the Stage 2 design spec (`docs/stage2_design.md`: K=5, M=3, X=4, Y=2).

Usage:
    python scripts/simulate_batches.py --reset --date 2024-01-14
    python scripts/simulate_batches.py --date 2024-01-15
    python scripts/simulate_batches.py --all
"""

import argparse
from pathlib import Path
import duckdb

PROJECT_ROOT = Path(__file__).resolve().parent.parent
DB_PATH = PROJECT_ROOT / "warehouse.duckdb"

K_LATE_EVENTS = 5
M_LATE_USERS = 3
X_SCD2_DAY2 = 4
Y_SCD2_DAY3 = 2

VALID_DATES = ["2024-01-14", "2024-01-15", "2024-01-16", "2024-01-17"]


def reset_landing(con: duckdb.DuckDBPyConnection) -> None:
    """Create/reset `landing.events` and `landing.users` with empty schemas."""
    con.execute("CREATE SCHEMA IF NOT EXISTS landing;")
    con.execute("DROP TABLE IF EXISTS landing.events;")
    con.execute("DROP TABLE IF EXISTS landing.users;")

    con.execute(
        """
        CREATE TABLE landing.events AS
        SELECT
            *,
            CAST(NULL AS DATE) AS _batch_date,
            CAST(NULL AS TIMESTAMPTZ) AS _loaded_at,
            CAST(NULL AS TIMESTAMPTZ) AS _updated_at_utc
        FROM raw.events
        WHERE 1 = 0;
        """
    )
    con.execute(
        """
        CREATE TABLE landing.users AS
        SELECT
            *,
            CAST(NULL AS DATE) AS _batch_date,
            CAST(NULL AS TIMESTAMPTZ) AS _loaded_at,
            CAST(NULL AS TIMESTAMPTZ) AS _updated_at_utc
        FROM raw.users
        WHERE 1 = 0;
        """
    )
    print("Reset schema `landing` (landing.events, landing.users).")


def _ensure_landing_tables(con: duckdb.DuckDBPyConnection) -> None:
    exists = con.execute(
        """
        SELECT COUNT(*)
        FROM information_schema.tables
        WHERE table_schema = 'landing'
          AND table_name IN ('events', 'users');
        """
    ).fetchone()[0]
    if exists != 2:
        reset_landing(con)


def load_batch(con: duckdb.DuckDBPyConnection, run_date: str) -> None:
    """Load a single simulated batch date into `landing.events` and `landing.users`."""
    if run_date not in VALID_DATES:
        raise ValueError(f"Unsupported run_date={run_date}. Must be one of {VALID_DATES}")

    _ensure_landing_tables(con)

    # Make re-running the same batch date idempotent in landing
    con.execute("DELETE FROM landing.events WHERE _batch_date = CAST(? AS DATE);", [run_date])
    con.execute("DELETE FROM landing.users WHERE _batch_date = CAST(? AS DATE);", [run_date])

    if run_date == "2024-01-14":
        con.execute(
            """
            INSERT INTO landing.events
            SELECT
                *,
                DATE '2024-01-14' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                created_at AS _updated_at_utc
            FROM raw.events
            WHERE created_at < TIMESTAMPTZ '2024-01-15 00:00:00+00';
            """
        )
        con.execute(
            """
            INSERT INTO landing.users
            SELECT
                *,
                DATE '2024-01-14' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                created_at AS _updated_at_utc
            FROM raw.users
            WHERE created_at < TIMESTAMPTZ '2024-01-15 00:00:00+00';
            """
        )

    elif run_date == "2024-01-15":
        # Hold back K=5 earliest events of Day 1 for Day 3 (Late-Arriving Fact)
        con.execute(
            f"""
            INSERT INTO landing.events
            WITH day1_events AS (
                SELECT *
                FROM raw.events
                WHERE created_at >= TIMESTAMPTZ '2024-01-15 00:00:00+00'
                  AND created_at < TIMESTAMPTZ '2024-01-16 00:00:00+00'
            ),
            held_back AS (
                SELECT id FROM day1_events ORDER BY id LIMIT {K_LATE_EVENTS}
            )
            SELECT
                e.*,
                DATE '2024-01-15' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                e.created_at AS _updated_at_utc
            FROM day1_events e
            WHERE e.id NOT IN (SELECT id FROM held_back);
            """
        )
        con.execute(
            """
            INSERT INTO landing.users
            SELECT
                *,
                DATE '2024-01-15' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                created_at AS _updated_at_utc
            FROM raw.users
            WHERE created_at >= TIMESTAMPTZ '2024-01-15 00:00:00+00'
              AND created_at < TIMESTAMPTZ '2024-01-16 00:00:00+00';
            """
        )

    elif run_date == "2024-01-16":
        con.execute(
            """
            INSERT INTO landing.events
            SELECT
                *,
                DATE '2024-01-16' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                created_at AS _updated_at_utc
            FROM raw.events
            WHERE created_at >= TIMESTAMPTZ '2024-01-16 00:00:00+00'
              AND created_at < TIMESTAMPTZ '2024-01-17 00:00:00+00';
            """
        )
        # Hold back M=3 users who have events on Day 2 (Late-Arriving Dimension)
        # + X=4 existing Day 0 users changing address on Day 2 (SCD2)
        con.execute(
            f"""
            INSERT INTO landing.users
            WITH day2_users AS (
                SELECT *
                FROM raw.users
                WHERE created_at >= TIMESTAMPTZ '2024-01-16 00:00:00+00'
                  AND created_at < TIMESTAMPTZ '2024-01-17 00:00:00+00'
            ),
            held_back_users AS (
                SELECT u.id
                FROM day2_users u
                WHERE EXISTS (
                    SELECT 1
                    FROM raw.events e
                    WHERE CAST(e.user_id AS BIGINT) = u.id
                      AND e.created_at >= TIMESTAMPTZ '2024-01-16 00:00:00+00'
                      AND e.created_at < TIMESTAMPTZ '2024-01-17 00:00:00+00'
                )
                ORDER BY u.id
                LIMIT {M_LATE_USERS}
            ),
            scd2_day2 AS (
                SELECT
                    id,
                    first_name,
                    last_name,
                    email,
                    age,
                    gender,
                    'California' AS state,
                    street_address,
                    '94105' AS postal_code,
                    'San Francisco' AS city,
                    'United States' AS country,
                    latitude,
                    longitude,
                    traffic_source,
                    created_at
                FROM raw.users
                WHERE created_at < TIMESTAMPTZ '2024-01-15 00:00:00+00'
                ORDER BY id
                LIMIT {X_SCD2_DAY2}
            )
            SELECT
                u.*,
                DATE '2024-01-16' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                u.created_at AS _updated_at_utc
            FROM day2_users u
            WHERE u.id NOT IN (SELECT id FROM held_back_users)
            UNION ALL
            SELECT
                s.*,
                DATE '2024-01-16' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                TIMESTAMPTZ '2024-01-16 12:00:00+00' AS _updated_at_utc
            FROM scd2_day2 s;
            """
        )

    elif run_date == "2024-01-17":
        # Day 3 events + K=5 late-arriving events from Day 1
        con.execute(
            f"""
            INSERT INTO landing.events
            WITH day3_events AS (
                SELECT *
                FROM raw.events
                WHERE created_at >= TIMESTAMPTZ '2024-01-17 00:00:00+00'
                  AND created_at < TIMESTAMPTZ '2024-01-18 00:00:00+00'
            ),
            late_day1_events AS (
                SELECT *
                FROM raw.events
                WHERE created_at >= TIMESTAMPTZ '2024-01-15 00:00:00+00'
                  AND created_at < TIMESTAMPTZ '2024-01-16 00:00:00+00'
                ORDER BY id
                LIMIT {K_LATE_EVENTS}
            )
            SELECT
                *,
                DATE '2024-01-17' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                created_at AS _updated_at_utc
            FROM day3_events
            UNION ALL
            SELECT
                *,
                DATE '2024-01-17' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                created_at AS _updated_at_utc
            FROM late_day1_events;
            """
        )
        # M=3 late-arriving users from Day 2 + Y=2 existing Day 0 users changing address on Day 3
        con.execute(
            f"""
            INSERT INTO landing.users
            WITH day2_users AS (
                SELECT *
                FROM raw.users
                WHERE created_at >= TIMESTAMPTZ '2024-01-16 00:00:00+00'
                  AND created_at < TIMESTAMPTZ '2024-01-17 00:00:00+00'
            ),
            late_day2_users AS (
                SELECT u.*
                FROM day2_users u
                WHERE EXISTS (
                    SELECT 1
                    FROM raw.events e
                    WHERE CAST(e.user_id AS BIGINT) = u.id
                      AND e.created_at >= TIMESTAMPTZ '2024-01-16 00:00:00+00'
                      AND e.created_at < TIMESTAMPTZ '2024-01-17 00:00:00+00'
                )
                ORDER BY u.id
                LIMIT {M_LATE_USERS}
            ),
            scd2_day3 AS (
                SELECT
                    id,
                    first_name,
                    last_name,
                    email,
                    age,
                    gender,
                    'New York' AS state,
                    street_address,
                    '10001' AS postal_code,
                    'New York' AS city,
                    'United States' AS country,
                    latitude,
                    longitude,
                    traffic_source,
                    created_at
                FROM raw.users
                WHERE created_at < TIMESTAMPTZ '2024-01-15 00:00:00+00'
                ORDER BY id
                OFFSET {X_SCD2_DAY2}
                LIMIT {Y_SCD2_DAY3}
            )
            SELECT
                *,
                DATE '2024-01-17' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                created_at AS _updated_at_utc
            FROM late_day2_users
            UNION ALL
            SELECT
                *,
                DATE '2024-01-17' AS _batch_date,
                CURRENT_TIMESTAMP AS _loaded_at,
                TIMESTAMPTZ '2024-01-17 12:00:00+00' AS _updated_at_utc
            FROM scd2_day3;
            """
        )

    ev_cnt = con.execute("SELECT COUNT(*) FROM landing.events;").fetchone()[0]
    us_cnt = con.execute("SELECT COUNT(*) FROM landing.users;").fetchone()[0]
    print(f"[{run_date}] Cumulative -> landing.events: {ev_cnt:,} | landing.users: {us_cnt:,}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Simulate Stage 2 daily batches into DuckDB `landing`.")
    parser.add_argument("--reset", action="store_true", help="Reset landing.events and landing.users before loading.")
    parser.add_argument("--date", type=str, help="Batch date to load (YYYY-MM-DD).")
    parser.add_argument("--all", action="store_true", help="Reset and load Day 0 -> Day 3 sequentially.")
    args = parser.parse_args()

    if not args.reset and not args.date and not args.all:
        parser.error("Provide --all, --reset, and/or --date YYYY-MM-DD.")

    con = duckdb.connect(str(DB_PATH))
    try:
        if args.all:
            reset_landing(con)
            for d in VALID_DATES:
                load_batch(con, d)
        else:
            if args.reset:
                reset_landing(con)
            if args.date:
                load_batch(con, args.date)
    finally:
        con.close()


if __name__ == "__main__":
    main()
