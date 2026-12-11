# Workers — Agent Guide

Rules for the agent taskforce in `workers/<repo>/<role>/`: headless Claude sessions started by launchd, plus the playbooks they follow. The root [`AGENTS.md`](../AGENTS.md) still applies. Each repo's roster, org chart and queue are in its index ([`stic/README.md`](stic/README.md)).

## Roles
- A **role** is a folder (`eng-mgr/`, `dev-eng/`, `test-eng/`) that owns one kind of outcome. Its README row says what it owns. Add a role only when a new kind of outcome has no owner; add a job to an existing role first.
- **eng-mgr** decides and reports: triage, the build judgment, the daily briefing. It never builds or edits code.
- **dev-eng** turns a queued ticket into a PR. It never merges.
- **test-eng** proves a PR does what was asked and comments. It never approves, requests changes or merges.
- Alec approves proposals, overrules decisions and merges. Nothing reaches `main` without him.

## Jobs
- One job = one `job.plist` (launchd template, `__RISK0__`/`__HOME__` placeholders) + a `run.sh` that runs **one skill** with a narrow `--allowedTools` list. Never auto mode, never bypass permissions, never cron.
- **Never ask a question.** When unsure, skip the item and say why in the report or result. A question that only Alec can answer goes in `judgment.questions` or `result.needs_alec`.
- Every run leaves a record a person can read without opening logs: a report file (`toolbox/journal/<job>-latest.md`, line 1 a status line, ⚠️ when something needs Alec) or a task `result`. Write it even when the run failed.
- Logs go to `~/Library/Logs/<job>.log`. A run that can hang gets a timeout (`perl -e 'alarm N; exec @ARGV'`).
- Scheduled jobs use `StartCalendarInterval` or `StartInterval`; queue-driven jobs use `QueueDirectories` on `queue/<role>/` and take one task per run.

## Handoffs
- Roles hand work over **only through the queue**: a task file matching `<repo>/task.schema.json`, written by `<repo>/queue.py`. Never start another role's session, and never hand-edit a task file.
- To change what a task carries, change the schema first, then `queue.py` and its `selftest`, then the producers and consumers (the job prompts and the daily briefing) in the same change.
- Never put a `.gitkeep` or any other file in a watched `queue/<role>/` folder: launchd would start the job forever. The queue is personal state and is gitignored.
- Each decision names the rule that made it (`judgment.rule`). Decisions follow the role's judgment playbook (stic: [`eng-mgr/build-judgment.md`](stic/eng-mgr/build-judgment.md)), not ad-hoc taste.

## Getting better
- Workers don't edit their own prompts, playbooks, judgment rules or allowed tools from a scheduled run. They report: skipped items, failures, and Alec's overrules (approve/decline notes).
- Alec, or a session he starts, turns those into changes: a playbook or rule edit, a tighter or wider `--allowedTools`, and a case in `.claude/evals/` so the same mistake is caught next time. The nightly `evals` job (`/evals`) judges each workflow and skill on the day's real work and proposes these changes in `toolbox/journal/evals/<date>.md`, and its Sunday fixture run catches drift.

## Adding a job
1. `workers/<repo>/<role>/<job>/job.plist` + `run.sh` (copy the closest existing job), header comment: what, when, install, run now, log.
2. Queue-driven: the role is in the schema's `role` enum and `queue.py`'s `ROLES`.
3. `bash workers/<repo>/install.sh <job>`, then run it once by hand and read the log.
4. Add its row to the repo's README (roles table, handoffs table) and to the root `README.md` Workers table.
