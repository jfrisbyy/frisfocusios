#!/usr/bin/env python3
"""Exit 0 only if every occurrence of SYMBOL in FILE sits inside an `#if DEBUG` block.
   python3 scripts/verify/check_debug_only.py <file.swift> <symbol>
A symbol that does not occur at all also fails, so a rename can't pass silently."""
import re, sys
path, sym = sys.argv[1], sys.argv[2]
depth_stack, hits, bad = [], 0, []
for n, line in enumerate(open(path, encoding="utf-8"), 1):
    s = line.strip()
    if s.startswith("#if"): depth_stack.append(bool(re.match(r"#if\s+DEBUG\b", s)))
    elif s.startswith("#else") and depth_stack: depth_stack[-1] = False if depth_stack[-1] else depth_stack[-1]
    elif s.startswith("#endif") and depth_stack: depth_stack.pop()
    elif re.search(rf"\b{re.escape(sym)}\b", line):
        hits += 1
        if not any(depth_stack): bad.append(n)
if hits == 0: print(f"{sym} not found in {path}"); sys.exit(1)
if bad: print(f"{sym} outside #if DEBUG at lines {bad}"); sys.exit(1)
print(f"{sym}: {hits} use(s), all DEBUG-only")
