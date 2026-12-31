#!/usr/bin/env python3
"""Fill template.html from fragment files and fail loudly on leftovers.
Usage: build.py --mast mast.html --sections sections.html --foot "Updated ..." --out daily.html
       build.py --example --out preview.html   (builds the sample in example.html, for design work)
mast.html: the inside of <header class="mast">. sections.html: all <details class="sec"> blocks. Shapes: example.html.
{{RISK0}} anywhere is replaced with the workspace path (copied commands must run in a shell where $RISK0 is unset)."""
import argparse, html, re, sys, pathlib

here = pathlib.Path(__file__).resolve().parent
risk0 = str(here.parents[2])  # .claude/skills/daily -> workspace root
# the Refresh button runs the daily-digest worker, whichever repo folder holds it; without one, plain /daily
job = next(iter(sorted(here.parents[2].glob("workers/*/eng-mgr/daily-digest/run.sh"))), None)
refresh = html.escape(f'bash "{job}"' if job else f'cd "{risk0}" && claude "/daily"')
ap = argparse.ArgumentParser()
ap.add_argument("--mast"); ap.add_argument("--sections"); ap.add_argument("--foot")
ap.add_argument("--example", action="store_true"); ap.add_argument("--out", required=True)
a = ap.parse_args()

if a.example:
    ex = (here / "example.html").read_text()
    mast, sections = ex.split("<!-- MAST -->", 1)[1].split("<!-- SECTIONS -->", 1)
    foot = a.foot or "Sample page · fake values"
else:
    if not (a.mast and a.sections and a.foot): ap.error("--mast, --sections and --foot are required (or --example)")
    mast, sections, foot = pathlib.Path(a.mast).read_text(), pathlib.Path(a.sections).read_text(), a.foot
out = (here / "template.html").read_text()
for k, v in (("{{MAST}}", mast), ("{{SECTIONS}}", sections), ("{{FOOT}}", foot), ("{{REFRESH}}", refresh), ("{{RISK0}}", risk0)):
    out = out.replace(k, v)

errs = []
if "{{" in out: errs.append("unfilled placeholder")
if out.count("<script>") != 1: errs.append("script count != 1")
if out.count('id="eyebrow"') != 1 or not re.search(r'id="eyebrow" data-updated="\d{4}-\d\d-\d\dT', out): errs.append("eyebrow missing data-updated ISO timestamp")
if out.count('id="spark"') != 1: errs.append("need exactly one #spark")
if out.count('class="vital ') != 4: errs.append("need exactly 4 .vital tiles")
if 'id="s-now"' not in out: errs.append("Now section (s-now) is required, even when empty")
if not a.example:
    for ex in ("example.com", "Example ", "ExampleError", "PROJ-"):
        if ex in out: errs.append("example text left: " + ex)
ids = re.findall(r'data-id="([^"]+)"', out)
if len(ids) != len(set(ids)): errs.append("duplicate data-id")
secs = re.findall(r'<details class="sec"[^>]*id="(s-[a-z]+)"', out)
if len(secs) != len(set(secs)): errs.append("duplicate section id")
order = ["s-now", "s-health", "s-questions", "s-agents", "s-notbuilding", "s-shipped", "s-flight", "s-jira", "s-slack", "s-src"]
if [s for s in order if s in secs] != [s for s in secs if s in order]: errs.append("sections out of order: " + " ".join(secs))
# every agent row and run tile is tagged with its worker type (eng-mgr, dev-eng, test-eng, ...)
for sid in ("s-agents", "s-notbuilding"):
    m = re.search(rf'<details class="sec"[^>]*id="{sid}".*?</details>', out, re.S)
    if not m: continue
    rows = m.group(0).split('<li data-who="bot"')[1:]  # split, not a regex: rows nest a .q list with its own </li>
    if any('class="role" data-role="' not in r for r in rows): errs.append(f"{sid}: agent row without a role tag")
    if re.search(r'<i class="\w+"(?![^>]*data-role=)[^>]*>', m.group(0)): errs.append(f"{sid}: run tile without data-role")
if errs:
    sys.exit("build failed: " + "; ".join(errs))
pathlib.Path(a.out).write_text(out)
print(f"ok {a.out}: {len(out)} bytes, sections {secs}, {len(ids)} todo items")
