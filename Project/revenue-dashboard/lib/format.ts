const currency = new Intl.NumberFormat("en-US", {
  style: "currency",
  currency: "USD",
})

const compactCurrency = new Intl.NumberFormat("en-US", {
  style: "currency",
  currency: "USD",
  notation: "compact",
  maximumFractionDigits: 1,
})

const integer = new Intl.NumberFormat("en-US")

const percent = new Intl.NumberFormat("en-US", {
  style: "percent",
  minimumFractionDigits: 1,
  maximumFractionDigits: 1,
})

export const formatCurrency = (value: number) => currency.format(value)
export const formatCompactCurrency = (value: number) =>
  compactCurrency.format(value)
export const formatInteger = (value: number) => integer.format(value)
export const formatPercent = (value: number) => percent.format(value)
