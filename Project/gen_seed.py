"""Generate realistic mock data for the food delivery DB -> seed.sql (SQLite INSERTs).
Deterministic (fixed random seed). "Now" = 2026-11-18 13:50 (Auburn, AL)."""
import random, math
from datetime import datetime, timedelta, date

random.seed(5120)
NOW = datetime(2026, 11, 18, 13, 50, 0)
START = date(2026, 8, 24)            # roughly start of fall semester
TAX_RATE = 0.09
fmt = lambda d: d.strftime('%Y-%m-%d %H:%M:%S')
money = lambda x: round(x + 1e-9, 2)

out = []
def q(v):
    if v is None: return 'NULL'
    if isinstance(v, (int, float)): return repr(v) if isinstance(v, int) else f'{v:.2f}' if abs(v - round(v, 2)) < 1e-9 else repr(v)
    return "'" + str(v).replace("'", "''") + "'"
def ins(table, cols, rows):
    if not rows: return
    out.append(f'\n-- {table} ({len(rows)} rows)')
    for i in range(0, len(rows), 200):
        chunk = rows[i:i+200]
        out.append(f'INSERT INTO {table} ({", ".join(cols)}) VALUES\n' +
                   ',\n'.join('  (' + ', '.join(q(v) for v in r) + ')' for r in chunk) + ';')

# ---------------------------------------------------------------- people
FIRST = ['James','Mary','John','Patricia','Robert','Jennifer','Michael','Linda','William','Elizabeth','David','Barbara',
 'Richard','Susan','Joseph','Jessica','Thomas','Sarah','Charles','Karen','Christopher','Lisa','Daniel','Nancy','Matthew',
 'Betty','Anthony','Margaret','Mark','Sandra','Donald','Ashley','Steven','Kimberly','Paul','Emily','Andrew','Donna','Joshua',
 'Michelle','Kenneth','Carol','Kevin','Amanda','Brian','Dorothy','George','Melissa','Timothy','Deborah','Ethan','Hannah',
 'Tyler','Madison','Caleb','Olivia','Logan','Abigail','Mason','Chloe','Jalen','Aaliyah','Bryce','Kennedy','Carter','Avery',
 'Wesley','Mia','Grant','Lauren','Darius','Priya','Wei','Sofia','Diego','Mei','Arjun','Fatima','Omar','Nadia']
LAST = ['Smith','Johnson','Williams','Brown','Jones','Garcia','Miller','Davis','Rodriguez','Martinez','Hernandez','Lopez',
 'Gonzalez','Wilson','Anderson','Thomas','Taylor','Moore','Jackson','Martin','Lee','Perez','Thompson','White','Harris',
 'Sanchez','Clark','Ramirez','Lewis','Robinson','Walker','Young','Allen','King','Wright','Scott','Torres','Nguyen','Hill',
 'Flores','Green','Adams','Nelson','Baker','Hall','Rivera','Campbell','Mitchell','Carter','Roberts','Patel','Chen','Shah',
 'Kim','Banks','Pruitt','Holloway','Whitfield','Dawson','McAllister']
users, used_emails, used_phones = [], set(), set()
def hash_pw():
    a = './ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
    return '$2b$12$' + ''.join(random.choice(a) for _ in range(53))
def new_user(domain_pool=('gmail.com','yahoo.com','outlook.com','icloud.com','auburn.edu')):
    while True:
        f, l = random.choice(FIRST), random.choice(LAST)
        e = f'{f.lower()}.{l.lower()}{random.choice(["", str(random.randint(1,99))])}@{random.choice(domain_pool)}'
        if e not in used_emails: break
    while True:
        p = f'334-{random.randint(200,999)}-{random.randint(0,9999):04d}'
        if p not in used_phones: break
    used_emails.add(e); used_phones.add(p)
    uid = len(users) + 1
    users.append((uid, f, l, e, p, hash_pw()))
    return uid

admins    = [new_user(('r2rdelivery.com',)) for _ in range(3)]
owners    = [new_user() for _ in range(12)]
drivers   = [new_user() for _ in range(18)]
customers = [new_user() for _ in range(75)]
customers.append(owners[0])          # one owner also orders as a customer (realistic overlap)

# ---------------------------------------------------------------- addresses
STREETS = ['W Magnolia Ave','E Glenn Ave','S College St','N Donahue Dr','Shug Jordan Pkwy','Dean Rd','Opelika Rd',
 'E University Dr','Moores Mill Rd','Cox Rd','N Gay St','Wire Rd','S Gay St','Samford Ave','Annalue Dr','Bent Creek Rd',
 'Sanders St','Hemlock Dr','Woodfield Dr','Lakeview Dr','Frederick Rd','Pepperell Pkwy','2nd Ave','Waverly Pkwy']
CITIES = [('Auburn','36830'),('Auburn','36830'),('Auburn','36832'),('Auburn','36849'),('Opelika','36801'),('Opelika','36804')]
APT = ['Apt 1A','Apt 204','Apt 3C','Unit 12','Apt 410','Unit B','Apt 2215','#7']
INSTR = [None,None,None,'Leave at door','Gate code 4512','Call when outside','Back entrance, blue door',
 'Hand to me please','Leave with front desk','Building C, 2nd floor','Dog in yard, knock loudly','Do not ring doorbell, baby sleeping']
addresses = []          # (id, cust, type, s1, s2, city, state, zip, instr)
addr_by_cust = {}
for c in customers:
    n = random.choices([1,2,3],[55,35,10])[0]
    types = ['Home','Work','Other'][:n] if n > 1 else [random.choice(['Home','Home','Apartment'])]
    for t in types:
        city, z = random.choice(CITIES)
        aid = len(addresses) + 1
        addresses.append((aid, c, t, f'{random.randint(100,2999)} {random.choice(STREETS)}',
                          random.choice(APT) if random.random() < .45 else None, city, 'AL', z, random.choice(INSTR)))
        addr_by_cust.setdefault(c, []).append(aid)
# fake coordinates for each address (for location pings)
AUB = (32.6099, -85.4808)
addr_xy = {a[0]: (AUB[0] + random.uniform(-.045, .045), AUB[1] + random.uniform(-.06, .06)) for a in addresses}

# ---------------------------------------------------------------- restaurants & menus
# name, cuisine, {category: [(item, desc, price)]}
R = [
 ('Plainsman Pit BBQ', {
   'Plates': [('Pulled Pork Plate','Hickory-smoked pork, two sides, Texas toast',14.49),('Brisket Plate','Sliced brisket, two sides',17.99),
              ('Half Chicken Plate','Smoked half chicken, white sauce',13.99),('Rib Plate (Half Rack)','St. Louis ribs, two sides',19.49)],
   'Sandwiches': [('Pulled Pork Sandwich','On a brioche bun with slaw',9.49),('Brisket Sandwich','Chopped brisket, pickles, onions',11.99),('Smoked Turkey Club','Turkey, bacon, lettuce, tomato',10.49)],
   'Sides': [('Mac & Cheese','',3.99),('Baked Beans','',3.49),('Collard Greens','',3.49),('Banana Pudding','',4.29)]}),
 ('Toomer Street Tacos', {
   'Tacos': [('Al Pastor Taco','Marinated pork, pineapple, cilantro',3.79),('Carne Asada Taco','Grilled steak, onion, cilantro',4.29),
             ('Baja Fish Taco','Beer-battered cod, cabbage, chipotle crema',4.49),('Veggie Taco','Roasted poblano, black beans, cotija',3.49)],
   'Burritos & Bowls': [('Carne Asada Burrito','Rice, beans, pico, cheese',11.99),('Chicken Bowl','Cilantro rice, black beans, corn salsa',10.99),('Veggie Bowl','Fajita veggies, guac',9.99)],
   'Sides': [('Chips & Queso','',5.49),('Chips & Guacamole','',6.49),('Elote','Street corn',3.99)]}),
 ('Glenn Ave Pizza Co.', {
   'Pizzas': [('Large Pepperoni','16-inch, hand-tossed',17.99),('Large Supreme','Pepperoni, sausage, peppers, onions, olives',21.99),
              ('Medium Margherita','Fresh mozzarella, basil',14.99),('Large BBQ Chicken','BBQ sauce, chicken, red onion',20.49),('Medium Cheese','12-inch',11.99)],
   'Wings': [('10 Wings','Buffalo, BBQ, or lemon pepper',13.99),('20 Wings','Two flavors',25.99)],
   'Sides & Drinks': [('Garlic Knots (6)','',5.99),('Caesar Salad','',7.99),('2-Liter Coke','',3.49)]}),
 ('Magnolia Kitchen', {
   'Entrees': [('Fried Chicken & Waffles','Maple butter, hot honey',15.99),('Shrimp & Grits','Andouille, cheddar grits',17.49),
               ('Country Fried Steak','Pepper gravy, mashed potatoes',15.49),('Blackened Catfish','Dirty rice, slaw',16.49)],
   'Salads': [('Cobb Salad','Chicken, bacon, egg, avocado',12.99),('Southern Wedge','Iceberg, bacon, blue cheese',10.49)],
   'Desserts': [('Peach Cobbler','',6.99),('Pecan Pie Slice','',5.99)]}),
 ('Eagle Wok', {
   'Entrees': [('General Tso Chicken','With white rice',12.49),('Beef & Broccoli','With white rice',13.49),('Sesame Chicken','With fried rice',12.99),
               ('Kung Pao Shrimp','Peanuts, chilies',14.49),('Mapo Tofu','Spicy, Sichuan pepper',11.49)],
   'Noodles & Rice': [('Chicken Lo Mein','',10.99),('Pork Fried Rice','',9.99),('Dan Dan Noodles','',11.99)],
   'Appetizers': [('Egg Rolls (2)','',3.99),('Crab Rangoon (6)','',6.49),('Pork Dumplings (8)','Pan-fried',7.99)]}),
 ('Samford Sushi Bar', {
   'Rolls': [('California Roll','Crab, avocado, cucumber',7.99),('Spicy Tuna Roll','',9.49),('Dragon Roll','Eel, avocado, tempura shrimp',14.99),
             ('Rainbow Roll','Assorted fish over California roll',15.49),('Auburn Roll','Tempura shrimp, cream cheese, spicy mayo',13.99)],
   'Nigiri & Sashimi': [('Salmon Nigiri (2pc)','',6.99),('Tuna Sashimi (5pc)','',12.99)],
   'Starters': [('Edamame','Sea salt',4.99),('Miso Soup','',3.49),('Seaweed Salad','',5.49)]}),
 ('College St Burger Joint', {
   'Burgers': [('Classic Smashburger','Double patty, American, pickles, sauce',10.99),('Bacon Cheddar Burger','',12.49),
               ('Mushroom Swiss Burger','',12.29),('Black Bean Burger','Vegetarian',10.49)],
   'Chicken': [('Crispy Chicken Sandwich','Pickles, mayo',10.49),('Chicken Tenders (4)','With choice of sauce',9.99)],
   'Sides & Shakes': [('Fries','',3.49),('Onion Rings','',4.29),('Chocolate Shake','',5.49),('Strawberry Shake','',5.49)]}),
 ('Little Athens Grill', {
   'Plates': [('Chicken Gyro Plate','Rice, salad, pita, tzatziki',13.49),('Lamb Gyro Plate','',14.99),('Falafel Plate','',12.49),('Chicken Souvlaki Plate','',14.49)],
   'Wraps': [('Chicken Gyro Wrap','',9.49),('Lamb Gyro Wrap','',10.49),('Falafel Wrap','',8.99)],
   'Sides': [('Hummus & Pita','',5.99),('Greek Fries','Feta, oregano',4.99),('Baklava','',3.99)]}),
 ('Morning Bell Cafe', {
   'Breakfast': [('Breakfast Burrito','Eggs, sausage, potatoes, cheese',8.99),('Avocado Toast','Sourdough, chili flakes, egg',9.49),
                 ('Biscuit & Gravy','',6.99),('Pancake Stack','Three buttermilk pancakes',8.49)],
   'Coffee': [('Latte (16oz)','',4.79),('Cold Brew (16oz)','',4.29),('Chai Latte (16oz)','',4.99)],
   'Pastries': [('Blueberry Muffin','',3.29),('Cinnamon Roll','',4.29)]}),
 ('Spice Route Indian Kitchen', {
   'Curries': [('Chicken Tikka Masala','With basmati rice',15.99),('Butter Chicken','With basmati rice',15.99),('Lamb Rogan Josh','',17.99),
               ('Chana Masala','Chickpeas, vegan',12.99),('Palak Paneer','',13.99)],
   'Tandoor': [('Tandoori Chicken (Half)','',14.99),('Garlic Naan','',3.49),('Plain Naan','',2.99)],
   'Starters': [('Vegetable Samosas (2)','',5.99),('Mango Lassi','',4.49)]}),
 ('The Corner Deli', {
   'Sandwiches': [('Turkey & Swiss','On sourdough',9.99),('Italian Sub','Salami, ham, capicola, provolone',11.49),
                  ('Reuben','Corned beef, sauerkraut, Swiss',12.49),('Chicken Salad Croissant','',9.49)],
   'Soups & Salads': [('Tomato Basil Soup (Bowl)','',5.99),('Chef Salad','',10.99)],
   'Sides': [('Kettle Chips','',1.99),('Pickle Spear','',0.99),('Chocolate Chip Cookie','',2.49)]}),
 ('Poke Haven', {
   'Bowls': [('Classic Ahi Bowl','Ahi tuna, shoyu, sushi rice',14.49),('Salmon Bowl','Salmon, ponzu, avocado',14.49),
             ('Spicy Tuna Bowl','',14.99),('Tofu Bowl','Vegan',11.99)],
   'Add-ons': [('Extra Protein','',4.00),('Avocado','',2.00)],
   'Drinks': [('Hawaiian Sun Juice','',2.99),('Thai Tea','',4.49)]}),
 ('Wire Road Wings', {
   'Wings': [('6 Wings','',8.49),('12 Wings','',15.99),('24 Wings','Up to 3 flavors',29.99),('10 Boneless Wings','',11.49)],
   'Combos': [('Wing Combo','8 wings, fries, drink',13.99),('Tender Combo','4 tenders, fries, drink',12.99)],
   'Sides': [('Seasoned Fries','',3.49),('Fried Pickles','',5.49),('Celery & Ranch','',1.99)]}),
 ('Verde Vegan Co.', {
   'Mains': [('Buffalo Cauliflower Wrap','',11.49),('Jackfruit BBQ Sandwich','',11.99),('Mediterranean Grain Bowl','Quinoa, falafel, tahini',12.99),('Vegan Mac','Cashew cheese',10.49)],
   'Smoothies': [('Green Machine','Spinach, kale, banana, mango',7.49),('Berry Blast','',7.49)],
   'Sweets': [('Vegan Brownie','',3.99)]}),
 ('Opelika Fish Camp', {
   'Baskets': [('Catfish Basket','Hushpuppies, fries, slaw',14.99),('Shrimp Basket','',15.99),('Oyster Basket','',17.49),('Chicken Fingers Basket','',11.99)],
   'Platters': [('Seafood Platter','Catfish, shrimp, oysters',23.99)],
   'Sides': [('Hushpuppies (6)','',3.49),('Cheese Grits','',3.49),('Fried Okra','',3.99)]}),
]
REST_ST = ['E Magnolia Ave','N College St','E Glenn Ave','S Gay St','Opelika Rd','Dean Rd','E University Dr','Wire Rd',
           'S College St','Samford Ave','N Railroad Ave','Shug Jordan Pkwy','Moores Mill Rd','N Dean Rd','Pepperell Pkwy']
restaurants, categories, items = [], [], []
rest_owner = [owners[i % len(owners)] for i in range(len(R))]   # owners 1-3 own two restaurants
random.shuffle(rest_owner)
rest_xy, items_by_rest, cat_of_item, item_info = {}, {}, {}, {}
# popularity weight per restaurant
rest_pop = {}
for ri, (name, menu) in enumerate(R, 1):
    city, z = ('Opelika', '36801') if 'Opelika' in name or ri in (5,) else ('Auburn', '36830')
    restaurants.append((ri, rest_owner[ri-1], name, f'334-{random.randint(200,999)}-{random.randint(0,9999):04d}',
                        f'{random.randint(100,1999)} {REST_ST[ri-1]}', random.choice([None,None,'Suite 100','Suite B']), city, 'AL', z))
    rest_xy[ri] = (AUB[0] + random.uniform(-.02,.02), AUB[1] + random.uniform(-.03,.03))
    rest_pop[ri] = random.uniform(.5, 2.0)
    for cname, its in menu.items():
        cid = len(categories) + 1
        categories.append((cid, ri, cname))
        for (iname, desc, price) in its:
            iid = len(items) + 1
            items.append([iid, cid, iname, desc or None, price, None])
            items_by_rest.setdefault(ri, []).append(iid)
            cat_of_item[iid] = cid
            item_info[iid] = {'price': price, 'pop': random.uniform(.3, 3), 'rest': ri}

rest_pop[2] = 2.2   # Toomer Street Tacos is a campus favorite
# Menu changes over time: a few items archived (soft delete), a few added late, a few repriced.
archive_at = {}
for iid in random.sample(range(1, len(items)+1), 7):
    archive_at[iid] = datetime(2026, random.choice([9,10]), random.randint(1,28), random.randint(9,11), random.randint(0,59))
    items[iid-1][5] = fmt(archive_at[iid])
added_at = {}
for ri in random.sample(list(items_by_rest), 4):          # seasonal items added mid-semester
    cid = next(c[0] for c in categories if c[1] == ri)
    iid = len(items) + 1
    nm, ds, pr = random.choice([('Pumpkin Spice Special','Seasonal',6.49),('Fall Harvest Special','Seasonal, limited time',12.99),
                            ('Gameday Family Pack','Feeds 4',39.99),('Holiday Special','Limited time',13.49)])
    items.append([iid, cid, nm, ds, pr, None])
    items_by_rest[ri].append(iid); cat_of_item[iid] = cid
    item_info[iid] = {'price': pr, 'pop': 2.5, 'rest': ri}
    added_at[iid] = datetime(2026, 10, random.randint(1, 20))
# Repricing: menu shows the current price; orders before the change used the old price (Order_Item.Unit_Price keeps it).
reprice = {}
for iid in random.sample([i for i in item_info if i not in archive_at and i not in added_at], 12):
    new = item_info[iid]['price']
    reprice[iid] = (datetime(2026, 10, random.randint(1, 31)), money(new - random.choice([0.50, 0.75, 1.00])))
def price_at(iid, t):
    if iid in reprice and t < reprice[iid][0]: return reprice[iid][1]
    return item_info[iid]['price']

# ---------------------------------------------------------------- promos
promos = [  # code, type, value, scope, min, max_uses, start, end
 ('WELCOME10','Percent',10.00,'Platform',15.00,None,'2026-08-15 00:00:00','2026-12-31 23:59:59'),
 ('WAREAGLE5','Fixed',5.00,'Platform',25.00,150,'2026-08-29 00:00:00','2026-12-31 23:59:59'),
 ('GAMEDAY20','Percent',20.00,'Platform',30.00,60,'2026-09-05 00:00:00','2026-11-29 23:59:59'),
 ('BBQ3OFF','Fixed',3.00,'Restaurant',20.00,None,'2026-09-01 00:00:00','2026-11-30 23:59:59'),
 ('PIZZAPARTY','Percent',15.00,'Restaurant',25.00,100,'2026-09-15 00:00:00','2026-12-15 23:59:59'),
 ('TACOTUESDAY','Percent',25.00,'Category',10.00,None,'2026-08-25 00:00:00','2026-12-31 23:59:59'),
 ('SUSHI2','Fixed',2.00,'Category',12.00,None,'2026-10-01 00:00:00','2026-12-31 23:59:59'),
 ('FALLFEAST','Percent',15.00,'Restaurant',30.00,40,'2026-10-01 00:00:00','2026-10-31 23:59:59'),   # expired
 ('HOLIDAY15','Percent',15.00,'Platform',20.00,500,'2026-12-01 00:00:00','2026-12-31 23:59:59'),     # not started
]
rid = {r[2]: r[0] for r in restaurants}
cat = lambda r, c: next(x[0] for x in categories if x[1] == rid[r] and x[2] == c)
promo_rest = [('BBQ3OFF', rid['Plainsman Pit BBQ']), ('PIZZAPARTY', rid['Glenn Ave Pizza Co.']), ('PIZZAPARTY', rid['Wire Road Wings']),
              ('FALLFEAST', rid['Magnolia Kitchen']), ('FALLFEAST', rid['Spice Route Indian Kitchen'])]
promo_cat = [('TACOTUESDAY', cat('Toomer Street Tacos','Tacos')), ('SUSHI2', cat('Samford Sushi Bar','Rolls')),
             ('SUSHI2', cat('Samford Sushi Bar','Nigiri & Sashimi'))]
P = {p[0]: p for p in promos}
promo_uses = {p[0]: 0 for p in promos}
pdt = lambda s: datetime.strptime(s, '%Y-%m-%d %H:%M:%S')
def discount_for(code, rest, lines, subtotal, t):
    code_, typ, val, scope, mn, mx, s, e = P[code]
    if not (pdt(s) <= t <= pdt(e)) or (mn and subtotal < mn) or (mx and promo_uses[code] >= mx): return None
    if scope == 'Restaurant':
        if (code, rest) not in promo_rest: return None
        base = subtotal
    elif scope == 'Category':
        cats = {c for (cd, c) in promo_cat if cd == code}
        base = sum(q_ * p for (i, q_, p) in lines if cat_of_item[i] in cats)
        if base <= 0: return None
        if code == 'TACOTUESDAY' and t.weekday() != 1: return None
    else:
        base = subtotal
    d = base * val / 100 if typ == 'Percent' else min(val, base)
    return money(d)

# ---------------------------------------------------------------- orders
cust_fav = {c: random.sample(list(items_by_rest), 3) for c in customers}
cust_activity = {c: random.choice([0.3, 0.6, 1, 1, 1.5, 2.5, 4]) for c in customers}
driver_free = {d: datetime(2000,1,1) for d in drivers}
driver_shift = {d: random.choice(['lunch','dinner','both','both','weekend']) for d in drivers}
orders, order_items, statuses, pings, reviews = [], [], [], [], []
GAMEDAYS = {date(2026,9,5),date(2026,9,12),date(2026,9,26),date(2026,10,10),date(2026,10,24),date(2026,11,7),date(2026,11,14)}

def order_times(d):
    wk = d.weekday()
    n = random.gauss(7 if wk < 4 else 10, 2)
    if d in GAMEDAYS: n *= 1.8
    n = max(2, int(n))
    ts = []
    for _ in range(n):
        slot = random.choices(['breakfast','lunch','afternoon','dinner','late'],[8,32,10,40,10])[0]
        h, m = {'breakfast': (7, 3), 'lunch': (11, 3), 'afternoon': (14, 3), 'dinner': (17, 4), 'late': (21, 3)}[slot]
        t = datetime(d.year, d.month, d.day, h) + timedelta(minutes=random.randint(0, m * 60 - 1), seconds=random.randint(0,59))
        ts.append(t)
    if d == NOW.date():   # live orders in flight at snapshot time
        ts += [datetime(d.year, d.month, d.day, 13, m, random.randint(0,59)) for m in (2, 9, 15, 21, 28, 33, 38, 42, 45, 47)]
    return sorted(ts)

def available_driver(t, ready_t):
    def on_shift(d):
        s = driver_shift[d]; h = t.hour; wk = t.weekday() >= 5
        return (s == 'both' or (s == 'lunch' and h < 15) or (s == 'dinner' and h >= 16) or (s == 'weekend' and wk))
    pool = [d for d in drivers if driver_free[d] <= ready_t and on_shift(d)] or \
           [d for d in drivers if driver_free[d] <= ready_t]
    return random.choice(pool) if pool else None

COMMENTS = {5: ['Food was hot and delivery was fast!','Perfect as always.','Driver was super friendly.','Best in Auburn, hands down.',
                'Arrived earlier than expected. Great!', None, None, 'Exactly what I ordered, thanks!'],
            4: ['Good food, took a little longer than estimated.','Pretty good, fries were a bit cold.','Solid order.', None, 'Would order again.'],
            3: ['Food was okay. Delivery was slow.','Missing a sauce I asked for.','Average, nothing special.', None],
            2: ['Order was late and lukewarm.','Wrong side item.','Driver could not find my building.'],
            1: ['Over an hour late and food was cold.','Half my order was missing.','Driver left it at the wrong address.']}

oid = 0
d = START
while d <= NOW.date():
    for t in order_times(d):
        if t > NOW - timedelta(minutes=2): continue
        oid += 1
        c = random.choices(customers, [cust_activity[x] for x in customers])[0]
        r = random.choice(cust_fav[c]) if random.random() < .65 else random.choices(list(items_by_rest), [rest_pop[x] for x in items_by_rest])[0]
        if 'Morning Bell' in [x[2] for x in restaurants if x[0] == r][0] and t.hour >= 15 and random.random() < .8:
            r = random.choice([x for x in items_by_rest if x != r])
        menu = [i for i in items_by_rest[r]
                if (i not in archive_at or archive_at[i] > t) and (i not in added_at or added_at[i] <= t)]
        k = min(len(menu), random.choices([1,2,3,4,5],[22,35,25,12,6])[0])
        picks = random.sample(menu, k=k) if random.random() < .3 else \
                list(dict.fromkeys(random.choices(menu, [item_info[i]['pop'] for i in menu], k=k)))
        lines = [(i, random.choices([1,2,3,4],[70,22,6,2])[0], price_at(i, t)) for i in picks]
        subtotal = money(sum(qq * p for (_, qq, p) in lines))
        # promo
        code, disc = None, 0.0
        taco_tue = r == rid['Toomer Street Tacos'] and t.weekday() == 1
        if random.random() < (.6 if taco_tue else .18):
            local = [cd for (cd, rr) in promo_rest if rr == r] + \
                    [cd for (cd, cc) in promo_cat if any(cat_of_item[i] == cc for (i, _, _) in lines)]
            platform = [p[0] for p in promos if p[3] == 'Platform']
            tries = list(dict.fromkeys(local + random.sample(platform, 2))) if random.random() < .7 else random.sample(platform, 2)
            for cd in tries:
                dd = discount_for(cd, r, lines, subtotal, t)
                if dd:
                    code, disc = cd, dd; promo_uses[cd] += 1; break
        tax = money(subtotal * TAX_RATE)
        fee = random.choice([1.99, 2.99, 2.99, 3.49, 3.99, 4.99]) + (1.00 if t.date() in GAMEDAYS else 0)
        fee = money(fee)
        addr = random.choices(addr_by_cust[c], [6,3,1][:len(addr_by_cust[c])])[0]

        # lifecycle
        cancelled = random.random() < .045
        cancel_stage = random.choice(['Placed','Accepted','Preparing']) if cancelled else None
        seq = [('Placed', t)]
        cur = t + timedelta(seconds=random.randint(30, 240))
        seq.append(('Accepted', cur))
        prep = random.randint(8, 28) + (6 if t.date() in GAMEDAYS else 0)
        cur += timedelta(seconds=random.randint(20, 120)); seq.append(('Preparing', cur))
        ready = cur + timedelta(minutes=prep, seconds=random.randint(0, 59))
        drv = None; pick = deliv = None
        if cancelled:
            idx = ['Placed','Accepted','Preparing'].index(cancel_stage)
            seq = seq[:idx+1]
            seq.append(('Cancelled', seq[-1][1] + timedelta(minutes=random.randint(1, 12))))
        else:
            seq.append(('Ready for Pickup', ready))
            drv = available_driver(t, ready)
            if drv is None:          # wait for the first driver to free up
                drv = min(drivers, key=lambda x: driver_free[x])
            pick = max(ready, driver_free[drv]) + timedelta(minutes=random.randint(2, 9), seconds=random.randint(0,59))
            seq.append(('Picked Up', pick))
            ax, ay = addr_xy[addr]; rx, ry = rest_xy[r]
            dist_km = math.hypot((ax-rx)*111, (ay-ry)*94)
            drive = timedelta(minutes=max(5, dist_km * 2.4 + random.gauss(4, 2)))
            deliv = pick + drive
            seq.append(('Delivered', deliv))
            driver_free[drv] = deliv + timedelta(minutes=random.randint(1, 5))
        # truncate anything that hasn't happened yet (live orders)
        seq = [(s, ts) for (s, ts) in seq if ts <= NOW]
        state = seq[-1][0]
        if state in ('Placed','Accepted','Preparing','Ready for Pickup'):
            # driver may have been dispatched already only once picked up; keep NULL before pickup
            drv_out = None
            if drv: driver_free[drv] = max(datetime(2000,1,1), NOW)  # leave driver reserved for this order
            if drv and state == 'Ready for Pickup' and random.random() < .6:
                drv_out = drv                                            # assigned, en route to restaurant
        else:
            drv_out = drv if state in ('Picked Up', 'Delivered') else None
        tip = 0.0 if cancelled else money(random.choice([0, 1, 2, 3, 3, 4, 5, 6]) + (subtotal * random.choice([0, .1, .15, .18, .2]) if random.random() < .5 else 0))
        orders.append((oid, c, r, drv_out, addr, code, fmt(t), subtotal, tax, fee, tip, disc))
        for (i, qq, p) in lines: order_items.append((oid, i, qq, p))
        for (s, ts) in seq: statuses.append((oid, fmt(ts), s))
        # GPS pings every ~60-90s between pickup and delivery (or now)
        if drv_out and pick and pick <= NOW:
            end = min(deliv, NOW); rx, ry = rest_xy[r]; ax, ay = addr_xy[addr]
            tt = pick; total = (deliv - pick).total_seconds()
            while tt <= end:
                f = (tt - pick).total_seconds() / total
                pings.append((oid, fmt(tt), round(rx + (ax-rx)*f + random.gauss(0, .0004), 6),
                              round(ry + (ay-ry)*f + random.gauss(0, .0004), 6)))
                tt += timedelta(seconds=random.randint(55, 95))
        # review
        if state == 'Delivered' and random.random() < .42:
            mins = (deliv - t).total_seconds() / 60
            base = 4.6 - max(0, mins - 45) / 12 + random.gauss(0, .8)
            if random.random() < .07: base = random.choice([1, 1, 2, 2, 3])   # wrong/missing items, cold food
            rating = int(min(5, max(1, round(base))))
            rt = deliv + timedelta(minutes=random.randint(5, 60*30))
            if rt <= NOW:
                reviews.append((len(reviews)+1, oid, c, rating, random.choice(COMMENTS[rating]), fmt(rt)))
    d += timedelta(days=1)

# ---------------------------------------------------------------- driver rows (availability reflects "now")
busy = {o[3] for o in orders if o[3] and [s for s in statuses if s[0] == o[0]][-1][2] in ('Picked Up','Ready for Pickup')}
VEH = [('Toyota','Camry'),('Honda','Civic'),('Honda','Accord'),('Ford','F-150'),('Nissan','Altima'),('Chevrolet','Malibu'),
       ('Hyundai','Elantra'),('Toyota','Corolla'),('Kia','Soul'),('Subaru','Outback'),('Jeep','Wrangler'),('Mazda','3')]
driver_rows = []
for d_ in drivers:
    mk, md = random.choice(VEH)
    avail = 'Busy' if d_ in busy else random.choice(['Available','Available','Offline','Offline','Offline'])
    driver_rows.append((d_, f'AL{random.randint(1000000, 9999999)}', avail, mk, md, random.randint(2011, 2024)))

# ---------------------------------------------------------------- write SQL
out.append('-- COMP-5120 Food Delivery Platform: mock data (SQLite)')
out.append('-- Generated by gen_seed.py. Snapshot time: 2026-11-18 13:50. Run after schema.sql.')
out.append('PRAGMA foreign_keys = ON;\nBEGIN TRANSACTION;')
ins('"User"', ['User_ID','Fname','Lname','Email','Phone','Password_Hash'], users)
ins('Admin', ['User_ID'], [(a,) for a in admins])
ins('Owner', ['User_ID'], [(o,) for o in owners])
ins('Customer', ['User_ID'], [(c,) for c in customers])
ins('Driver', ['User_ID','License_Number','Availability','Vehicle_Make','Vehicle_Model','Vehicle_Year'], driver_rows)
ins('Address', ['Address_ID','Customer_ID','Type','Street1','Street2','City','State','Zip','Instructions'], addresses)
ins('Restaurant', ['Restaurant_ID','Owner_ID','Name','Phone','Street1','Street2','City','State','Zip'], restaurants)
ins('Menu_Category', ['Category_ID','Restaurant_ID','Name'], categories)
ins('Menu_Item', ['Item_ID','Category_ID','Name','Description','Price','Archived_At'], [tuple(i) for i in items])
ins('Promo_Code', ['Code','Type','Value','Scope','Min_Order_Amount','Max_Uses','Start_At','End_At'], promos)
ins('Promo_Target_Restaurant', ['Code','Restaurant_ID'], promo_rest)
ins('Promo_Target_Category', ['Code','Category_ID'], promo_cat)
ins('Orders', ['Order_ID','Customer_ID','Restaurant_ID','Driver_ID','Address_ID','Promo_Code','Placed_At',
               'Subtotal','Tax','Delivery_Fee','Tip','Discount_Amount'], orders)
ins('Order_Item', ['Order_ID','Item_ID','Quantity','Unit_Price'], order_items)
ins('Status_Update', ['Order_ID','Changed_At','Status'], statuses)
ins('Location_Ping', ['Order_ID','Recorded_At','Lat','Long'], pings)
ins('Review', ['Review_ID','Order_ID','Customer_ID','Rating','Comment','Created_At'], reviews)
out.append('\nCOMMIT;')
open('seed.sql', 'w').write('\n'.join(out) + '\n')
print(f'users={len(users)} customers={len(customers)} drivers={len(drivers)} owners={len(owners)} admins={len(admins)}')
print(f'addresses={len(addresses)} restaurants={len(restaurants)} categories={len(categories)} items={len(items)}')
print(f'orders={len(orders)} order_items={len(order_items)} statuses={len(statuses)} pings={len(pings)} reviews={len(reviews)}')
print('promo uses', promo_uses)
