import { RangePicker } from "@/components/range-picker"
import { RestaurantTable } from "@/components/restaurant-table"
import { RevenueBreakdown } from "@/components/revenue-breakdown"
import { SalesChart } from "@/components/sales-chart"
import { SummaryStrip } from "@/components/summary-strip"
import {
  autoGranularity,
  isDay,
  isGranularity,
  type Granularity,
} from "@/lib/dates"
import { getDataBounds, getReport } from "@/lib/report"

type Query = { from: string; to: string; granularity: Granularity }

function firstValue(value: string | string[] | undefined): string | undefined {
  return Array.isArray(value) ? value[0] : value
}

function resolveQuery(
  params: Record<string, string | string[] | undefined>,
  bounds: { first: string; last: string }
): Query {
  const rawFrom = firstValue(params.from)
  const rawTo = firstValue(params.to)
  const rawBy = firstValue(params.by)

  let from = isDay(rawFrom) ? rawFrom : bounds.first
  let to = isDay(rawTo) ? rawTo : bounds.last
  if (from > to) [from, to] = [to, from]

  const granularity = isGranularity(rawBy) ? rawBy : autoGranularity(from, to)
  return { from, to, granularity }
}

export default async function Page(props: PageProps<"/">) {
  const bounds = getDataBounds()
  const { from, to, granularity } = resolveQuery(
    await props.searchParams,
    bounds
  )
  const { summary, series, restaurants } = getReport(from, to, granularity)

  return (
    <main className="mx-auto flex w-full max-w-6xl flex-col gap-6 px-4 py-8 sm:px-6 sm:py-10">
      <header className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <h1 className="text-2xl font-semibold tracking-tight text-balance">
          Platform revenue
        </h1>
        <RangePicker from={from} to={to} bounds={bounds} />
      </header>

      <SummaryStrip summary={summary} />

      <SalesChart series={series} granularity={granularity} />

      <div className="grid items-start gap-6 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
        <RevenueBreakdown summary={summary} />
        <RestaurantTable restaurants={restaurants} total={summary.grossSales} />
      </div>
    </main>
  )
}
