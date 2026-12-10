import os
import sqlite3

DB_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "food_delivery_platform.db")


class AccessLayer:
    def __init__(self, db_path=DB_PATH):
        self.conn = sqlite3.connect(db_path)
        self.conn.row_factory = sqlite3.Row          # rows behave like dicts
        self.conn.execute("PRAGMA foreign_keys = ON")
        self.cursor = self.conn.cursor()

    def close(self):
        self.conn.close()

    def execute(self, query, params=None):
        self.cursor.execute(query, params or ())
        return [dict(row) for row in self.cursor.fetchall()]


# ---------------------------------------------------------------------------
# Operation 1: a customer places an order with several items and a promo code
# ---------------------------------------------------------------------------

def place_order(access_layer, customer_id, restaurant_id, address_id, items, promo_code,
                tax=0.0, delivery_fee=0.0, tip=0.0):
    """
    items: list of (item_id, quantity) tuples, e.g. [(101, 2), (105, 1)]
    Returns a dict: {"success": bool, "order_id": int | None, "subtotal": float,
                     "discount": float, "error": str | None}
    """
    if not items:
        return {"success": False, "order_id": None, "subtotal": 0, "discount": 0,
                "error": "Cart is empty"}

    # Build the cart CTE: VALUES (:i0, :q0), (:i1, :q1), ...
    params = {"rid": restaurant_id, "code": promo_code}
    cart_rows = []
    for n, (item_id, qty) in enumerate(items):
        params[f"i{n}"] = item_id
        params[f"q{n}"] = qty
        cart_rows.append(f"(:i{n}, :q{n})")

    check_query = f"""
    WITH cart(Item_ID, Quantity) AS (VALUES {", ".join(cart_rows)})
    SELECT
        SUM(mi.Price * c.Quantity)        AS Subtotal,
        COUNT(*)                          AS Items_Found,
        SUM(mi.Archived_At IS NOT NULL)   AS Archived_Items,
        SUM(mc.Restaurant_ID <> :rid)     AS Wrong_Restaurant_Items,
        CASE
          WHEN CURRENT_TIMESTAMP < COALESCE(p.Start_At, CURRENT_TIMESTAMP)
            OR CURRENT_TIMESTAMP > COALESCE(p.End_At,   CURRENT_TIMESTAMP) THEN 0
          WHEN SUM(mi.Price * c.Quantity) < COALESCE(p.Min_Order_Amount, 0) THEN 0
          WHEN p.Max_Uses IS NOT NULL AND p.Times_Used >= p.Max_Uses THEN 0
          WHEN p.Scope = 'Platform' THEN 1
          WHEN p.Scope = 'Restaurant' AND EXISTS (
                 SELECT 1 FROM Promo_Target_Restaurant ptr
                 WHERE ptr.Code = p.Code AND ptr.Restaurant_ID = :rid) THEN 1
          WHEN p.Scope = 'Category' AND EXISTS (
                 SELECT 1 FROM Promo_Target_Category ptc
                 WHERE ptc.Code = p.Code
                   AND ptc.Category_ID IN (SELECT mi2.Category_ID FROM Menu_Item mi2
                                           WHERE mi2.Item_ID IN (SELECT Item_ID FROM cart))) THEN 1
          ELSE 0
        END AS Promo_Valid,
        CASE WHEN p.Type = 'Percent'
             THEN ROUND(SUM(mi.Price * c.Quantity) * p.Value / 100.0, 2)
             ELSE p.Value END AS Discount_Amount
    FROM cart c
    JOIN Menu_Item     mi ON mi.Item_ID     = c.Item_ID
    JOIN Menu_Category mc ON mc.Category_ID = mi.Category_ID
    JOIN Promo_Code    p  ON p.Code         = :code
    """
    check = access_layer.execute(check_query, params)[0]

    # Validation
    error = None
    if check["Subtotal"] is None:
        error = "Promo code not found"
    elif check["Items_Found"] != len(items):
        error = "One or more items do not exist"
    elif check["Archived_Items"] > 0:
        error = "One or more items are no longer available"
    elif check["Wrong_Restaurant_Items"] > 0:
        error = "All items must come from the same restaurant"
    elif not check["Promo_Valid"]:
        error = "Promo code is not valid for this order"
    if error:
        return {"success": False, "order_id": None, "subtotal": check["Subtotal"] or 0,
                "discount": 0, "error": error}

    subtotal = check["Subtotal"]
    discount = min(check["Discount_Amount"], subtotal)   # never discount below $0

    # Insert the order, its items and the first status in one transaction
    try:
        with access_layer.conn:
            cur = access_layer.conn.execute(
                """INSERT INTO Orders (Customer_ID, Restaurant_ID, Address_ID, Promo_Code,
                                       Subtotal, Tax, Delivery_Fee, Tip, Discount_Amount)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (customer_id, restaurant_id, address_id, promo_code,
                 subtotal, tax, delivery_fee, tip, discount))
            order_id = cur.lastrowid

            for item_id, qty in items:
                # Unit_Price copies the current menu price
                access_layer.conn.execute(
                    """INSERT INTO Order_Item (Order_ID, Item_ID, Quantity, Unit_Price)
                       SELECT ?, Item_ID, ?, Price FROM Menu_Item WHERE Item_ID = ?""",
                    (order_id, qty, item_id))

            access_layer.conn.execute(
                """INSERT INTO Status_Update (Order_ID, Changed_At, Status)
                   SELECT Order_ID, Placed_At, 'Placed' FROM Orders WHERE Order_ID = ?""",
                (order_id,))
    except sqlite3.Error as e:
        return {"success": False, "order_id": None, "subtotal": subtotal,
                "discount": 0, "error": str(e)}

    return {"success": True, "order_id": order_id, "subtotal": subtotal,
            "discount": discount, "error": None}


# ---------------------------------------------------------------------------
# Operation 2: a restaurant owner changes an item's price or archives it
# ---------------------------------------------------------------------------

def update_menu_item(access_layer, owner_id, item_id, new_price=None, archive=False):
    """
    Pass new_price to reprice the item, or archive=True to archive it.
    Returns {"updated": bool, "error": str | None}. The Menu_Item_Log trigger
    records the change.
    """
    if (new_price is None) == (not archive):
        return {"updated": False, "error": "Pass either new_price or archive=True"}

    # Optimized query from Part 3: walk item -> category -> restaurant by primary key
    ownership_check = """
        WHERE Item_ID = ?
          AND (SELECT r.Owner_ID
               FROM Menu_Category mc
               JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
               WHERE mc.Category_ID = Menu_Item.Category_ID) = ?
    """
    if archive:
        query = "UPDATE Menu_Item SET Archived_At = CURRENT_TIMESTAMP" + ownership_check
        params = (item_id, owner_id)
    else:
        query = "UPDATE Menu_Item SET Price = ?" + ownership_check
        params = (new_price, item_id, owner_id)

    try:
        with access_layer.conn:
            cur = access_layer.conn.execute(query, params)
    except sqlite3.Error as e:
        return {"updated": False, "error": str(e)}

    if cur.rowcount == 0:
        return {"updated": False, "error": "Item not found or not owned by this owner"}
    return {"updated": True, "error": None}


# ---------------------------------------------------------------------------
# Operation 3: an admin views delivery-time performance for a date range
# ---------------------------------------------------------------------------

def get_delivery_performance(access_layer, start_date, end_date):
    """
    Dates as 'YYYY-MM-DD' strings. Returns a list of dicts, one per restaurant
    and one per driver:
    {"Type", "Name", "Delivered_Orders", "Avg_Stage_Min", "Avg_Total_Min"}
    Avg_Stage_Min is prep time for restaurants and drive time for drivers.
    """
    # Optimized query from Part 3 (uses Picked_Up_At / Delivered_At on Orders)
    query = """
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
    return access_layer.execute(query, (start_date, end_date, start_date, end_date))


def main():
    access_layer = AccessLayer()

    print("Delivery performance, Nov 2026:")
    for row in get_delivery_performance(access_layer, "2026-11-01", "2026-12-01"):
        print(row)

    print("Place order for customer 4, restaurant 1, address 112, items (1, 2), (2, 1), promo code WAREAGLE5, tip 3.00:")
    print(place_order(access_layer, customer_id=4, restaurant_id=1, address_id=112,
                      items=[(1, 2), (2, 1)], promo_code="WAREAGLE5", tip=3.00))
    print("Update price of item 1 to 14.99 for owner 10:")
    print(update_menu_item(access_layer, owner_id=10, item_id=1, new_price=14.99))
    print("Archive item 11 for owner 10:")
    print(update_menu_item(access_layer, owner_id=10, item_id=11, archive=True))

    access_layer.close()


if __name__ == "__main__":
    main()
