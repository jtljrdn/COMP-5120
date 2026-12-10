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
