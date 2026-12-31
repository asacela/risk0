---
name: merge-approval
description: Decide whether a PR/MR (or my current branch) can be approved and merged right now. Combines its live condition (conflicts, CI, reviews, unresolved threads, draft, verification) with the /cr findings graded blocker / must-fix / should-fix / nit, scores the risk 0–100 and gives one verdict. Read-only. Use for /merge-approval 612, "can this merge", "is this approvable", "is PR 612 ready", "merge readiness".
argument-hint: "[PR#/MR! | PR/MR URL]   (none = my current branch's PR, else the branch vs main)"
---

# /merge-approval

Read `$RISK0/.claude/skills/WORKFLOW.md` first (Findings, Quality bars, Host commands, output shape).

**Read-only.** Never approve, request changes, merge, post, push or resolve threads. The verdict is the deliverable. Offer the next command (`/fix`, `/groom`, `/cr-on-pr`, `/push`) and stop.

## 1. Target

`$ARGUMENTS` is a PR number or URL. None: find the current branch's PR ("PR for a branch"). No PR: the branch vs `main`, and the condition checks that need a PR count as **Not yet a PR** (a blocker for merge, not for the code verdict). Record the head SHA: every result below is about that SHA.

## 2. Condition (live state)

Run in parallel ("PR merge state" and "Unresolved review threads" in WORKFLOW.md → Host commands):

| Check | Blocker when |
|---|---|
| Draft | it's a draft |
| Conflicts / merge state | conflicts with the base, or the base branch protection says it's blocked (`mergeStateStatus` `DIRTY`/`BLOCKED`, GitLab `detailed_merge_status` not `mergeable`) |
| CI | a required check failed. Pending counts as **wait**, not blocker. A failure that also fails on `main` ("Failed CI on `main`") is noted, still a blocker |
| Reviews | changes requested and not re-reviewed, or required approvals missing |
| Unresolved threads | any unresolved thread a human left whose point still holds at the head SHA (grade it with the findings in step 3) |
| Behind base | only a blocker when branch protection requires up-to-date; otherwise a note |
| Verification (Quality bars §2–3) | the change needs real-shape or device verification and the plan's `## Verification` (or the PR body) shows none ran and Alec hasn't waived it. No plan file: check the PR body; nothing there is a blocker for data, payload, config or mobile changes |

## 3. Findings (from /cr)

Reuse before re-running:

1. A `/cr` or `/cr-on-pr` result **at this head SHA** in this conversation, or a review posted on the PR pinned to this SHA (`commit_id`) with the `Must fix: N · Should fix: N` body line: take its findings as they are.
2. Otherwise run `/cr` → **Review** (`$RISK0/.claude/skills/cr/SKILL.md`) on the PR diff at the head SHA as written, both passes in parallel, without presenting its block separately.
3. Add the unresolved human threads from step 2, graded the same way, de-duplicated against the review (same spot and problem → one finding).

Grade with `/cr` → **Review** step 2. A finding on code behind a feature flag that's off, or in a manual script that fails safely, is at most should-fix. A should-fix from a prior review that is still open stays a should-fix: it never blocks.

## 4. Risk score (0–100)

Add up, cap at 100:

| Item | Points |
|---|---|
| Each blocker (step 2) | 30 |
| Each must-fix | 25 |
| Each should-fix | 5 (max 20) |
| Nits | 0 |
| Blast radius: migration or schema, money or payouts, auth or permissions, data written to existing rows | +10 each kind (max 20) |
| Ships to devices and needs a new native build | +10 |
| Diff over 400 changed lines (excluding lockfiles, snapshots, generated) | +10 |
| Changed logic with no test added or touched | +10 (when not already a must-fix) |

Bands: **0–14 low · 15–39 medium · 40+ high.** Say which items made the score, so it can be argued with.

## 5. Verdict

The first rule that matches wins:

| Verdict | When | Next |
|---|---|---|
| **Blocked** | any blocker | the one action that clears the first blocker (rebase, `/fix` the CI failure, ask for re-review) |
| **Changes needed** | any must-fix | `/fix` or `/groom`; for a teammate's PR, `/cr-on-pr` (comment only, memory: never fix their branch) |
| **Wait** | only pending CI or a pending required review | what it's waiting on |
| **Approve with comments** | should-fixes only, risk below 40 | post the should-fixes (`/cr-on-pr`) and approve |
| **Approve, merge with care** | no findings above nit, risk 40+ (blast radius alone) | approve; name what to watch after deploy (the job, the migration, the metric) |
| **Approve** | nothing above nit, risk below 40 | approve and merge |

"Approve" here is advice to Alec. This command doesn't press the button.

## 6. Report

Above the tldr divider:

```
Merge approval — PR #<n> @ <short sha>: <Verdict>   Risk <score>/100 (<band>)
Blockers (N)
1. <check> — <what's wrong> → <what clears it>
Must fix (N)
1. [ponytail|thermo|both|reviewer] /abs/path/file.ts:42 — <problem> → <fix>
Should fix (N)
1. [...] /abs/path/file.ts:10 — <problem> → <fix>
Nits: N
Score: <item> +<pts>, <item> +<pts>, …
Next: <one action>
```

Empty section: `none`. Paths absolute (root `AGENTS.md`). Name the source of the findings (reused review at `<sha>`, or a fresh `/cr`). If the head SHA moved while you worked, say the verdict is for the older SHA.
