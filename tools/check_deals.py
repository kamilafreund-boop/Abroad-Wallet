#!/usr/bin/env python3
"""Checks PlaceData/deals.json before it's committed. The app downloads this file every day,
so a broken file must never reach main. Exit code 0 = good."""
import json, re, sys, os

path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "PlaceData", "deals.json")
errors = []
try:
    d = json.load(open(path, encoding="utf-8"))
except Exception as e:
    print(f"not valid JSON: {e}"); sys.exit(1)

def need(cond, msg):
    if not cond: errors.append(msg)

need(isinstance(d, dict), "top level must be an object")
need(re.fullmatch(r"\d{4}-\d{2}-\d{2}", str(d.get("verified", ""))), "verified must be YYYY-MM-DD")
cities = {f[:-5] for f in os.listdir(os.path.join(os.path.dirname(path))) if f.endswith(".json") and f not in ("deals.json", "index.json")}

for i, c in enumerate(d.get("countries", [])):
    for k in ("country", "title", "detail", "source"):
        need(isinstance(c.get(k), str) and c[k].strip(), f"countries[{i}] needs {k}")
    need(str(c.get("source", "")).startswith("https://"), f"countries[{i}] source must be https")

ids = set()
places = d.get("places", [])
need(len(places) >= 10, "places list looks too short; refusing to publish")
for i, p in enumerate(places):
    tag = p.get("id", f"places[{i}]")
    need(isinstance(p.get("id"), str) and p["id"], f"{tag}: needs id")
    need(p.get("id") not in ids, f"{tag}: duplicate id"); ids.add(p.get("id"))
    need(p.get("city") or p.get("country"), f"{tag}: needs city or country")
    if p.get("city"): need(p["city"] in cities, f"{tag}: unknown city {p['city']}")
    need(isinstance(p.get("match"), list) and p["match"] and all(isinstance(m, str) and m.strip("= ") for m in p["match"]), f"{tag}: needs match patterns")
    for k in ("title", "detail"):
        need(isinstance(p.get(k), str) and p[k].strip(), f"{tag}: needs {k}")
    need(str(p.get("source", "")).startswith("https://"), f"{tag}: source must be https")
    if "price" in p: need(isinstance(p["price"], (int, float)) and p["price"] >= 0, f"{tag}: bad price")
    for j, s in enumerate(p.get("free") or []):
        need(isinstance(s, dict), f"{tag}: free[{j}] must be an object"); 
        if not isinstance(s, dict): continue
        days = s.get("days", [])
        need(isinstance(days, list) and all(isinstance(x, int) and 0 <= x <= 6 for x in days), f"{tag}: free[{j}] days must be 0-6")
        need(isinstance(s.get("start"), int) and isinstance(s.get("end"), int) and 0 <= s["start"] < s["end"] <= 1440, f"{tag}: free[{j}] start/end in minutes")
        if "nth" in s: need(s["nth"] in (1, 2, 3, 4, -1), f"{tag}: free[{j}] nth must be 1-4 or -1")
        if "months" in s: need(all(isinstance(m, int) and 1 <= m <= 12 for m in s["months"]), f"{tag}: free[{j}] months 1-12")

if errors:
    print("\n".join(errors)); sys.exit(1)
print(f"ok: {len(places)} place deals, {len(d.get('countries', []))} country tips, verified {d.get('verified')}")
