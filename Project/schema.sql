-- COMP-5120 Food Delivery Platform

PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS "User" (
    User_ID        INTEGER PRIMARY KEY,
    Fname          TEXT NOT NULL,
    Lname          TEXT NOT NULL,
    Email          TEXT NOT NULL UNIQUE,
    Phone          TEXT UNIQUE,
    Password_Hash  TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS Customer (
    User_ID  INTEGER PRIMARY KEY
             REFERENCES "User"(User_ID) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Driver (
    User_ID         INTEGER PRIMARY KEY
                    REFERENCES "User"(User_ID) ON DELETE CASCADE,
    License_Number  TEXT NOT NULL UNIQUE,
    Availability    TEXT,
    Vehicle_Make    TEXT,
    Vehicle_Model   TEXT,
    Vehicle_Year    INTEGER
);

-- Change log: Owner and Admin added as User subtypes (motivated by A3 roles)
CREATE TABLE IF NOT EXISTS Owner (
    User_ID  INTEGER PRIMARY KEY
             REFERENCES "User"(User_ID) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Admin (
    User_ID  INTEGER PRIMARY KEY
             REFERENCES "User"(User_ID) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Address (
    Address_ID    INTEGER PRIMARY KEY,
    Customer_ID   INTEGER NOT NULL REFERENCES Customer(User_ID),
    Type          TEXT,
    Street1       TEXT NOT NULL,
    Street2       TEXT,
    City          TEXT NOT NULL,
    State         TEXT NOT NULL,
    Zip           TEXT NOT NULL,
    Instructions  TEXT
);

CREATE TABLE IF NOT EXISTS Restaurant (
    Restaurant_ID  INTEGER PRIMARY KEY,
    Owner_ID       INTEGER NOT NULL REFERENCES Owner(User_ID),  -- change log: owner link
    Name           TEXT NOT NULL,
    Phone          TEXT,
    Street1        TEXT NOT NULL,
    Street2        TEXT,
    City           TEXT NOT NULL,
    State          TEXT NOT NULL,
    Zip            TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS Menu_Category (
    Category_ID    INTEGER PRIMARY KEY,
    Restaurant_ID  INTEGER NOT NULL REFERENCES Restaurant(Restaurant_ID),
    Name           TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS Menu_Item (
    Item_ID      INTEGER PRIMARY KEY,
    Category_ID  INTEGER NOT NULL REFERENCES Menu_Category(Category_ID),
    Name         TEXT NOT NULL,
    Description  TEXT,
    Price        DECIMAL(10,2) NOT NULL CHECK (Price >= 0),
    Archived_At  TIMESTAMP                      -- NULL = active (soft delete)
);

CREATE TABLE IF NOT EXISTS Promo_Code (
    Code              TEXT PRIMARY KEY,
    Type              TEXT NOT NULL,             -- e.g. 'Percent' / 'Fixed'
    Value             DECIMAL(10,2) NOT NULL,
    Scope             TEXT NOT NULL,             -- e.g. 'Platform' / 'Restaurant' / 'Category'
    Min_Order_Amount  DECIMAL(10,2),
    Max_Uses          INTEGER,
    Start_At          TIMESTAMP,
    End_At            TIMESTAMP,
    Times_Used        INTEGER NOT NULL DEFAULT 0  -- change log (A4): kept by trg_promo_times_used
);

-- "Orders" because ORDER is a reserved word
CREATE TABLE IF NOT EXISTS Orders (
    Order_ID         INTEGER PRIMARY KEY,
    Customer_ID      INTEGER NOT NULL REFERENCES Customer(User_ID),
    Restaurant_ID    INTEGER NOT NULL REFERENCES Restaurant(Restaurant_ID),
    Driver_ID        INTEGER REFERENCES Driver(User_ID),          -- nullable
    Address_ID       INTEGER NOT NULL REFERENCES Address(Address_ID),
    Promo_Code       TEXT REFERENCES Promo_Code(Code),            -- nullable
    Placed_At        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Subtotal         DECIMAL(10,2) NOT NULL,
    Tax              DECIMAL(10,2) NOT NULL DEFAULT 0,
    Delivery_Fee     DECIMAL(10,2) NOT NULL DEFAULT 0,
    Tip              DECIMAL(10,2) NOT NULL DEFAULT 0,
    Discount_Amount  DECIMAL(10,2) NOT NULL DEFAULT 0,
    Picked_Up_At     TIMESTAMP,                 -- change log (A4): kept by trg_order_milestones
    Delivered_At     TIMESTAMP                  -- change log (A4): kept by trg_order_milestones
);

CREATE TABLE IF NOT EXISTS Order_Item (
    Order_ID    INTEGER NOT NULL REFERENCES Orders(Order_ID) ON DELETE CASCADE,
    Item_ID     INTEGER NOT NULL REFERENCES Menu_Item(Item_ID),
    Quantity    INTEGER NOT NULL CHECK (Quantity > 0),
    Unit_Price  DECIMAL(10,2) NOT NULL,          -- price at time of order
    PRIMARY KEY (Order_ID, Item_ID)
);

CREATE TABLE IF NOT EXISTS Status_Update (
    Order_ID    INTEGER NOT NULL REFERENCES Orders(Order_ID) ON DELETE CASCADE,
    Changed_At  TIMESTAMP NOT NULL,
    Status      TEXT NOT NULL,
    PRIMARY KEY (Order_ID, Changed_At)
);

CREATE TABLE IF NOT EXISTS Location_Ping (
    Order_ID     INTEGER NOT NULL REFERENCES Orders(Order_ID) ON DELETE CASCADE,
    Recorded_At  TIMESTAMP NOT NULL,
    Lat          DECIMAL(9,6) NOT NULL,
    Long         DECIMAL(9,6) NOT NULL,
    PRIMARY KEY (Order_ID, Recorded_At)
);

CREATE TABLE IF NOT EXISTS Review (
    Review_ID    INTEGER PRIMARY KEY,
    Order_ID     INTEGER NOT NULL UNIQUE REFERENCES Orders(Order_ID),
    Customer_ID  INTEGER NOT NULL REFERENCES Customer(User_ID),
    Rating       INTEGER NOT NULL CHECK (Rating BETWEEN 1 AND 5),
    Comment      TEXT,
    Created_At   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS Promo_Target_Restaurant (
    Code           TEXT NOT NULL REFERENCES Promo_Code(Code) ON DELETE CASCADE,
    Restaurant_ID  INTEGER NOT NULL REFERENCES Restaurant(Restaurant_ID),
    PRIMARY KEY (Code, Restaurant_ID)
);

CREATE TABLE IF NOT EXISTS Promo_Target_Category (
    Code         TEXT NOT NULL REFERENCES Promo_Code(Code) ON DELETE CASCADE,
    Category_ID  INTEGER NOT NULL REFERENCES Menu_Category(Category_ID),
    PRIMARY KEY (Code, Category_ID)
);

CREATE TABLE IF NOT EXISTS Driver_Assignment_Log (
    Log_ID        INTEGER PRIMARY KEY,
    Order_ID      INT NOT NULL REFERENCES Orders(Order_ID),
    Old_Driver_ID INT REFERENCES Driver(User_ID),   -- NULL = first assignment
    New_Driver_ID INT REFERENCES Driver(User_ID),   -- NULL = driver removed
    Event         TEXT NOT NULL,                    -- 'Assigned' | 'Reassigned' | 'Unassigned'
    Changed_At    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS Menu_Item_Log (
    Log_ID     INTEGER PRIMARY KEY,
    Item_ID    INT NOT NULL REFERENCES Menu_Item(Item_ID),
    Event      TEXT NOT NULL,                       -- 'Price Change' | 'Archived' | 'Restored'
    Old_Price  DECIMAL(10,2),
    New_Price  DECIMAL(10,2),
    Changed_At TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- A3: Views (one per user type)
-- ============================================================

-- View 1: Customer Live Order Tracking

CREATE VIEW IF NOT EXISTS Customer_Live_Tracking AS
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

CREATE VIEW IF NOT EXISTS Restaurant_Weekly_Sales AS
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

CREATE VIEW IF NOT EXISTS Admin_Driver_Performance AS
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

-- ============================================================
-- A3: Triggers
-- ============================================================

-- Trigger 1: Driver must be available to be assigned

CREATE TRIGGER IF NOT EXISTS trg_assign_driver_must_be_available
BEFORE UPDATE OF Driver_ID ON Orders
WHEN NEW.Driver_ID IS NOT NULL
 AND (OLD.Driver_ID IS NULL OR OLD.Driver_ID <> NEW.Driver_ID)
BEGIN
    SELECT RAISE(ABORT, 'Driver is not available for a new order')
    WHERE (SELECT Availability FROM Driver WHERE User_ID = NEW.Driver_ID)
          IS NOT 'Available';
END;

-- Trigger 2:  Free up driver after delivery is completed or cancelled

CREATE TRIGGER IF NOT EXISTS trg_order_finished_free_driver
AFTER INSERT ON Status_Update
WHEN NEW.Status IN ('Delivered', 'Cancelled')
BEGIN
    UPDATE Driver
    SET Availability = 'Available'
    WHERE User_ID = (SELECT Driver_ID FROM Orders WHERE Order_ID = NEW.Order_ID)
      AND Availability = 'On Delivery';
END;

-- Trigger 3:  Check if promo code is valid when order is inserted

CREATE TRIGGER IF NOT EXISTS trg_promo_valid_on_insert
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

CREATE TRIGGER IF NOT EXISTS trg_log_menu_price_change
AFTER UPDATE OF Price ON Menu_Item
WHEN OLD.Price IS NOT NEW.Price
BEGIN
    INSERT INTO Menu_Item_Log (Item_ID, Event, Old_Price, New_Price)
    VALUES (NEW.Item_ID, 'Price Change', OLD.Price, NEW.Price);
END;

-- Change log (A4 Part 3): keep Promo_Code.Times_Used current so promo
-- validation doesn't have to count every row in Orders.
CREATE TRIGGER IF NOT EXISTS trg_promo_times_used
AFTER INSERT ON Orders
WHEN NEW.Promo_Code IS NOT NULL
BEGIN
    UPDATE Promo_Code SET Times_Used = Times_Used + 1 WHERE Code = NEW.Promo_Code;
END;

-- Change log (A4 Part 3): copy pickup/delivery timestamps onto Orders so the
-- delivery performance report doesn't have to search Status_Update per order.
CREATE TRIGGER IF NOT EXISTS trg_order_milestones
AFTER INSERT ON Status_Update
WHEN NEW.Status IN ('Picked Up', 'Delivered')
BEGIN
    UPDATE Orders
    SET Picked_Up_At = CASE WHEN NEW.Status = 'Picked Up' THEN NEW.Changed_At ELSE Picked_Up_At END,
        Delivered_At = CASE WHEN NEW.Status = 'Delivered' THEN NEW.Changed_At ELSE Delivered_At END
    WHERE Order_ID = NEW.Order_ID;
END;

CREATE INDEX IF NOT EXISTS idx_orders_placed ON Orders(Placed_At);
