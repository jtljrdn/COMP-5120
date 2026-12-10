import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card"
import {
  Table,
  TableBody,
  TableCell,
  TableFooter,
  TableRow,
} from "@/components/ui/table"
import { formatCurrency } from "@/lib/format"
import type { Summary } from "@/lib/report"

export function RevenueBreakdown({ summary }: { summary: Summary }) {
  const rows = [
    { label: "Food subtotal", value: summary.subtotal },
    { label: "Delivery fees", value: summary.deliveryFees },
    { label: "Tax", value: summary.tax },
    { label: "Tips", value: summary.tips },
    { label: "Discounts", value: -summary.discounts },
  ]

  return (
    <Card>
      <CardHeader>
        <CardTitle>Revenue breakdown</CardTitle>
      </CardHeader>
      <CardContent>
        <Table>
          <TableBody>
            {rows.map((row) => (
              <TableRow key={row.label}>
                <TableCell className="text-muted-foreground">
                  {row.label}
                </TableCell>
                <TableCell className="text-right tabular-nums">
                  {formatCurrency(row.value)}
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
          <TableFooter>
            <TableRow>
              <TableCell className="font-medium">Gross sales</TableCell>
              <TableCell className="text-right font-medium tabular-nums">
                {formatCurrency(summary.grossSales)}
              </TableCell>
            </TableRow>
          </TableFooter>
        </Table>
      </CardContent>
    </Card>
  )
}
