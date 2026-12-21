// In-memory fakes for delete-account tests, shaped by the real schema.
//
// The schema is read from backend/migrations/*.sql (applied in file
// order), so the fake database rejects any table or column the real one
// does not have, and the list of user-owned columns the tests check comes
// from the migrations rather than from a hand-kept list.

import type { Db, Row, Storage, Where } from "./index.ts";

const MIGRATIONS = new URL("../../migrations/", import.meta.url);

export type OnDelete = "cascade" | "set null" | "set default" | "restrict" | "no action";
export interface ForeignKey {
  table: string;
  column: string;
  onDelete: OnDelete;
  /** Constraint name, so a later `drop constraint` can remove it. */
  name: string;
}
export interface Column {
  name: string;
  type: string;
  referencesProfiles: boolean;
  fk?: ForeignKey;
}
export type Schema = Map<string, Map<string, Column>>;

/** Remove comments and dollar-quoted bodies (functions, DO blocks). */
function stripNoise(sql: string): string {
  return sql
    .replace(/\$([a-z_]*)\$[\s\S]*?\$\1\$/gi, "''")
    .replace(/--[^\n]*/g, "")
    .replace(/\/\*[\s\S]*?\*\//g, "");
}

/** Split on commas that are not inside parentheses. */
function splitTopLevel(body: string): string[] {
  const parts: string[] = [];
  let depth = 0, cur = "";
  for (const ch of body) {
    if (ch === "(") depth++;
    if (ch === ")") depth--;
    if (ch === "," && depth === 0) {
      parts.push(cur);
      cur = "";
    } else cur += ch;
  }
  if (cur.trim()) parts.push(cur);
  return parts;
}

const unq = (s: string) => s.replace(/"/g, "").replace(/^public\./i, "").toLowerCase();
const CONSTRAINT_WORDS = new Set(["constraint", "primary", "unique", "foreign", "check", "exclude", "like"]);

/** `references <table>(<col>) [on update ...] [on delete ...]`, or null. */
function parseReference(text: string, name: string): ForeignKey | null {
  const m =
    /references\s+((?:"?public"?\.)?"?[a-z_][a-z0-9_]*"?)\s*(?:\(\s*"?(\w+)"?\s*\))?((?:\s+(?:on\s+(?:update|delete)\s+(?:cascade|set\s+null|set\s+default|restrict|no\s+action)|match\s+\w+|deferrable|not\s+deferrable|initially\s+\w+))*)/i
      .exec(text);
  if (!m) return null;
  const del = /on\s+delete\s+(cascade|set\s+null|set\s+default|restrict|no\s+action)/i.exec(m[3] ?? "");
  return {
    table: unq(m[1]),
    column: (m[2] ?? "id").toLowerCase(),
    onDelete: (del ? del[1].toLowerCase().replace(/\s+/g, " ") : "no action") as OnDelete,
    name,
  };
}

function withFk(c: Column, fk: ForeignKey | null): Column {
  if (fk) c.fk = fk;
  else delete c.fk;
  c.referencesProfiles = fk?.table === "profiles" && fk.column === "id";
  return c;
}

function parseColumn(def: string, table: string): Column | null {
  const m = /^\s*("?[a-z_][a-z0-9_]*"?)\s+([a-z][a-z0-9_ ]*?(?:\[\])?)(?=\s|$|\()/i.exec(def);
  if (!m || CONSTRAINT_WORDS.has(m[1].toLowerCase())) return null;
  const name = unq(m[1]);
  const named = /\bconstraint\s+"?(\w+)"?\s+references\b/i.exec(def);
  const fk = parseReference(def, named ? named[1].toLowerCase() : `${table}_${name}_fkey`);
  return withFk({ name, type: m[2].trim().split(/\s+/)[0].toLowerCase(), referencesProfiles: false }, fk);
}

/** `[constraint <name>] foreign key (<col>) references ...` (table level). */
function parseTableFk(def: string, table: string): { column: string; fk: ForeignKey } | null {
  const m = /^\s*(?:constraint\s+"?(\w+)"?\s+)?foreign\s+key\s*\(\s*"?(\w+)"?\s*\)\s*([\s\S]*)$/i.exec(def);
  if (!m) return null;
  const column = m[2].toLowerCase();
  const fk = parseReference(m[3], m[1] ? m[1].toLowerCase() : `${table}_${column}_fkey`);
  return fk ? { column, fk } : null;
}

export async function loadSchema(): Promise<Schema> {
  const files: string[] = [];
  for await (const e of Deno.readDir(MIGRATIONS)) if (e.name.endsWith(".sql")) files.push(e.name);
  files.sort();
  const schema: Schema = new Map();
  const TBL = String.raw`(?:if\s+(?:not\s+)?exists\s+)?(?:only\s+)?((?:"?public"?\.)?"?[a-z_][a-z0-9_]*"?)`;
  for (const f of files) {
    const sql = stripNoise(await Deno.readTextFile(new URL(f, MIGRATIONS)));
    for (const stmt of sql.split(";")) {
      const s = stmt.trim();
      let m: RegExpExecArray | null;
      if ((m = new RegExp(String.raw`^create\s+table\s+${TBL}\s*\(([\s\S]*)\)`, "i").exec(s))) {
        if (/^\s*(storage|auth)\./i.test(m[1])) continue;
        const table = unq(m[1]);
        // `create table if not exists` on an existing table is a no-op.
        if (schema.has(table) && /^create\s+table\s+if\s+not\s+exists/i.test(s)) continue;
        const cols = new Map<string, Column>();
        const defs = splitTopLevel(m[2]);
        for (const def of defs) {
          const c = parseColumn(def, table);
          if (c) cols.set(c.name, c);
        }
        for (const def of defs) {
          const t = parseTableFk(def, table);
          const c = t && cols.get(t.column);
          if (t && c) withFk(c, t.fk);
        }
        schema.set(table, cols);
      } else if ((m = new RegExp(String.raw`^drop\s+table\s+${TBL}`, "i").exec(s))) {
        schema.delete(unq(m[1]));
      } else if ((m = new RegExp(String.raw`^alter\s+table\s+${TBL}\s+([\s\S]*)$`, "i").exec(s))) {
        const table = unq(m[1]);
        const cols = schema.get(table);
        if (!cols) continue;
        const rename = /^rename\s+column\s+"?(\w+)"?\s+to\s+"?(\w+)"?/i.exec(m[2]);
        if (rename) {
          const c = cols.get(rename[1].toLowerCase());
          if (c) {
            cols.delete(c.name);
            cols.set(rename[2].toLowerCase(), { ...c, name: rename[2].toLowerCase() });
          }
          continue;
        }
        for (const action of splitTopLevel(m[2])) {
          const add = /^\s*add\s+column\s+(?:if\s+not\s+exists\s+)?([\s\S]*)$/i.exec(action);
          const drop = /^\s*drop\s+column\s+(?:if\s+exists\s+)?"?(\w+)"?/i.exec(action);
          const dropCon = /^\s*drop\s+constraint\s+(?:if\s+exists\s+)?"?(\w+)"?/i.exec(action);
          const addCon = /^\s*add\s+([\s\S]*)$/i.exec(action);
          const tableFk = addCon && parseTableFk(addCon[1], table);
          if (add) {
            const c = parseColumn(add[1], table);
            // `add column if not exists` keeps an existing column as is.
            if (c && !(cols.has(c.name) && /if\s+not\s+exists/i.test(action))) cols.set(c.name, c);
          } else if (drop) cols.delete(drop[1].toLowerCase());
          else if (dropCon) {
            for (const c of cols.values()) if (c.fk?.name === dropCon[1].toLowerCase()) withFk(c, null);
          } else if (tableFk) {
            const c = cols.get(tableFk.column);
            if (c) withFk(c, tableFk.fk);
          }
        }
      }
    }
  }
  return schema;
}

/** Text `*_id` columns whose name looks like a user id but that never hold
 *  one, with the reason. Kept tiny on purpose: everything else that matches
 *  the naming rule is treated as an account id. Mirrored in
 *  backend/tests/sql/account_delete_coverage.sql. */
export const NOT_ACCOUNT_IDS: Record<string, string> = {
  "cadence_outcome_events.client_event_id": "client-generated dedup key for one event (20260909162838)",
};

/** Text columns that can hold a profile id (profile ids are Rork `sub` strings). */
export function userColumns(schema: Schema): Array<{ table: string; column: string }> {
  const out: Array<{ table: string; column: string }> = [];
  for (const [table, cols] of schema) {
    for (const c of cols.values()) {
      if (NOT_ACCOUNT_IDS[`${table}.${c.name}`] && !c.referencesProfiles) continue;
      const named = /(_id|_by)$|^user_[ab]$/.test(c.name);
      if (table === "profiles" && c.name === "id") out.push({ table, column: c.name });
      else if (c.referencesProfiles || (c.type === "text" && named)) out.push({ table, column: c.name });
    }
  }
  return out;
}

// ── Fake database ─────────────────────────────────────────────────────

export interface Op {
  op: "select" | "delete" | "update";
  table: string;
}

function matches(row: Row, where: Where): boolean {
  if ("cols" in where) return where.cols.some((c) => row[c] === where.eq);
  if ("in" in where) return where.in.includes(row[where.col] as string);
  if ("like" in where) {
    const re = new RegExp("^" + where.like.split("%").map((p) => p.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join(".*") + "$");
    return typeof row[where.col] === "string" && re.test(row[where.col] as string);
  }
  return row[where.col] === where.eq;
}

export class FakeDb implements Db {
  tables = new Map<string, Row[]>();
  log: Op[] = [];
  /** `"<op>:<table>"` keys that fail with a database error. */
  faults = new Set<string>();

  constructor(readonly schema: Schema) {
    for (const t of schema.keys()) this.tables.set(t, []);
  }

  insert(table: string, row: Row) {
    this.check(table, Object.keys(row));
    this.tables.get(table)!.push({ ...row });
  }

  rows(table: string): Row[] {
    return this.tables.get(table) ?? [];
  }

  private check(table: string, cols: string[]) {
    const t = this.schema.get(table);
    if (!t) throw new Error(`relation "public.${table}" does not exist`);
    for (const c of cols) if (!t.has(c)) throw new Error(`column ${table}.${c} does not exist`);
  }

  private whereCols(where: Where): string[] {
    return "cols" in where ? where.cols : [where.col];
  }

  private enter(op: Op["op"], table: string, cols: string[]) {
    this.log.push({ op, table });
    if (this.faults.has(`${op}:${table}`)) throw new Error(`injected fault on ${op} ${table}`);
    this.check(table, cols);
  }

  select(table: string, column: string, where: Where, opts?: { notNull?: string }): Promise<Row[]> {
    try {
      this.enter("select", table, [column, ...this.whereCols(where), ...(opts?.notNull ? [opts.notNull] : [])]);
    } catch (e) {
      return Promise.reject(e);
    }
    const out = this.rows(table)
      .filter((r) => matches(r, where))
      .filter((r) => !opts?.notNull || r[opts.notNull] != null)
      .map((r) => ({ [column]: r[column] }));
    return Promise.resolve(out);
  }

  delete(table: string, where: Where): Promise<void> {
    try {
      this.enter("delete", table, this.whereCols(where));
    } catch (e) {
      return Promise.reject(e);
    }
    // One statement is atomic: a foreign key that blocks the delete
    // (NO ACTION / RESTRICT) leaves every table as it was.
    const snapshot = new Map([...this.tables].map(([t, rs]) => [t, rs.map((r) => ({ ...r }))]));
    try {
      this.deleteRows(table, (r) => matches(r, where));
    } catch (e) {
      this.tables = snapshot;
      return Promise.reject(e);
    }
    return Promise.resolve();
  }

  /** Delete rows and apply each referencing foreign key's ON DELETE action,
   *  exactly as the migrations declare it (nothing is assumed to cascade). */
  private deleteRows(table: string, pick: (r: Row) => boolean) {
    const gone = this.rows(table).filter(pick);
    if (gone.length === 0) return;
    this.tables.set(table, this.rows(table).filter((r) => !pick(r)));
    for (const [child, cols] of this.schema) {
      for (const c of cols.values()) {
        if (c.fk?.table !== table) continue;
        const keys = new Set<unknown>(gone.map((r) => r[c.fk!.column]).filter((v) => v != null));
        if (keys.size === 0) continue;
        const refs = (r: Row) => keys.has(r[c.name]);
        if (!this.rows(child).some(refs)) continue;
        if (c.fk.onDelete === "cascade") this.deleteRows(child, refs);
        else if (c.fk.onDelete === "set null") {
          for (const r of this.rows(child)) if (refs(r)) r[c.name] = null;
        } else {
          throw new Error(
            `update or delete on table "${table}" violates foreign key constraint "${c.fk.name}" on table "${child}"`,
          );
        }
      }
    }
  }

  update(table: string, patch: Row, where: Where): Promise<void> {
    try {
      this.enter("update", table, [...Object.keys(patch), ...this.whereCols(where)]);
    } catch (e) {
      return Promise.reject(e);
    }
    for (const r of this.rows(table)) if (matches(r, where)) Object.assign(r, patch);
    return Promise.resolve();
  }
}

// ── Fake storage ──────────────────────────────────────────────────────

export class FakeStorage implements Storage {
  buckets = new Map<string, Set<string>>();
  /** Buckets whose `remove` fails. */
  faults = new Set<string>();

  put(bucket: string, path: string) {
    if (!this.buckets.has(bucket)) this.buckets.set(bucket, new Set());
    this.buckets.get(bucket)!.add(path);
  }

  objects(bucket: string): string[] {
    return [...(this.buckets.get(bucket) ?? [])].sort();
  }

  list(bucket: string, folder: string, limit: number): Promise<string[]> {
    const names = this.objects(bucket)
      .filter((p) => p.startsWith(`${folder}/`) && !p.slice(folder.length + 1).includes("/"))
      .map((p) => p.slice(folder.length + 1));
    return Promise.resolve(names.slice(0, limit));
  }

  remove(bucket: string, paths: string[]): Promise<void> {
    if (this.faults.has(bucket)) return Promise.reject(new Error(`injected storage fault on ${bucket}`));
    for (const p of paths) this.buckets.get(bucket)?.delete(p);
    return Promise.resolve();
  }
}

/** Buckets created by the migrations (`insert into storage.buckets`). */
export async function loadBuckets(): Promise<string[]> {
  const out = new Set<string>();
  for await (const e of Deno.readDir(MIGRATIONS)) {
    if (!e.name.endsWith(".sql")) continue;
    const sql = stripNoise(await Deno.readTextFile(new URL(e.name, MIGRATIONS)));
    const re = /insert\s+into\s+storage\.buckets\s*\([^)]*\)\s*values\s*([\s\S]*?)(?:on\s+conflict|;|$)/gi;
    for (const m of sql.matchAll(re)) {
      for (const tuple of m[1].matchAll(/\(\s*'([^']+)'/g)) out.add(tuple[1]);
    }
  }
  return [...out].sort();
}
