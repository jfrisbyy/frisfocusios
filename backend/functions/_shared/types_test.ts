// backend/types.ts matches the schema the migrations produce (REQ-288).
// scripts/verify/sql.sh writes the migrated schema to $SQL_SCHEMA_OUT as tab-separated
// rows: table, column, data_type (and 'rpc', routine name, '' for every public routine).
import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";

const TYPES_PATH = new URL("../../types.ts", import.meta.url);
// Created by the SQL test shim (backend/tests/sql/shim/shim.sql); not part of the live schema.
const SHIM_ONLY_RPCS = new Set(["_test_as"]);

// Postgres information_schema data_type -> the TypeScript type supabase gen types emits.
const PG_TO_TS: Record<string, string> = {
  "text": "string",
  "character varying": "string",
  "character": "string",
  "uuid": "string",
  "date": "string",
  "time without time zone": "string",
  "time with time zone": "string",
  "timestamp without time zone": "string",
  "timestamp with time zone": "string",
  "interval": "string",
  "bytea": "string",
  "smallint": "number",
  "integer": "number",
  "bigint": "number",
  "real": "number",
  "double precision": "number",
  "numeric": "number",
  "boolean": "boolean",
  "json": "Json",
  "jsonb": "Json",
};
const ARRAY_ELEMENTS = new Set(["string", "number", "boolean", "Json"]);

/** Text between the `{` at or after `from` and its matching `}`. */
function braceBody(src: string, from: number): { body: string; end: number } {
  const open = src.indexOf("{", from);
  assert(open >= 0, "expected a { block");
  let depth = 0;
  for (let i = open; i < src.length; i++) {
    if (src[i] === "{") depth++;
    else if (src[i] === "}" && --depth === 0) return { body: src.slice(open + 1, i), end: i };
  }
  throw new Error("unbalanced braces in types.ts");
}

/** Top-level `key: value` entries of an object type body, value as raw text. */
function entries(body: string): Map<string, string> {
  const out = new Map<string, string>();
  let depth = 0, i = 0, key: string | null = null, valStart = 0;
  const flush = (end: number) => {
    if (key !== null) out.set(key, body.slice(valStart, end).trim().replace(/;$/, "").trim());
    key = null;
  };
  while (i < body.length) {
    const c = body[i];
    if ("{[(".includes(c)) depth++;
    else if ("}])".includes(c)) depth--;
    else if (depth === 0) {
      // At depth 0 an identifier followed by `:` (or `?:`) can only be a key.
      const m = /^([A-Za-z_][A-Za-z0-9_]*)\??:/.exec(body.slice(i, i + 200));
      if (m && (i === 0 || /[\s;]/.test(body[i - 1]))) {
        flush(i);
        key = m[1];
        i += m[0].length;
        valStart = i;
        continue;
      }
    }
    i++;
  }
  flush(body.length);
  return out;
}

function section(body: string, name: string): string {
  const v = entries(body).get(name);
  assert(v !== undefined, `types.ts has no ${name} section`);
  return braceBody(v, 0).body;
}

function parseTypes(src: string) {
  const db = braceBody(src, src.indexOf("export type Database"));
  const pub = section(db.body, "public");
  const tables = new Map<string, Map<string, string>>();
  for (const [name, val] of entries(section(pub, "Tables"))) {
    const row = section(braceBody(val, 0).body, "Row");
    tables.set(name, entries(row));
  }
  const functions = new Set(entries(section(pub, "Functions")).keys());
  return { tables, functions };
}

function readSchema() {
  const path = Deno.env.get("SQL_SCHEMA_OUT");
  assert(path, "SQL_SCHEMA_OUT is not set; run scripts/verify/sql.sh with SQL_SCHEMA_OUT first");
  const tables = new Map<string, Map<string, { type: string; nullable?: boolean }>>();
  const rpcs = new Set<string>();
  for (const line of Deno.readTextFileSync(path).split("\n")) {
    if (!line.trim()) continue;
    const [table, column, dataType, nullable] = line.split("\t");
    if (table === "rpc") {
      if (!SHIM_ONLY_RPCS.has(column)) rpcs.add(column);
      continue;
    }
    if (!tables.has(table)) tables.set(table, new Map());
    tables.get(table)!.set(column, {
      type: dataType,
      nullable: nullable === undefined ? undefined : nullable === "YES",
    });
  }
  assert(tables.size > 0, `schema dump ${path} lists no tables`);
  return { tables, rpcs };
}

// Needs the schema dump, so it runs only when SQL_SCHEMA_OUT is set (the REQ-288 verify
// command sets it; a plain `deno test` has no database to compare against).
Deno.test({ name: "types match schema", ignore: !Deno.env.get("SQL_SCHEMA_OUT") }, () => {
  const schema = readSchema();
  const types = parseTypes(Deno.readTextFileSync(TYPES_PATH));
  const problems: string[] = [];

  for (const [table, cols] of schema.tables) {
    const row = types.tables.get(table);
    if (!row) {
      problems.push(`table ${table} missing from types.ts`);
      continue;
    }
    for (const [col, { type, nullable }] of cols) {
      const tsType = row.get(col);
      if (tsType === undefined) {
        problems.push(`${table}.${col} missing from types.ts`);
        continue;
      }
      const isNullable = /\|\s*null$/.test(tsType);
      const base = tsType.replace(/\s*\|\s*null$/, "").trim();
      if (nullable !== undefined && nullable !== isNullable) {
        problems.push(`${table}.${col} nullability: schema ${nullable ? "null" : "not null"}, types.ts ${tsType}`);
      }
      if (type === "ARRAY") {
        const el = base.endsWith("[]") ? base.slice(0, -2).replace(/^\((.*)\)$/, "$1") : "";
        if (!ARRAY_ELEMENTS.has(el)) problems.push(`${table}.${col} is an array but types.ts has ${tsType}`);
        continue;
      }
      const want = PG_TO_TS[type];
      if (!want) problems.push(`${table}.${col} has unmapped Postgres type ${type}`);
      else if (base !== want) problems.push(`${table}.${col} is ${type} (${want}) but types.ts has ${tsType}`);
    }
    for (const col of row.keys()) {
      if (!cols.has(col)) problems.push(`${table}.${col} is in types.ts but not in the schema`);
    }
  }
  for (const table of types.tables.keys()) {
    if (!schema.tables.has(table)) problems.push(`table ${table} is in types.ts but not in the schema`);
  }
  for (const rpc of schema.rpcs) {
    if (!types.functions.has(rpc)) problems.push(`rpc ${rpc} missing from types.ts Functions`);
  }
  for (const fn of types.functions) {
    if (!schema.rpcs.has(fn)) problems.push(`function ${fn} is in types.ts but not in the schema`);
  }
  assertEquals(problems, []);
});

Deno.test("types.ts parser reads the generated shape", () => {
  const sample = `export type Database = {
  public: {
    Tables: {
      t: {
        Row: { a: string | null; b: number[]; c: Json }
        Insert: { a?: string | null }
        Update: { a?: string | null }
        Relationships: [{ foreignKeyName: "x"; columns: ["a"] }]
      }
    }
    Views: { [_ in never]: never }
    Functions: {
      f: { Args: { q: string }; Returns: { id: string }[] }
      g:
        | { Args: never; Returns: undefined }
        | { Args: { x: number }; Returns: number }
    }
  }
}`;
  const parsed = parseTypes(sample);
  assertEquals([...parsed.tables.keys()], ["t"]);
  assertEquals(Object.fromEntries(parsed.tables.get("t")!), { a: "string | null", b: "number[]", c: "Json" });
  assertEquals([...parsed.functions].sort(), ["f", "g"]);
});
