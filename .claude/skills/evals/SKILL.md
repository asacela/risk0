---
name: evals
description: Nightly retrospective of the day's work. Judges each worker workflow and each meta skill it used, in the context of the task it served, against eight questions (what went right, wrong, gaps, coverage, rework, why and how to prevent it, inefficiency, how to optimize, including model choice), and folds in the fixture evals. Proposes fixes, never applies them. Use for /evals, /evals workers, /evals skills [name ...], "how did today go", "evaluate the skills", "what went wrong today", "retro".
---

# /evals

Judges how the day's work went at two levels, and asks the same eight questions at each:

- **Workflows** (`/evals workers`): each worker job that ran (`workers/<repo>/<role>/<job>/`) against its `run.sh` prompt, the playbook it follows and [`workers/AGENTS.md`](../../../workers/AGENTS.md). A chain of jobs (ops-feedback → build → reviewer) is also traced end to end, one ticket at a time.
- **Skills** (`/evals skills [name ...]`): each meta skill in `.claude/skills/`, judged **per invocation, in the context of the task it served** (a worker run, a `/build` that called it, or an interactive session), against its own `SKILL.md`. Plus its fixture cases in `.claude/evals/`.

No arguments means both. That is the nightly run (`workers/<repo>/eng-mgr/evals/`). The window is the last 24 hours (`--hours N` to change it).

**Read-only except the two report files.** Never edit a skill, playbook, judgment rule, prompt or allowed-tools list, even when the fix is obvious: propose it (workers/AGENTS.md → Getting better). Never ask a question; when the evidence is unclear, say so in the report.

## The eight questions

Answer each one for every workflow and every skill judged. Each answer cites evidence: a session id and timestamp, a log line, a task id, a PR or ticket link. With no evidence, write "nothing seen". Don't speculate.

1. **Went right**: outcomes delivered as the skill or playbook intended (a PR open with gates passed, a row triaged, a finding that was real).
2. **Went wrong**: failures, errors, wrong output, a decision Alec overruled, a finding that was false.
3. **Gaps**: something the skill or playbook doesn't cover, so the agent improvised, stopped or skipped; a tool it needed but wasn't allowed; a case nobody owns.
4. **Covered**: the required steps (the skill's steps, the playbook's stages, the ticket's Ops contract and Done when) ticked against what the run actually did. List what was skipped.
5. **Rework**: anything done twice. Signs: `/fix` after `/test` or `/cr`, a second `/push` on the same branch, a reviewer re-review with new findings, a failed task approved and re-run, the same command re-run, a follow-up from me that corrects ("no", "that's wrong", "actually", "you missed", "again").
6. **Why, and how to prevent it**: for each item in 2 and 5, the root cause in one line, then the smallest change that would have prevented it: a line in a skill, a playbook step, a judgment rule, an allowed tool, an eval case.
7. **Works, but not efficiently**: right outcome at too high a cost: dollars or minutes against similar runs, many turns, the same file read again and again, tool errors retried, a timeout, an Opus run doing mechanical work.
8. **Optimize**: concrete changes for speed or cost at the same quality: a weaker, faster model where the work was mechanical and passed (Sonnet or Haiku); a stronger one where judgment failed; lower effort; parallel agents; a step cut; a repeated lookup turned into a script in `toolbox/scripts/`.

## Gather

1. **Sessions:** `python3 $RISK0/toolbox/scripts/day-sessions.py --hours 24` prints one JSON line per session: `kind` (`worker`, `gate` for no-mistakes, `interactive`), cwd and branch (→ ticket), first prompt, skills used with args, tool errors, my follow-ups, cost, duration, models. Work from this. Open a transcript only for a session worth a closer look (failed, rework, an outlier cost), and then `grep` around the timestamps you need; never read a whole transcript.
2. **Worker records:**
   - The job logs: `~/Library/Logs/<job>.log`, the lines in the window only.
   - Their reports: `$RISK0/toolbox/journal/*-latest.md`.
   - The queue: `python3 $RISK0/workers/<repo>/queue.py list`, plus the task files in `queue/done/`, `failed/`, `proposed/` and `declined/` changed in the window. Their `result`, `judgment` and `history` hold my approve and decline notes, which are overrules.
3. **Shipping:** my PRs opened or updated in the window (`gh pr list --author @me --state all --search "updated:>=<date>"`), and per PR its commits and reviews (`gh pr view <n> --json commits,reviews,comments`). Count pushes and review rounds.
4. **Fixture evals:** `$RISK0/toolbox/journal/eval-latest.md` and the newest run under `$RISK0/.claude/evals/results/`. The nightly job runs `eval.sh` before this skill. When run by hand, don't run `eval.sh` (it costs money); report the last result and its date.
5. **Last report:** the previous `$RISK0/toolbox/journal/evals/<date>.md`. Mark a problem that is in its Top fixes again as **recurring**.

## workers

For each job that ran: did it follow its prompt and playbook? Did it break a workers/AGENTS.md rule (it asked a question, left no record, needed a tool it wasn't allowed)? Answer the eight questions. Then trace each ticket that moved through more than one role today: where it waited, where it bounced back, and who unblocked it.

## skills

For each meta skill used in the window (`/evals skills <name>` limits it), group its invocations. For each invocation, note the task it served and whether that task's outcome was good. Then answer the eight questions for the skill across its invocations, judged against its `SKILL.md`: did it do its steps, did it hand off to the right next skill, did it fit the task it was called for? Add its fixture result when it has cases. List skills with no use in the window on one line, with no judgment.

Plugin and repo skills (ponytail, superpowers, posthog, a repo's own `/ops-feedback`) are judged only by how a meta skill or worker used them; their own text is out of scope.

## Report

Write `$RISK0/toolbox/journal/evals/<YYYY-MM-DD>.md`:

- **Line 1:** `_Evals <date> · <N> workflows, <N> skills judged · <N> rework loops · fixtures <passed/failed/not run> · $<total cost of sessions in the window>_`. Prefix ⚠️ when a worker failed, a fixture failed, or a problem is recurring.
- **`## Top fixes`**: at most 5, ranked by what not fixing them costs. Each one gives the problem, the evidence, the proposed change (the file and what to change) and the eval case to add so it's caught next time.
- **`## Workflows`**: one `###` per workflow, with an eight-row table (question · answer · evidence), then the ticket traces.
- **`## Skills`**: one `###` per skill used, with the same table, then the unused list.
- **`## Model and cost`**: a table with columns job or skill · model · runs · $ · average minutes · suggestion.

Follow `toolbox/` link rules (toolbox/AGENTS.md): link files as `/`-rooted paths, and check that every link resolves.

Then overwrite `$RISK0/toolbox/journal/eval-latest.md` with line 1 plus ` → [report](/toolbox/journal/evals/<date>.md)`. `/daily` and the `daily.md` refresh show that line.

**Reply** (interactive runs only): line 1, the Top fixes, and the report path.
