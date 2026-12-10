-- Views --

-- View 1: Customer Live Order Tracking

DROP VIEW IF EXISTS Customer_Live_Tracking;
CREATE VIEW Customer_Live_Tracking AS
SELECT
    o.Order_ID,
    o.Customer_ID,
    r.Name         AS Restaurant_Name,
    su.Status      AS Current_Status,
    su.Changed_At  AS Status_Updated_At,
    u.Fname        AS Driver_First_Name,
    d.Vehicle_Make,
    d.Vehicle_Model,
    lp.Lat,
    lp.Long,
    lp.Recorded_At AS Location_Updated_At
FROM Orders o
JOIN Restaurant r
  ON r.Restaurant_ID = o.Restaurant_ID
JOIN Status_Update su
  ON su.Order_ID = o.Order_ID
 AND su.Changed_At = (SELECT MAX(s2.Changed_At)
                        FROM Status_Update s2
                       WHERE s2.Order_ID = o.Order_ID)
LEFT JOIN Driver d
  ON d.User_ID = o.Driver_ID
LEFT JOIN "User" u
  ON u.User_ID = d.User_ID
LEFT JOIN Location_Ping lp
  ON lp.Order_ID = o.Order_ID
 AND lp.Recorded_At = (SELECT MAX(p2.Recorded_At)
                         FROM Location_Ping p2
                        WHERE p2.Order_ID = o.Order_ID)
WHERE su.Status NOT IN ('Delivered', 'Cancelled');

-- View 2: Weekly Sales Report 

DROP VIEW IF EXISTS Restaurant_Weekly_Sales;
CREATE VIEW Restaurant_Weekly_Sales AS
SELECT
    o.Restaurant_ID,
    r.Name                                           AS Restaurant_Name,
    date(o.Placed_At, 'weekday 0', '-6 days')        AS Week_Start,
    COUNT(*)                                         AS Orders_Completed,
    SUM(ic.Items)                                    AS Items_Sold,
    ROUND(SUM(o.Subtotal), 2)                        AS Gross_Sales,
    ROUND(SUM(COALESCE(o.Discount_Amount, 0)), 2)    AS Discounts,
    ROUND(SUM(o.Subtotal - COALESCE(o.Discount_Amount, 0)), 2) AS Net_Sales,
    ROUND(AVG(o.Subtotal), 2)                        AS Avg_Order_Value,
    COUNT(rv.Review_ID)                              AS Review_Count,
    ROUND(AVG(rv.Rating), 2)                         AS Avg_Rating
FROM Orders o
JOIN Restaurant r
  ON r.Restaurant_ID = o.Restaurant_ID
JOIN Status_Update su
  ON su.Order_ID = o.Order_ID
 AND su.Changed_At = (SELECT MAX(s2.Changed_At)
                        FROM Status_Update s2
                       WHERE s2.Order_ID = o.Order_ID)
 AND su.Status = 'Delivered'
JOIN (SELECT Order_ID, SUM(Quantity) AS Items
        FROM Order_Item
       GROUP BY Order_ID) ic
  ON ic.Order_ID = o.Order_ID
LEFT JOIN Review rv
  ON rv.Order_ID = o.Order_ID
GROUP BY o.Restaurant_ID, r.Name, date(o.Placed_At, 'weekday 0', '-6 days');

-- View 3: Driver Performance

DROP VIEW IF EXISTS Admin_Driver_Performance;
CREATE VIEW Admin_Driver_Performance AS
WITH Driver_Orders AS (
    SELECT
        o.Order_ID,
        o.Driver_ID,
        o.Tip,
        (SELECT su.Status
           FROM Status_Update su
          WHERE su.Order_ID = o.Order_ID
          ORDER BY su.Changed_At DESC
          LIMIT 1)                                   AS Current_Status,
        (SELECT MIN(su.Changed_At)
           FROM Status_Update su
          WHERE su.Order_ID = o.Order_ID
            AND su.Status = 'Picked Up')             AS Picked_Up_At,
        (SELECT MIN(su.Changed_At)
           FROM Status_Update su
          WHERE su.Order_ID = o.Order_ID
            AND su.Status = 'Delivered')             AS Delivered_At
    FROM Orders o
    WHERE o.Driver_ID IS NOT NULL
)
SELECT
    d.User_ID AS Driver_ID,
    u.Fname || ' ' || u.Lname AS Driver_Name,
    u.Email,
    u.Phone,
    d.License_Number,
    d.Availability,
    d.Vehicle_Make || ' ' || d.Vehicle_Model AS Vehicle,
    COUNT(dor.Order_ID) AS Orders_Assigned,
    SUM(CASE WHEN dor.Current_Status = 'Delivered' THEN 1 ELSE 0 END) AS Orders_Delivered,
    SUM(CASE WHEN dor.Current_Status = 'Cancelled' THEN 1 ELSE 0 END) AS Orders_Cancelled,
    ROUND(AVG((julianday(dor.Delivered_At) - julianday(dor.Picked_Up_At)) * 1440), 1) AS Avg_Delivery_Minutes,
    COUNT(rv.Review_ID) AS Review_Count,
    ROUND(AVG(rv.Rating), 2) AS Avg_Rating,
    ROUND(SUM(CASE WHEN dor.Current_Status = 'Delivered' THEN dor.Tip ELSE 0 END), 2) AS Total_Tips,
    MAX(dor.Delivered_At) AS Last_Delivery_At
FROM Driver d
JOIN "User" u ON u.User_ID = d.User_ID
LEFT JOIN Driver_Orders dor ON dor.Driver_ID = d.User_ID
LEFT JOIN Review rv ON rv.Order_ID = dor.Order_ID
GROUP BY d.User_ID, u.Fname, u.Lname, u.Email, u.Phone, d.License_Number, d.Availability, d.Vehicle_Make, d.Vehicle_Model;


-- Triggers --

-- Trigger 1: Driver must be available to be assigned

CREATE TRIGGER trg_assign_driver_must_be_available
BEFORE UPDATE OF Driver_ID ON Orders
WHEN NEW.Driver_ID IS NOT NULL
 AND (OLD.Driver_ID IS NULL OR OLD.Driver_ID <> NEW.Driver_ID)
BEGIN
    SELECT RAISE(ABORT, 'Driver is not available for a new order')
    WHERE (SELECT Availability FROM Driver WHERE User_ID = NEW.Driver_ID)
          IS NOT 'Available';
END;

-- Trigger 2:  Free up driver after delivery is completed or cancelled

CREATE TRIGGER trg_order_finished_free_driver
AFTER INSERT ON Status_Update
WHEN NEW.Status IN ('Delivered', 'Cancelled')
BEGIN
    UPDATE Driver
    SET Availability = 'Available'
    WHERE User_ID = (SELECT Driver_ID FROM Orders WHERE Order_ID = NEW.Order_ID)
      AND Availability = 'On Delivery';
END;

-- Trigger 3:  Check if promo code is valid when order is inserted

CREATE TRIGGER trg_promo_valid_on_insert
BEFORE INSERT ON Orders
WHEN NEW.Promo_Code IS NOT NULL
BEGIN
    SELECT RAISE(ABORT, 'Promo code does not exist')
    WHERE NOT EXISTS (SELECT 1 FROM Promo_Code WHERE Code = NEW.Promo_Code);

    SELECT RAISE(ABORT, 'Promo code is not active at the time of this order')
    FROM Promo_Code p
    WHERE p.Code = NEW.Promo_Code
      AND (datetime(COALESCE(NEW.Placed_At, CURRENT_TIMESTAMP)) < datetime(p.Start_At)
        OR datetime(COALESCE(NEW.Placed_At, CURRENT_TIMESTAMP)) > datetime(p.End_At));

    SELECT RAISE(ABORT, 'Order subtotal is below the promo minimum')
    FROM Promo_Code p
    WHERE p.Code = NEW.Promo_Code
      AND p.Min_Order_Amount IS NOT NULL
      AND NEW.Subtotal < p.Min_Order_Amount;

    SELECT RAISE(ABORT, 'Promo code has reached its maximum uses')
    FROM Promo_Code p
    WHERE p.Code = NEW.Promo_Code
      AND p.Max_Uses IS NOT NULL
      AND (SELECT COUNT(*) FROM Orders WHERE Promo_Code = NEW.Promo_Code) >= p.Max_Uses;
END;

-- Trigger 4: Log menu item price changes

CREATE TRIGGER trg_log_menu_price_change
AFTER UPDATE OF Price ON Menu_Item
WHEN OLD.Price IS NOT NEW.Price
BEGIN
    INSERT INTO Menu_Item_Log (Item_ID, Event, Old_Price, New_Price)
    VALUES (NEW.Item_ID, 'Price Change', OLD.Price, NEW.Price);
END;