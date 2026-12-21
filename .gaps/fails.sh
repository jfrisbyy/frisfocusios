#!/bin/bash
# usage: fails.sh <xcresult>
xcrun xcresulttool get test-results tests --path "$1" --format json | python3 -c '
import json,sys
d=json.load(sys.stdin)
def walk(n):
    if n.get("nodeType")=="Test Case" and n.get("result")!="Passed":
        print(n["name"])
        for c in n.get("children",[]):
            if c.get("nodeType")=="Failure Message": print("   ",c["name"][:400])
    for c in n.get("children",[]) or []: walk(c)
for n in d["testNodes"]: walk(n)'
