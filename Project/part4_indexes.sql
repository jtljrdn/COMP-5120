-- ===================== PART 4: INDEXING =====================
-- Start from a clean slate so the "before" plans are reproducible
DROP INDEX IF EXISTS idx_orders_placed;
DROP INDEX IF EXISTS idx_orders_perf;
DROP INDEX IF EXISTS idx_restaurant_owner;
DROP INDEX IF EXISTS idx_category_rest;

-- ---------- Index 1 (KEPT): Orders(Placed_At) for Operation 3 ----------
-- BEFORE
EXPLAIN QUERY PLAN
SELECT 'Restaurant' AS Type, r.Name AS Name,
       COUNT(*) AS Delivered_Orders,
       ROUND(AVG((julianday(o.Picked_Up_At) - julianday(o.Placed_At)) * 1440), 1) AS Avg_Stage_Min,
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Placed_At)) * 1440), 1) AS Avg_Total_Min
FROM Orders o
JOIN Restaurant r ON r.Restaurant_ID = o.Restaurant_ID
WHERE o.Placed_At BETWEEN '2026-11-01' AND '2026-12-01'
  AND o.Delivered_At IS NOT NULL
GROUP BY r.Restaurant_ID
UNION ALL
SELECT 'Driver', u.Fname || ' ' || u.Lname,
       COUNT(*),
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Picked_Up_At)) * 1440), 1),
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Placed_At)) * 1440), 1)
FROM Orders o
JOIN "User" u ON u.User_ID = o.Driver_ID
WHERE o.Placed_At BETWEEN '2026-11-01' AND '2026-12-01'
  AND o.Delivered_At IS NOT NULL
GROUP BY o.Driver_ID
ORDER BY Type, Avg_Total_Min DESC;

CREATE INDEX idx_orders_placed ON Orders(Placed_At);

-- AFTER
EXPLAIN QUERY PLAN
SELECT 'Restaurant' AS Type, r.Name AS Name,
       COUNT(*) AS Delivered_Orders,
       ROUND(AVG((julianday(o.Picked_Up_At) - julianday(o.Placed_At)) * 1440), 1) AS Avg_Stage_Min,
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Placed_At)) * 1440), 1) AS Avg_Total_Min
FROM Orders o
JOIN Restaurant r ON r.Restaurant_ID = o.Restaurant_ID
WHERE o.Placed_At BETWEEN '2026-11-01' AND '2026-12-01'
  AND o.Delivered_At IS NOT NULL
GROUP BY r.Restaurant_ID
UNION ALL
SELECT 'Driver', u.Fname || ' ' || u.Lname,
       COUNT(*),
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Picked_Up_At)) * 1440), 1),
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Placed_At)) * 1440), 1)
FROM Orders o
JOIN "User" u ON u.User_ID = o.Driver_ID
WHERE o.Placed_At BETWEEN '2026-11-01' AND '2026-12-01'
  AND o.Delivered_At IS NOT NULL
GROUP BY o.Driver_ID
ORDER BY Type, Avg_Total_Min DESC;

-- ---------- Indexes 2 and 3 (TESTED, NOT KEPT): Operation 2 naive (Part 2) query ----------
-- The Part 3 rewrite reaches all SEARCH steps with no indexes, so these are dropped at the end.
-- BEFORE
EXPLAIN QUERY PLAN
UPDATE Menu_Item
SET Price = 14.99
WHERE Item_ID = 1
  AND Category_ID IN (
        SELECT mc.Category_ID
        FROM Menu_Category mc
        JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
        WHERE r.Owner_ID = 10
  );

-- Index 2: Menu_Category(Restaurant_ID)
CREATE INDEX idx_category_rest ON Menu_Category(Restaurant_ID);

-- AFTER index 2 (SCAN moves from mc to r)
EXPLAIN QUERY PLAN
UPDATE Menu_Item
SET Price = 14.99
WHERE Item_ID = 1
  AND Category_ID IN (
        SELECT mc.Category_ID
        FROM Menu_Category mc
        JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
        WHERE r.Owner_ID = 10
  );

-- Index 3: Restaurant(Owner_ID)
CREATE INDEX idx_restaurant_owner ON Restaurant(Owner_ID);

-- AFTER index 3 (no scans left)
EXPLAIN QUERY PLAN
UPDATE Menu_Item
SET Price = 14.99
WHERE Item_ID = 1
  AND Category_ID IN (
        SELECT mc.Category_ID
        FROM Menu_Category mc
        JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
        WHERE r.Owner_ID = 10
  );

DROP INDEX idx_category_rest;
DROP INDEX idx_restaurant_owner;
