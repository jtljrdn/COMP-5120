# Platform revenue

A Next.js report on the food delivery platform's revenue and sales for any date range.

## Run it

Requires Node.js 22.13 or newer (the app uses the built-in `node:sqlite` module, so there is nothing native to compile).

```bash
npm install
npm run dev
```

Open http://localhost:3000.

## Data

The app reads `data/food_delivery_platform.db`, a copy of the project database, in read-only mode. All queries are plain SQL in `lib/report.ts`.

- Gross sales = subtotal + tax + delivery fee + tip − discount.
- Orders with a `Cancelled` status update are left out of sales figures and counted separately.
- The date range filters on `Orders.Placed_At`. Weeks start on Monday.

The range lives in the URL (`?from=2026-11-01&to=2026-11-30&by=day`), so a view can be shared by link.
