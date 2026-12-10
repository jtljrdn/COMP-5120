"""
Scale test for Operation 3 (delivery performance) at 1,000,000 orders.

Builds a separate test database from schema.sql (your real .db is not touched),
then times the Part 3 query for different date ranges with:
  1. no index on Orders
  2. idx_orders_placed  ON Orders(Placed_At)
  3. idx_orders_perf    ON Orders(Placed_At, Delivered_At, Picked_Up_At, Restaurant_ID, Driver_ID)

Run:  python3 scale_test.py
"""
import datetime
import os
import random
import sqlite3
import statistics
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMA = os.path.join(HERE, "schema.sql")
TEST_DB = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "scale_test.db")
N_ORDERS = 1_000_000

# Operation 3 query from Part 3
QUERY = """
SELECT 'Restaurant' AS Type, r.Name AS Name,
       COUNT(*) AS Delivered_Orders,
       ROUND(AVG((julianday(o.Picked_Up_At) - julianday(o.Placed_At)) * 1440), 1) AS Avg_Stage_Min,
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Placed_At)) * 1440), 1) AS Avg_Total_Min
FROM Orders o
JOIN Restaurant r ON r.Restaurant_ID = o.Restaurant_ID
WHERE o.Placed_At BETWEEN ? AND ?
  AND o.Delivered_At IS NOT NULL
GROUP BY r.Restaurant_ID

UNION ALL

SELECT 'Driver', u.Fname || ' ' || u.Lname,
       COUNT(*),
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Picked_Up_At)) * 1440), 1),
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Placed_At)) * 1440), 1)
FROM Orders o
JOIN "User" u ON u.User_ID = o.Driver_ID
WHERE o.Placed_At BETWEEN ? AND ?
  AND o.Delivered_At IS NOT NULL
GROUP BY o.Driver_ID

ORDER BY Type, Avg_Total_Min DESC
"""

RANGES = {
    "1 month": ("2026-10-01", "2026-11-01"),
    "1 year":  ("2025-11-01", "2026-11-01"),
}

INDEXES = {
    "no index":          None,
    "idx_orders_placed": "CREATE INDEX idx_orders_placed ON Orders(Placed_At)",
    "covering index":    "CREATE INDEX idx_orders_perf ON Orders(Placed_At, Delivered_At, "
                         "Picked_Up_At, Restaurant_ID, Driver_ID)",
}


def build_test_db():
    if os.path.exists(TEST_DB):
        os.remove(TEST_DB)
    conn = sqlite3.connect(TEST_DB)
    with open(SCHEMA) as f:
        conn.executescript(f.read())
    conn.execute("DROP INDEX IF EXISTS idx_orders_placed")   # start with no index

    random.seed(42)
    users = [(u, "First", f"Last{u}", f"user{u}@test.com", f"555-{u}", "x") for u in range(1, 2201)]
    conn.executemany('INSERT INTO "User" VALUES (?, ?, ?, ?, ?, ?)', users)
    conn.executemany("INSERT INTO Owner VALUES (?)", [(u,) for u in range(1, 101)])
    conn.executemany("INSERT INTO Customer VALUES (?)", [(u,) for u in range(101, 2001)])
    conn.executemany("INSERT INTO Driver (User_ID, License_Number) VALUES (?, ?)",
                     [(u, f"DL{u}") for u in range(2001, 2201)])
    conn.executemany("INSERT INTO Address (Address_ID, Customer_ID, Street1, City, State, Zip) "
                     "VALUES (?, ?, '1 Main St', 'Auburn', 'AL', '36830')",
                     [(u, u) for u in range(101, 2001)])
    conn.executemany("INSERT INTO Restaurant (Restaurant_ID, Owner_ID, Name, Street1, City, State, Zip) "
                     "VALUES (?, ?, ?, '1 College St', 'Auburn', 'AL', '36830')",
                     [(r, 1 + r % 100, f"Restaurant {r}") for r in range(1, 301)])

    # 1M orders spread over two years. Pickup/delivery times are written straight
    # to Orders (what trg_order_milestones would produce) to keep the load fast.
    start = datetime.datetime(2024, 12, 1)
    fmt = "%Y-%m-%d %H:%M:%S"
    rows = []
    for o in range(1, N_ORDERS + 1):
        placed = start + datetime.timedelta(minutes=random.randint(0, 2 * 365 * 24 * 60))
        picked = placed + datetime.timedelta(minutes=random.randint(10, 40))
        delivered = picked + datetime.timedelta(minutes=random.randint(10, 40))
        customer = 101 + o % 1900
        rows.append((o, customer, 1 + o % 300, 2001 + o % 200, customer,
                     placed.strftime(fmt), 25.00, picked.strftime(fmt), delivered.strftime(fmt)))
    conn.executemany("INSERT INTO Orders (Order_ID, Customer_ID, Restaurant_ID, Driver_ID, Address_ID, "
                     "Placed_At, Subtotal, Picked_Up_At, Delivered_At) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                     rows)
    conn.commit()
    return conn


def time_query(conn, start, end, runs=3):
    params = (start, end, start, end)
    times = []
    for _ in range(runs):
        t = time.perf_counter()
        conn.execute(QUERY, params).fetchall()
        times.append((time.perf_counter() - t) * 1000)
    plan = [row[3] for row in conn.execute("EXPLAIN QUERY PLAN " + QUERY, params)]
    orders_step = next(line for line in plan if line.startswith(("SCAN o", "SEARCH o")))
    return statistics.median(times), orders_step


def main():
    print(f"Building {N_ORDERS:,} orders in {TEST_DB} ...")
    t = time.time()
    conn = build_test_db()
    print(f"Done in {time.time() - t:.1f}s\n")

    for start, end in RANGES.values():
        n = conn.execute("SELECT COUNT(*) FROM Orders WHERE Placed_At BETWEEN ? AND ?",
                         (start, end)).fetchone()[0]
        print(f"{start} to {end}: {n:,} orders in range")
    print()

    for label, ddl in INDEXES.items():
        conn.execute("DROP INDEX IF EXISTS idx_orders_placed")
        conn.execute("DROP INDEX IF EXISTS idx_orders_perf")
        if ddl:
            conn.execute(ddl)
        print(f"== {label}")
        for range_name, (start, end) in RANGES.items():
            ms, step = time_query(conn, start, end)
            print(f"   {range_name:8} {ms:8.1f} ms   {step}")
        print()

    conn.close()


if __name__ == "__main__":
    main()
