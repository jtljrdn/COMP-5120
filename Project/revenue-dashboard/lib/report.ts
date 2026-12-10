import {
  addDays,
  addMonths,
  addWeeks,
  startOfMonth,
  startOfWeek,
} from "date-fns"

import { all, num, one, str } from "@/lib/db"
import { toDate, toDay, type Granularity } from "@/lib/dates"

export type Summary = {
  orders: number
  cancelledOrders: number
  itemsSold: number
  subtotal: number
  deliveryFees: number
  tax: number
  tips: number
  discounts: number
  grossSales: number
}

export type SeriesPoint = {
  bucket: string
  grossSales: number
  orders: number
}

export type RestaurantSales = {
  id: number
  name: string
  orders: number
  grossSales: number
  averageOrder: number
}

export type Report = {
  summary: Summary
  series: SeriesPoint[]
  restaurants: RestaurantSales[]
}

const SCOPED_ORDERS = `
  scoped AS (
    SELECT o.*
    FROM Orders o
    WHERE o.Placed_At >= :from
      AND o.Placed_At < date(:to, '+1 day')
      AND NOT EXISTS (
        SELECT 1 FROM Status_Update su
        WHERE su.Order_ID = o.Order_ID AND su.Status = 'Cancelled'
      )
  )
`

const GROSS = `(Subtotal + Tax + Delivery_Fee + Tip - Discount_Amount)`

const BUCKET_SQL: Record<Granularity, string> = {
  day: `date(Placed_At)`,
  week: `date(Placed_At, 'weekday 0', '-6 days')`,
  month: `strftime('%Y-%m-01', Placed_At)`,
}

export function getDataBounds(): { first: string; last: string } {
  const row = one(`
    SELECT date(MIN(Placed_At)) AS first, date(MAX(Placed_At)) AS last
    FROM Orders
  `)
  return { first: str(row.first), last: str(row.last) }
}

function getSummary(from: string, to: string): Summary {
  const row = one(
    `
    WITH ${SCOPED_ORDERS}
    SELECT
      (SELECT COUNT(*) FROM scoped)                                  AS orders,
      (SELECT COUNT(*) FROM Orders o
        WHERE o.Placed_At >= :from
          AND o.Placed_At < date(:to, '+1 day')
          AND EXISTS (
            SELECT 1 FROM Status_Update su
            WHERE su.Order_ID = o.Order_ID AND su.Status = 'Cancelled'
          ))                                                         AS cancelled_orders,
      (SELECT COALESCE(SUM(oi.Quantity), 0)
         FROM Order_Item oi JOIN scoped s ON s.Order_ID = oi.Order_ID) AS items_sold,
      ROUND(COALESCE(SUM(Subtotal), 0), 2)                           AS subtotal,
      ROUND(COALESCE(SUM(Delivery_Fee), 0), 2)                       AS delivery_fees,
      ROUND(COALESCE(SUM(Tax), 0), 2)                                AS tax,
      ROUND(COALESCE(SUM(Tip), 0), 2)                                AS tips,
      ROUND(COALESCE(SUM(Discount_Amount), 0), 2)                    AS discounts,
      ROUND(COALESCE(SUM(${GROSS}), 0), 2)                           AS gross_sales
    FROM scoped
    `,
    { from, to }
  )

  return {
    orders: num(row.orders),
    cancelledOrders: num(row.cancelled_orders),
    itemsSold: num(row.items_sold),
    subtotal: num(row.subtotal),
    deliveryFees: num(row.delivery_fees),
    tax: num(row.tax),
    tips: num(row.tips),
    discounts: num(row.discounts),
    grossSales: num(row.gross_sales),
  }
}

function bucketStarts(from: string, to: string, granularity: Granularity) {
  const end = toDate(to)
  const starts: string[] = []
  const step = { day: addDays, week: addWeeks, month: addMonths }[granularity]
  let cursor =
    granularity === "week"
      ? startOfWeek(toDate(from), { weekStartsOn: 1 })
      : granularity === "month"
        ? startOfMonth(toDate(from))
        : toDate(from)

  while (cursor <= end) {
    starts.push(toDay(cursor))
    cursor = step(cursor, 1)
  }
  return starts
}

function getSeries(
  from: string,
  to: string,
  granularity: Granularity
): SeriesPoint[] {
  const rows = all(
    `
    WITH ${SCOPED_ORDERS}
    SELECT
      ${BUCKET_SQL[granularity]}       AS bucket,
      ROUND(SUM(${GROSS}), 2)          AS gross_sales,
      COUNT(*)                         AS orders
    FROM scoped
    GROUP BY bucket
    ORDER BY bucket
    `,
    { from, to }
  )

  const byBucket = new Map(
    rows.map((row) => [
      str(row.bucket),
      { grossSales: num(row.gross_sales), orders: num(row.orders) },
    ])
  )

  return bucketStarts(from, to, granularity).map((bucket) => ({
    bucket,
    ...(byBucket.get(bucket) ?? { grossSales: 0, orders: 0 }),
  }))
}

function getRestaurants(from: string, to: string): RestaurantSales[] {
  const rows = all(
    `
    WITH ${SCOPED_ORDERS}
    SELECT
      r.Restaurant_ID                  AS id,
      r.Name                           AS name,
      COUNT(*)                         AS orders,
      ROUND(SUM(${GROSS}), 2)          AS gross_sales,
      ROUND(AVG(${GROSS}), 2)          AS average_order
    FROM scoped s
    JOIN Restaurant r ON r.Restaurant_ID = s.Restaurant_ID
    GROUP BY r.Restaurant_ID, r.Name
    ORDER BY gross_sales DESC
    `,
    { from, to }
  )

  return rows.map((row) => ({
    id: num(row.id),
    name: str(row.name),
    orders: num(row.orders),
    grossSales: num(row.gross_sales),
    averageOrder: num(row.average_order),
  }))
}

export function getReport(
  from: string,
  to: string,
  granularity: Granularity
): Report {
  return {
    summary: getSummary(from, to),
    series: getSeries(from, to, granularity),
    restaurants: getRestaurants(from, to),
  }
}
