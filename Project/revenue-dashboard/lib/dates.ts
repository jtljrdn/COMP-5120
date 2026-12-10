import { format, isValid, parse } from "date-fns"

export type Granularity = "day" | "week" | "month"

export const GRANULARITIES: readonly Granularity[] = ["day", "week", "month"]

const ISO_DAY = "yyyy-MM-dd"

export function toDate(day: string): Date {
  return parse(day, ISO_DAY, new Date())
}

export function toDay(date: Date): string {
  return format(date, ISO_DAY)
}

export function isDay(value: string | undefined): value is string {
  return (
    value !== undefined &&
    /^\d{4}-\d{2}-\d{2}$/.test(value) &&
    isValid(toDate(value))
  )
}

export function isGranularity(value: string | undefined): value is Granularity {
  return GRANULARITIES.some((g) => g === value)
}

export function formatRange(from: string, to: string): string {
  const a = toDate(from)
  const b = toDate(to)
  if (from === to) return format(a, "MMM d, yyyy")
  if (a.getFullYear() === b.getFullYear()) {
    return `${format(a, "MMM d")} – ${format(b, "MMM d, yyyy")}`
  }
  return `${format(a, "MMM d, yyyy")} – ${format(b, "MMM d, yyyy")}`
}

export function formatBucket(day: string, granularity: Granularity): string {
  const date = toDate(day)
  if (granularity === "month") return format(date, "MMM yyyy")
  return format(date, "MMM d")
}

export function autoGranularity(from: string, to: string): Granularity {
  const days = (toDate(to).getTime() - toDate(from).getTime()) / 86_400_000
  if (days <= 45) return "day"
  if (days <= 240) return "week"
  return "month"
}
