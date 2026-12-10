import path from "node:path"
import {
  DatabaseSync,
  type SQLInputValue,
  type SQLOutputValue,
} from "node:sqlite"

const DB_PATH = path.join(process.cwd(), "data", "food_delivery_platform.db")

type Row = Record<string, SQLOutputValue>
type Params = Record<string, SQLInputValue>

let connection: DatabaseSync | undefined

function db(): DatabaseSync {
  connection ??= new DatabaseSync(DB_PATH, { readOnly: true })
  return connection
}

export function all(sql: string, params: Params = {}): Row[] {
  return db().prepare(sql).all(params)
}

export function one(sql: string, params: Params = {}): Row {
  const row = db().prepare(sql).get(params)
  if (!row) throw new Error("Query returned no rows")
  return row
}

export function num(value: SQLOutputValue): number {
  if (typeof value === "number") return value
  if (typeof value === "bigint") return Number(value)
  if (value === null) return 0
  throw new TypeError(`Expected a number, got ${typeof value}`)
}

export function str(value: SQLOutputValue): string {
  if (typeof value === "string") return value
  throw new TypeError(`Expected a string, got ${typeof value}`)
}
