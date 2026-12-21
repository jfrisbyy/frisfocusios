"""Render backend/types.ts (supabase gen types format) from introspect.sql JSON output.
usage: python3 gen_types.py schema.json tail.ts > backend/types.ts"""
import json, sys
d = json.load(open(sys.argv[1])); tail = open(sys.argv[2]).read()
SHIM_ONLY = {"_test_as"}
STR = {"text","varchar","bpchar","uuid","date","time","timetz","timestamp","timestamptz","interval","citext","bytea","inet","cidr","macaddr","name","char","tsvector"}
NUM = {"int2","int4","int8","float4","float8","numeric","oid","money"}
enums = {e["name"] for e in (d.get("enums") or [])}
def ts(typ, elem=None):
    if elem: return ts(elem) + "[]" if ts(elem).isidentifier() or ts(elem) in ("Json",) else "(" + ts(elem) + ")[]"
    if typ.startswith("_"): return ts(typ[1:]) + "[]"
    if typ in STR: return "string"
    if typ in NUM: return "number"
    if typ == "bool": return "boolean"
    if typ in ("json","jsonb","record"): return "Json"
    if typ == "void": return "undefined"
    if typ in enums: return f'Database["public"]["Enums"]["{typ}"]'
    return "unknown"
out = []
w = out.append
w("""/* eslint-disable */
// AUTO-GENERATED — DO NOT EDIT
// Run migrations to regenerate.

export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.5"
  }
  public: {
    Tables: {""")
fks = {}
for f in d["fks"] or []:
    if f["refschema"] == "public": fks.setdefault(f["table"], []).append(f)
def tables(kind_ok):
    return [t for t in d["tables"] if t["kind"] in kind_ok]
for t in tables(("r","p")):
    w(f"      {t['name']}: {{")
    for section in ("Row","Insert","Update"):
        w(f"        {section}: {{")
        for c in t["cols"]:
            typ = ts(c["type"], c["elem"])
            if not c["notnull"]: typ += " | null"
            if section == "Row": w(f"          {c['name']}: {typ}"); continue
            if c["gen"] or (c["ident"] and False):
                w(f"          {c['name']}?: never"); continue
            opt = section == "Update" or c["hasdef"] or not c["notnull"] or c["ident"]
            w(f"          {c['name']}{'?' if opt else ''}: {typ}")
        w("        }")
    rels = sorted(fks.get(t["name"], []), key=lambda f: f["name"])
    if not rels: w("        Relationships: []")
    else:
        w("        Relationships: [")
        for f in rels:
            w("          {")
            w(f'            foreignKeyName: "{f["name"]}"')
            w("            columns: [" + ", ".join(f'"{c}"' for c in f["cols"]) + "]")
            w(f"            isOneToOne: {'true' if f['onetoone'] else 'false'}")
            w(f'            referencedRelation: "{f["ref"]}"')
            w("            referencedColumns: [" + ", ".join(f'"{c}"' for c in f["refcols"]) + "]")
            w("          },")
        w("        ]")
    w("      }")
w("    }")
w("    Views: {")
views = tables(("v","m"))
if not views: w("      [_ in never]: never")
w("    }")
w("    Functions: {")
by = {}
for f in d["funcs"] or []:
    if f["name"] in SHIM_ONLY or f["kind"] != "f": continue
    by.setdefault(f["name"], []).append(f)
def fn_parts(f):
    args = [a for a in (f["args"] or []) if a["mode"] in ("i","b","v")]
    outs = [a for a in (f["args"] or []) if a["mode"] in ("t","o","b")]
    nd = f["ndefaults"]
    if f["ret"] in ("trigger","event_trigger"):
        return "never", ["unknown"]
    if not args: A = "never"
    else:
        items = []
        for i, a in enumerate(args):
            opt = i >= len(args) - nd
            items.append(f"{a['name']}{'?' if opt else ''}: {ts(a['type'], a['elem'])}")
        A = "{ " + "; ".join(items) + " }"
    if outs and f["ret"] == "record":
        body = [f"{a['name']}: {ts(a['type'], a['elem'])}" for a in sorted(outs, key=lambda a: a["name"])]
        R = ["{"] + ["  " + b for b in body] + ["}" + ("[]" if f["retset"] else "")]
    elif f["retrel"]:
        R = [f'Database["public"]["Tables"]["{f["retrel"]}"]["Row"]' + ("[]" if f["retset"] else "")]
    else:
        r = ts(f["ret"], f["retelem"])
        R = [r + ("[]" if f["retset"] else "")]
    return A, R
for name in sorted(by):
    variants = [fn_parts(f) for f in by[name]]
    if len(variants) == 1:
        A, R = variants[0]
        line = f"      {name}: {{ Args: {A}; Returns: {R[0]} }}"
        if len(R) == 1 and len(line) <= 80: w(line); continue
        w(f"      {name}: {{")
        w(f"        Args: {A}")
        if len(R) == 1: w(f"        Returns: {R[0]}")
        else:
            w(f"        Returns: {R[0]}")
            for r in R[1:-1]: w("        " + r)
            w("        " + R[-1])
        w("      }")
    else:
        w(f"      {name}:")
        for A, R in variants:
            w(f"        | {{ Args: {A}; Returns: {' '.join(R)} }}")
w("    }")
w("    Enums: {")
if not enums: w("      [_ in never]: never")
for e in sorted(d.get("enums") or [], key=lambda e: e["name"]):
    w(f"      {e['name']}: " + " | ".join(f'"{v}"' for v in e["vals"]))
w("    }")
w("    CompositeTypes: {")
w("      [_ in never]: never")
w("    }")
w("  }")
w("}")
w("")
sys.stdout.write("\n".join(out) + "\n" + tail)
