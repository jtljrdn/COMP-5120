"use client"

import { useState } from "react"
import { Bar, BarChart, CartesianGrid, XAxis, YAxis } from "recharts"

import {
  Card,
  CardAction,
  CardContent,
  CardHeader,
  CardTitle,
} from "@/components/ui/card"
import {
  ChartContainer,
  ChartTooltip,
  ChartTooltipContent,
  type ChartConfig,
} from "@/components/ui/chart"
import { Empty, EmptyHeader, EmptyTitle } from "@/components/ui/empty"
import { ToggleGroup, ToggleGroupItem } from "@/components/ui/toggle-group"
import { useReportQuery } from "@/hooks/use-report-query"
import {
  formatBucket,
  GRANULARITIES,
  isGranularity,
  type Granularity,
} from "@/lib/dates"
import {
  formatCompactCurrency,
  formatCurrency,
  formatInteger,
} from "@/lib/format"
import type { SeriesPoint } from "@/lib/report"

type Metric = "grossSales" | "orders"

const METRICS: Record<
  Metric,
  { label: string; format: (n: number) => string }
> = {
  grossSales: { label: "Gross sales", format: formatCurrency },
  orders: { label: "Orders", format: formatInteger },
}

const GRANULARITY_LABELS: Record<Granularity, string> = {
  day: "Day",
  week: "Week",
  month: "Month",
}

const chartConfig = {
  grossSales: {
    label: "Gross sales",
    theme: { light: "var(--chart-4)", dark: "var(--chart-1)" },
  },
  orders: {
    label: "Orders",
    theme: { light: "var(--chart-4)", dark: "var(--chart-1)" },
  },
} satisfies ChartConfig

function isMetric(value: string | undefined): value is Metric {
  return value === "grossSales" || value === "orders"
}

export function SalesChart({
  series,
  granularity,
}: {
  series: SeriesPoint[]
  granularity: Granularity
}) {
  const [metric, setMetric] = useState<Metric>("grossSales")
  const { update } = useReportQuery()
  const { label, format } = METRICS[metric]
  const hasOrders = series.some((point) => point.orders > 0)

  return (
    <Card>
      <CardHeader className="flex flex-wrap items-center justify-between gap-3">
        <CardTitle>
          {label} by {GRANULARITY_LABELS[granularity].toLowerCase()}
        </CardTitle>
        <CardAction className="flex flex-wrap items-center gap-2">
          <ToggleGroup
            aria-label="Metric"
            variant="outline"
            size="sm"
            spacing={0}
            value={[metric]}
            onValueChange={([next]) => {
              if (isMetric(next)) setMetric(next)
            }}
          >
            <ToggleGroupItem value="grossSales">Sales</ToggleGroupItem>
            <ToggleGroupItem value="orders">Orders</ToggleGroupItem>
          </ToggleGroup>
          <ToggleGroup
            aria-label="Group by"
            variant="outline"
            size="sm"
            spacing={0}
            value={[granularity]}
            onValueChange={([next]) => {
              if (isGranularity(next)) update({ by: next })
            }}
          >
            {GRANULARITIES.map((g) => (
              <ToggleGroupItem key={g} value={g}>
                {GRANULARITY_LABELS[g]}
              </ToggleGroupItem>
            ))}
          </ToggleGroup>
        </CardAction>
      </CardHeader>
      <CardContent>
        {hasOrders ? (
          <ChartContainer
            config={chartConfig}
            className="aspect-auto h-72 w-full"
          >
            <BarChart data={series} margin={{ left: 4, right: 4, top: 8 }}>
              <CartesianGrid vertical={false} />
              <XAxis
                dataKey="bucket"
                tickLine={false}
                axisLine={false}
                tickMargin={8}
                minTickGap={24}
                tickFormatter={(value: string) =>
                  formatBucket(value, granularity)
                }
              />
              <YAxis
                tickLine={false}
                axisLine={false}
                width={56}
                allowDecimals={false}
                tickFormatter={(value: number) =>
                  metric === "grossSales"
                    ? formatCompactCurrency(value)
                    : formatInteger(value)
                }
              />
              <ChartTooltip
                cursor={false}
                content={
                  <ChartTooltipContent
                    labelFormatter={(_, payload) => {
                      const bucket = payload[0]?.payload
                      if (
                        typeof bucket !== "object" ||
                        bucket === null ||
                        !("bucket" in bucket) ||
                        typeof bucket.bucket !== "string"
                      ) {
                        return null
                      }
                      const start = formatBucket(bucket.bucket, granularity)
                      return granularity === "week" ? `Week of ${start}` : start
                    }}
                    formatter={(value) => (
                      <div className="flex w-full items-center justify-between gap-4">
                        <span className="text-muted-foreground">{label}</span>
                        <span className="font-medium text-foreground tabular-nums">
                          {format(Number(value))}
                        </span>
                      </div>
                    )}
                  />
                }
              />
              <Bar
                dataKey={metric}
                fill={`var(--color-${metric})`}
                radius={4}
                isAnimationActive={false}
              />
            </BarChart>
          </ChartContainer>
        ) : (
          <Empty className="h-72">
            <EmptyHeader>
              <EmptyTitle>No orders in this range</EmptyTitle>
            </EmptyHeader>
          </Empty>
        )}
      </CardContent>
    </Card>
  )
}
