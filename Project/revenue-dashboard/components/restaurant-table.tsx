import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card"
import { Empty, EmptyHeader, EmptyTitle } from "@/components/ui/empty"
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table"
import { formatCurrency, formatInteger, formatPercent } from "@/lib/format"
import type { RestaurantSales } from "@/lib/report"

export function RestaurantTable({
  restaurants,
  total,
}: {
  restaurants: RestaurantSales[]
  total: number
}) {
  return (
    <Card>
      <CardHeader>
        <CardTitle>Sales by restaurant</CardTitle>
      </CardHeader>
      <CardContent>
        {restaurants.length === 0 ? (
          <Empty>
            <EmptyHeader>
              <EmptyTitle>No orders in this range</EmptyTitle>
            </EmptyHeader>
          </Empty>
        ) : (
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Restaurant</TableHead>
                <TableHead className="text-right">Orders</TableHead>
                <TableHead className="hidden text-right sm:table-cell">
                  Avg order
                </TableHead>
                <TableHead className="text-right">Gross sales</TableHead>
                <TableHead className="hidden text-right sm:table-cell">
                  Share
                </TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {restaurants.map((r) => (
                <TableRow key={r.id}>
                  <TableCell className="font-medium whitespace-normal">
                    {r.name}
                  </TableCell>
                  <TableCell className="text-right tabular-nums">
                    {formatInteger(r.orders)}
                  </TableCell>
                  <TableCell className="hidden text-right tabular-nums sm:table-cell">
                    {formatCurrency(r.averageOrder)}
                  </TableCell>
                  <TableCell className="text-right tabular-nums">
                    {formatCurrency(r.grossSales)}
                  </TableCell>
                  <TableCell className="hidden text-right text-muted-foreground tabular-nums sm:table-cell">
                    {formatPercent(total > 0 ? r.grossSales / total : 0)}
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        )}
      </CardContent>
    </Card>
  )
}
