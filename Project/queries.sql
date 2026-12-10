-- Queries for Part 2, 3, 4 of the assignment

-- PART 2: BEFORE OPTIMIZATION -- 

-- 1
EXPLAIN QUERY PLAN
WITH cart(Item_ID, Quantity) AS (VALUES (1, 2), (2, 1))
SELECT
    SUM(mi.Price * c.Quantity)        AS Subtotal,
    SUM(mi.Archived_At IS NOT NULL)   AS Archived_Items,
    SUM(mc.Restaurant_ID <> 1)        AS Wrong_Restaurant_Items,
    p.Code,
    (SELECT COUNT(*) FROM Orders o WHERE o.Promo_Code = p.Code) AS Times_Used,
    p.Max_Uses,
    CASE
      WHEN CURRENT_TIMESTAMP < COALESCE(p.Start_At, CURRENT_TIMESTAMP)
        OR CURRENT_TIMESTAMP > COALESCE(p.End_At,   CURRENT_TIMESTAMP) THEN 0
      WHEN SUM(mi.Price * c.Quantity) < COALESCE(p.Min_Order_Amount, 0) THEN 0
      WHEN p.Max_Uses IS NOT NULL
       AND (SELECT COUNT(*) FROM Orders o WHERE o.Promo_Code = p.Code) >= p.Max_Uses THEN 0
      WHEN p.Scope = 'Platform' THEN 1
      WHEN p.Scope = 'Restaurant' AND EXISTS (
             SELECT 1 FROM Promo_Target_Restaurant ptr
             WHERE ptr.Code = p.Code AND ptr.Restaurant_ID = 1) THEN 1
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
JOIN Promo_Code    p  ON p.Code         = 'FALL10';

--2

EXPLAIN QUERY PLAN
UPDATE Menu_Item
SET Price = 12.99
WHERE Item_ID = 1
  AND Category_ID IN (
        SELECT mc.Category_ID
        FROM Menu_Category mc
        JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
        WHERE r.Owner_ID = 7
  );

EXPLAIN QUERY PLAN
UPDATE Menu_Item
SET Archived_At = CURRENT_TIMESTAMP
WHERE Item_ID = 1
  AND Category_ID IN (
        SELECT mc.Category_ID
        FROM Menu_Category mc
        JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
        WHERE r.Owner_ID = 7
  );

--3

EXPLAIN QUERY PLAN
SELECT 'Restaurant' AS Type, r.Name AS Name,
       COUNT(*) AS Delivered_Orders,
       ROUND(AVG((julianday((SELECT su.Changed_At FROM Status_Update su
                              WHERE su.Order_ID = o.Order_ID AND su.Status = 'Picked Up'))
                - julianday(o.Placed_At)) * 1440), 1) AS Avg_Stage_Min,
       ROUND(AVG((julianday((SELECT su.Changed_At FROM Status_Update su
                              WHERE su.Order_ID = o.Order_ID AND su.Status = 'Delivered'))
                - julianday(o.Placed_At)) * 1440), 1) AS Avg_Total_Min
FROM Orders o
JOIN Restaurant r ON r.Restaurant_ID = o.Restaurant_ID
WHERE o.Placed_At BETWEEN '2026-11-01' AND '2026-12-01'
  AND o.Order_ID IN (SELECT Order_ID FROM Status_Update WHERE Status = 'Delivered')
GROUP BY r.Restaurant_ID

UNION ALL

SELECT 'Driver', u.Fname || ' ' || u.Lname,
       COUNT(*),
       ROUND(AVG((julianday((SELECT su.Changed_At FROM Status_Update su
                              WHERE su.Order_ID = o.Order_ID AND su.Status = 'Delivered'))
                - julianday((SELECT su.Changed_At FROM Status_Update su
                              WHERE su.Order_ID = o.Order_ID AND su.Status = 'Picked Up'))) * 1440), 1),
       ROUND(AVG((julianday((SELECT su.Changed_At FROM Status_Update su
                              WHERE su.Order_ID = o.Order_ID AND su.Status = 'Delivered'))
                - julianday(o.Placed_At)) * 1440), 1)
FROM Orders o	
JOIN "User" u ON u.User_ID = o.Driver_ID
WHERE o.Placed_At BETWEEN '2026-11-01' AND '2026-12-01'
  AND o.Order_ID IN (SELECT Order_ID FROM Status_Update WHERE Status = 'Delivered')
GROUP BY o.Driver_ID
ORDER BY Type, Avg_Total_Min DESC;

-- PART 3: AFTER OPTIMIZATION --

-- 1 

EXPLAIN QUERY PLAN
WITH cart(Item_ID, Quantity) AS (VALUES (1, 2), (2, 1))
SELECT
    SUM(mi.Price * c.Quantity)        AS Subtotal,
    SUM(mi.Archived_At IS NOT NULL)   AS Archived_Items,
    SUM(mc.Restaurant_ID <> 1)        AS Wrong_Restaurant_Items,
    p.Code,
    p.Times_Used,
    p.Max_Uses,
    CASE
      WHEN CURRENT_TIMESTAMP < COALESCE(p.Start_At, CURRENT_TIMESTAMP)
        OR CURRENT_TIMESTAMP > COALESCE(p.End_At,   CURRENT_TIMESTAMP) THEN 0
      WHEN SUM(mi.Price * c.Quantity) < COALESCE(p.Min_Order_Amount, 0) THEN 0
      WHEN p.Max_Uses IS NOT NULL AND p.Times_Used >= p.Max_Uses THEN 0
      WHEN p.Scope = 'Platform' THEN 1
      WHEN p.Scope = 'Restaurant' AND EXISTS (
             SELECT 1 FROM Promo_Target_Restaurant ptr
             WHERE ptr.Code = p.Code AND ptr.Restaurant_ID = 1) THEN 1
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
JOIN Promo_Code    p  ON p.Code         = 'FALL10';

-- 2

EXPLAIN QUERY PLAN
UPDATE Menu_Item
SET Price = 12.99
WHERE Item_ID = 1
  AND (SELECT r.Owner_ID
       FROM Menu_Category mc
       JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
       WHERE mc.Category_ID = Menu_Item.Category_ID) = 7;

EXPLAIN QUERY PLAN
UPDATE Menu_Item
SET Archived_At = CURRENT_TIMESTAMP
WHERE Item_ID = 1
  AND (SELECT r.Owner_ID
       FROM Menu_Category mc
       JOIN Restaurant r ON r.Restaurant_ID = mc.Restaurant_ID
       WHERE mc.Category_ID = Menu_Item.Category_ID) = 7;
	  
-- 3 

EXPLAIN QUERY PLAN
SELECT 'Restaurant' AS Type, r.Name AS Name,
       COUNT(*) AS Delivered_Orders,
       ROUND(AVG((julianday(o.Picked_Up_At) - julianday(o.Placed_At)) * 1440), 1)    AS Avg_Stage_Min,
       ROUND(AVG((julianday(o.Delivered_At) - julianday(o.Placed_At)) * 1440), 1)    AS Avg_Total_Min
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

-- PART 4: INDEXING --
DROP INDEX IF EXISTS idx_orders_placed;
DROP INDEX IF EXISTS idx_restaurant_owner;
DROP INDEX IF EXISTS idx_category_rest;

-- 1: Orders(Placed_At) for Operation 3

-- BEFORE INDEXING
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

-- AFTER INDEXING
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

-- 2 and 3: Operation 2 naive (Part 2) query

-- BEFORE INDEXING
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
