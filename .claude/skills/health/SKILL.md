---
name: health
description: Full-stack health check of a repo's live system — one agent per layer (web, backend, jobs, database, infra, third parties, mobile, CI/deploys) reads errors, latency, backlogs, load and blind spots since the last run, then rates each layer, files a ticket for each new serious finding and publishes a private report page. Read-only apart from those tickets. Use for /health, "how healthy is the stack", "check prod health", "anything broken or slow", "full-stack check".
argument-hint: "[repo] [since: 6h | 2d | ISO time]"
---

# /health

Read `$RISK0/.claude/skills/WORKFLOW.md` first (Repo config, Tickets). This skill is generic: every fact about a repo's stack (projects, services, commands, limits, ticket parents) lives in that repo's **health guide**, the file named by `health.guide` in its `.risk0.json`. Nothing repo-specific belongs here.

Runs by hand or headless from launchd (`$RISK0/workers/<repo>/eng-mgr/health/run.sh`). It may run with no one watching, so **never ask a question**: skip what you can't do and report it.

## Rules (whole run)
- **Read-only.** The only writes are: the report page, the state file, files in the scratchpad, and tickets through `/create-issue` (step 6). Never change config, data, deployments, alerts or tickets that already exist.
- gcloud: only `list`, `describe`, `read` and `auth print-access-token`. HTTP calls: `GET` only (the guide's metric helper is GET-only).
- Database: only the guide's read-only connection (`default_transaction_read_only=on`, `statement_timeout=5s`), only stats views and counts, never row contents. Stop any proxy you started before finishing.
- Observability numbers come only from the production project the guide names. Any other project makes that source `unk`.
- A source that fails is `unk` with the reason. It never stops the run and is never reported as `good`.

## 1. Repo and window
- `repo` argument, else every `$RISK0/repositories/<repo>/.risk0.json` that has a `health` block. None: say "no repo has a health guide" and stop.
- State file: `$RISK0/toolbox/journal/health-<repo>.json`.
- Window `to` = now. `from` = the `since` argument (a duration back from now, or a timestamp), else **exactly the state file's `ranAt`**, else 24h ago (first run only). Never widen it to 24h because the last run was recent. Cap it at 7 days. `{W}` = the window in whole hours, rounded up, minimum 1: metric queries look back `{W}` hours even when the window is shorter, while counts and "new" findings use `from`.
- Baseline: the 7 days before `from`, scaled to the window's length, for "double the baseline" comparisons.

## 2. Guide
Read `health.guide` (relative to the repo's main checkout). It holds: shared facts, access checks, limits, and one section per layer (`### <layer>`), each with what to read, sub-skills, and gaps to verify. Missing file: say so and stop.

## 3. Access checks
Run every check in the guide's *Access checks* table, in parallel. Keep each result (ok, or the failure line) to pass to the layers.

## 4. Layer agents
Dispatch **one `Agent` per layer section, all in one message** (`subagent_type: general-purpose`, `model: sonnet`). Each prompt contains, in this order:
1. "You are the `<layer>` agent of a read-only health check for `<repo>`. Never write, change or file anything. Never ask a question."
2. The guide's absolute path, and "Read its *Shared facts*, *Limits* and `### <layer>` sections first and do everything that section lists."
3. The window (`from`, `to`, `{W}`) and baseline, the access-check results, and that layer's findings from the previous run (from the state file) so it can say what changed.
4. The rules above.
5. The output contract below, and "Reply with that JSON object and nothing else."

**Output contract** (one JSON object):
```json
{ "layer": "<name>", "status": "good|warn|bad|unk", "summary": "<one line, numbers included>",
  "headline": "<the one fact that matters, max 28 chars, e.g. \"CPU over 90% for 12 h\" or \"All running\">",
  "note": "<one supporting line, max 60 chars, e.g. \"63 of 80 connections · 6 orders open over 12 h\">",
  "findings": [{ "id": "<layer>:<source>:<subject>", "severity": "bad|warn", "title": "<plain words>",
                 "evidence": "<numbers, window, limit crossed>", "link": "<console, PostHog or run URL, or empty>", "source": "<name>" }],
  "gaps": [{ "gap": "<blind spot>", "closedBy": "<ticket key>", "verified": true }],
  "sources": [{ "name": "<source>", "read": true, "note": "<empty, or why not / what it showed>" }] }
```
`id` must be the same on every run for the same problem: no counts, times or random parts in it (e.g. `jobs:scheduler:<job name>`, `backend:posthog:<issue id>`, `db:cpu:<instance>`). `status` is `good` only when every source was read and nothing crossed a limit; any unread source makes it at best `unk`.

A reply that isn't valid JSON: re-ask that agent once for the JSON only; still invalid, set the layer `unk` with "agent reply unreadable".

## 5. Merge and rate
- Verdict = the worst layer status (`bad` > `warn` > `unk` > `good`).
- Each finding gets `state`: **new** (id not in the previous run), **ongoing** (it was), and each previous finding missing now is **resolved**.
- Rank findings: `bad` before `warn`, new before ongoing, then by users or volume affected.

## 6. Tickets (the one write)
For each `bad` finding, most impact first, at most **3 new tickets per run**:
0. **Check it first.** For a `new` finding, re-run the one command or query behind its number yourself. If it doesn't hold up (a wrong aggregation, a test account, a one-off), drop it to `warn` with a note, and fix the guide if a command in it was wrong. Findings that already have a ticket skip this.
1. If a layer's `gaps[].closedBy` ticket already covers the finding (e.g. a missing log sink that the sink ticket rebuilds), attach that key and skip. If the state file's `tickets[<id>]` names a ticket, `getJiraIssue` (or `gh issue view`) it. Still open: attach that key to the finding and skip. Done or closed: file a new one.
2. Otherwise run `/create-issue` with: the parent from the guide's *Shared facts*; title = the finding's title in imperative form ("Bring database CPU on <instance> back under 90%"); description = the evidence, the window, the link, the layer summary and `Found by /health on <date time>`. Priority High.
3. Record `tickets[<id>] = <key>`. Findings from the same source with one likely cause (e.g. several scheduler jobs failing in one run) go in **one** ticket that lists each; record its key for every id it covers.

Findings past the cap are listed as "not filed (limit 3 per run)" and filed on the next run. `warn` findings get no ticket; the page shows a ready command for each: `/create-issue <title> — <evidence>`.

## 7. Page
1. Copy `$RISK0/.claude/skills/health/template.html` to the scratchpad as `health-<repo>.html`. Never edit the template on a run (design changes go in the template itself).
2. Replace `<!--BODY-->` with these blocks, in order, using only the template's classes (`<status>` is good | warn | bad | unk):
   - **Hero** `<section class="hero">`: `<p class="eyebrow"><span class="dot <verdict>"></span>` repo · window `from → to` (local time) · "first run" or "since <previous run time>"`</p>`; `<h1>` one sentence naming what needs action (or "All 8 layers healthy."); `<div class="counts">` chips: `<span class="chip bad">N bad</span>`, `chip warn`, `<span class="chip">N of 8 layers bad</span>`, `chip good` healthy count; then `<ul class="attention">`, one `<li>` per `bad` problem, **one row per ticket** (findings sharing a ticket become one row with a plural title): `<span class="dot bad"></span><div><b>title</b><small>layer</small></div>` + the ticket as `<a class="chip ticket" href="…">KEY</a>` or `<span class="chip pending">files next run</span>`. No bad findings: omit the list.
   - **Tiles** `<section><div class="sechead"><h2>Layers</h2><span>worst first</span></div><div class="tiles">`: one `<a class="tile" href="#layer-<name>" data-status="<status>">` per layer, worst status first: `<header><span class="dot <status>"></span><span><name></span><span>N findings</span></header><p class="metric"><headline></p><p class="note"><note></p>`.
   - **Findings by layer** `<section>` with sechead "Findings by layer", then `<div class="layers">`: one `<details class="layer" id="layer-<name>" data-status="<status>">` per layer in the same order, `open` when `bad`. `<summary>`: dot, `<b>name</b>`, `<span class="sum">summary</span>`, `<span class="tally">` with a `chip bad` and/or `chip warn` count. Inside `<div class="rows">`: one `<div class="row">` per finding, bad first: `<span class="chip <severity>">severity</span>`, `<div><h3>title</h3><p class="evidence">evidence</p></div>`, `<div class="links">` with `<a class="chip ticket">source</a>` when there's a link and the ticket chip (or `chip pending`); for a `warn` with no ticket, `<pre class="cmd">/create-issue <title></pre>` after the links. A `new` finding adds `<span class="chip new">new</span>` in its links. No findings: `<p class="clean">Nothing over a limit. <summary></p>`.
   - **Resolved since last run** (omit when empty): a sechead and a `<div class="gaps">` of `<div class="gap done"><span class="mark"></span><span>title <small>layer</small></span>ticket chip</div>`.
   - **Blind spots** sechead with "<closed> of <total> closed", then `<div class="gaps">`: `<div class="bar"><i style="width:<pct>%"></i></div>` and one `<div class="gap">` (add `done` when verified) per gap: `<span class="mark"></span><span>gap <small>layer</small></span>` + closedBy ticket chip.
   - **Sources** `<details class="sources"><summary>Sources: N read, M not read</summary>` with a `<div class="scroll">` table *Layer · Source · Read · Note* (Read as `chip good` "read" or `chip` "not read").
   - `<footer>` "Read-only check. Runs <schedule from the guide or 'by hand'>; each window starts at the previous run."
3. Escape every value from a source (`&`, `<`, `>`, `"`). Publish with the Artifact tool, privately, `icon: "pulse"` on the first publish, a one-sentence `description`. Republish to the URL in the state file's `artifactUrl`: read it first with `action: "read"`, then publish with `url` set to it. Publish a new page only when there is no URL yet or the read says it no longer exists, and say so in the reply.

## 8. State
Write `health-<repo>.json` (overwrite):
```json
{ "ranAt": "<ISO with offset>", "window": { "from": "…", "to": "…" }, "verdict": "…", "artifactUrl": "…",
  "layers": [{ "name": "…", "status": "…", "summary": "…", "headline": "…", "note": "…" }],
  "findings": [{ "id": "…", "layer": "…", "severity": "…", "title": "…", "evidence": "…", "link": "…", "state": "new|ongoing", "ticket": "<key or null>" }],
  "resolved": [{ "id": "…", "title": "…", "ticket": "…" }],
  "tickets": { "<id>": "<key>" } }
```
Keep `tickets` entries from earlier runs (that's how duplicates are avoided). `/daily` reads this file.

## 9. Reply
Verdict, each `bad` finding with its ticket, the `unk` sources, and the page link. Nothing else.
