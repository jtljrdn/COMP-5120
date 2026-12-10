"use client"

import { useRouter, useSearchParams } from "next/navigation"
import { useTransition } from "react"

export function useReportQuery() {
  const router = useRouter()
  const searchParams = useSearchParams()
  const [isPending, startTransition] = useTransition()

  function update(changes: Record<string, string | null>) {
    const next = new URLSearchParams(searchParams.toString())
    for (const [key, value] of Object.entries(changes)) {
      if (value === null) next.delete(key)
      else next.set(key, value)
    }
    const query = next.toString()
    startTransition(() => {
      router.push(query ? `/?${query}` : "/", { scroll: false })
    })
  }

  return { update, isPending }
}
