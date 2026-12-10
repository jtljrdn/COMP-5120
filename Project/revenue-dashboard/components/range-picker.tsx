"use client"

import { useState } from "react"
import { endOfMonth, format, max, min, startOfMonth, addMonths } from "date-fns"
import { CalendarIcon } from "lucide-react"
import type { DateRange } from "react-day-picker"

import { Button } from "@/components/ui/button"
import { Calendar } from "@/components/ui/calendar"
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from "@/components/ui/popover"
import {
  Select,
  SelectContent,
  SelectGroup,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select"
import { formatRange, toDate, toDay } from "@/lib/dates"
import { useReportQuery } from "@/hooks/use-report-query"

type Bounds = { first: string; last: string }
type Preset = { value: string; label: string; from: string; to: string }

const CUSTOM = "custom"

function buildPresets({ first, last }: Bounds): Preset[] {
  const firstDate = toDate(first)
  const lastDate = toDate(last)
  const presets: Preset[] = [
    { value: "all", label: "All data", from: first, to: last },
  ]
  for (
    let month = startOfMonth(firstDate);
    month <= lastDate;
    month = addMonths(month, 1)
  ) {
    presets.push({
      value: format(month, "yyyy-MM"),
      label: format(month, "MMMM yyyy"),
      from: toDay(max([month, firstDate])),
      to: toDay(min([endOfMonth(month), lastDate])),
    })
  }
  return presets
}

export function RangePicker({
  from,
  to,
  bounds,
}: {
  from: string
  to: string
  bounds: Bounds
}) {
  const { update } = useReportQuery()
  const [open, setOpen] = useState(false)
  const [draft, setDraft] = useState<DateRange | undefined>()

  const presets = buildPresets(bounds)
  const activePreset =
    presets.find((p) => p.from === from && p.to === to)?.value ?? CUSTOM
  const items = [
    ...presets.map((p) => ({ value: p.value, label: p.label })),
    { value: CUSTOM, label: "Custom range" },
  ]

  function applyRange(nextFrom: string, nextTo: string) {
    update({ from: nextFrom, to: nextTo })
  }

  function handleOpenChange(nextOpen: boolean) {
    if (nextOpen) setDraft({ from: toDate(from), to: toDate(to) })
    setOpen(nextOpen)
  }

  function handleApply() {
    if (!draft?.from) return
    applyRange(toDay(draft.from), toDay(draft.to ?? draft.from))
    setOpen(false)
  }

  return (
    <div className="flex flex-wrap items-center gap-2">
      <Select
        items={items}
        value={activePreset}
        onValueChange={(value) => {
          const preset = presets.find((p) => p.value === value)
          if (preset) applyRange(preset.from, preset.to)
          else if (value === CUSTOM) handleOpenChange(true)
        }}
      >
        <SelectTrigger aria-label="Period" className="min-w-36">
          <SelectValue />
        </SelectTrigger>
        <SelectContent>
          <SelectGroup>
            {items.map((item) => (
              <SelectItem key={item.value} value={item.value}>
                {item.label}
              </SelectItem>
            ))}
          </SelectGroup>
        </SelectContent>
      </Select>

      <Popover open={open} onOpenChange={handleOpenChange}>
        <PopoverTrigger
          render={
            <Button variant="outline" className="tabular-nums">
              <CalendarIcon data-icon="inline-start" />
              {formatRange(from, to)}
            </Button>
          }
        />
        <PopoverContent align="end" className="w-auto">
          <Calendar
            mode="range"
            resetOnSelect
            weekStartsOn={1}
            numberOfMonths={2}
            defaultMonth={draft?.from}
            selected={draft}
            onSelect={setDraft}
            startMonth={toDate(bounds.first)}
            endMonth={toDate(bounds.last)}
            disabled={[
              { before: toDate(bounds.first) },
              { after: toDate(bounds.last) },
            ]}
          />
          <div className="flex items-center justify-between gap-4 border-t pt-4">
            <span className="text-sm text-muted-foreground tabular-nums">
              {draft?.from
                ? formatRange(toDay(draft.from), toDay(draft.to ?? draft.from))
                : "Pick a start date"}
            </span>
            <div className="flex gap-2">
              <Button variant="ghost" onClick={() => setOpen(false)}>
                Cancel
              </Button>
              <Button onClick={handleApply} disabled={!draft?.from}>
                Apply
              </Button>
            </div>
          </div>
        </PopoverContent>
      </Popover>
    </div>
  )
}
