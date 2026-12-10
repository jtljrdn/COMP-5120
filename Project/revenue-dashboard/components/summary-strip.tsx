import { Card } from "@/components/ui/card"
import { formatCurrency, formatInteger } from "@/lib/format"
import type { Summary } from "@/lib/report"

export function SummaryStrip({ summary }: { summary: Summary }) {
  const averageOrder =
    summary.orders > 0 ? summary.grossSales / summary.orders : 0

  const figures = [
    { label: "Gross sales", value: formatCurrency(summary.grossSales) },
    { label: "Orders", value: formatInteger(summary.orders) },
    { label: "Average order", value: formatCurrency(averageOrder) },
    { label: "Items sold", value: formatInteger(summary.itemsSold) },
    {
      label: "Cancelled orders",
      value: formatInteger(summary.cancelledOrders),
    },
  ]

  return (
    <Card className="py-0">
      <dl className="grid grid-cols-2 gap-px bg-border lg:grid-cols-5">
        {figures.map((figure) => (
          <div
            key={figure.label}
            className="flex flex-col gap-1 bg-card px-5 py-4 last:col-span-2 lg:last:col-span-1"
          >
            <dt className="text-sm text-muted-foreground">{figure.label}</dt>
            <dd className="text-xl font-semibold tracking-tight tabular-nums">
              {figure.value}
            </dd>
          </div>
        ))}
      </dl>
    </Card>
  )
}
