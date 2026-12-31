---
name: test-drive
description: Run a PR's changed UI for real, on a real-world example from a read-only copy of prod data where one matters, to find bugs a static /cr review missed, then post the evidence, screenshots and statechart on the PR. Use for /test-drive 608, "test-drive this PR", "run this PR against prod data", "find what review missed".
argument-hint: "[PR#/MR! | PR/MR URL]   (none = the current branch's PR)"
---

# /test-drive

Read `$RISK0/.claude/skills/WORKFLOW.md` first (who wins, plan location, output shape, **Findings**, **PR visuals**). This builds on three skills; read the sections it names and run them as written:
- `/cr` → **Review**: the static review that is the baseline.
- `/test` step 2 (impacted tests) and step 4 (prod data).
- `/cr-on-pr` step 4: how to post.

`/cr` reads the code. `/test-drive` runs it, so it only reports what running the code shows. Alec has authorised posting for this command: post without asking. Never approve, request changes, merge, or resolve anyone's threads.

**Speed rules** (past runs took a median of 17 minutes, and most of that was bring-up and waiting):
- Start every slow thing in the background as soon as its inputs are known: servers, emulators, the simulator and its build, the prod proxy. Do the reading and planning while they come up.
- Wait with `Monitor` on a readiness check (a port, a health URL, a log line), capped at 5 minutes. Never use a foreground `sleep` or `until` loop.
- **A step that fails the same way twice is not tried a third time.** List it under Not tested and move on.
- `.env` files: read names only with `toolbox/scripts/env-check.sh`, never `cat`/`grep` them (the hook blocks that and costs a turn).

1. **Target.** `$ARGUMENTS`, else the PR for the current branch ("PR for a branch" in Host commands); none: ask. Get the author, branch, head SHA, the linked ticket and plan file if there is one, every existing review and comment, and the CI checks at the head SHA (`gh pr checks`).
2. **Decide what to drive.** Map the diff to apps by their `dir` (WORKFLOW.md → Repo config).
   - **No UI app touched** (backend only, or tests, docs, tooling): there is nothing to drive. The gate's Test step and CI cover it. Build or refresh the PR's Visuals comment (statechart only, WORKFLOW.md → PR visuals), reply in one line with its link, and stop.
   - Otherwise, list the user-facing flows the diff changes: screens, states, actions. These and nothing else get driven.
3. **Workspace, then start everything.** You need the PR's code checked out and runnable. Use the herdr worktree that already has the branch; if none has it, create one for the existing branch (WORKFLOW.md → Overrides) and run `/setup-worktree`. On an existing worktree, run only the config's `worktreeDoctor` and fix only what it flags. Check that the worktree is at the PR's head SHA; if Alec has local changes there, stop and say so. Never run it in the main checkout. Then start in the background at once:
   - the servers the flows need (`/up`);
   - for mobile: boot the simulator and install a build that has this SHA's JS. Run Maestro's driver preflight once with `MAESTRO_DRIVER_STARTUP_TIMEOUT=180000`. If the driver still doesn't come up, mobile screens go under Not tested; don't retry;
   - the prod proxy, if step 5 will use it.
   Migrate the local DB once. Roll back and re-apply only when the PR itself adds a migration.
4. **Baseline (what's already known).** Collect every finding already raised: on the PR (people, bots, an earlier `/cr-on-pr`) and in the gate's review (the PR body's no-mistakes section, or `no-mistakes axi logs` on my branch). Run `/cr` → **Review** on the PR diff only if neither exists, and don't post it. Everything in this baseline is excluded from what you post later.
5. **Prod data: only a real-world example the change is about.** Use it when the UI change reads differently on real data and you can name the example. Examples: a customer dashboard change, shown on a real customer with live orders; an admin change for one order, shown on that order. Pick 1–3 such entities (the one the ticket names, else the biggest or oddest real case) and copy only their rows plus the parent rows their foreign keys need, through `/test` step 4 sub-steps 1–4 (read-only, row caps, no secret or personal columns).
   - **Reuse first.** If this worktree's local DB already holds those entities (count their rows by id), skip the copy.
   - **Skip it** when real data wouldn't change what the screen shows (layout, copy, navigation, a form with no stored data behind it), and say why in one line. Local seed data is enough then.
6. **Drive it.**
   - **Tests:** skip them when CI checks at the head SHA are green, or the gate's Test step passed at that SHA. Otherwise run `/test` step 2 (impacted tests only). No coverage here: that is `/test`'s job.
   - **Each changed flow, the way a user would:** the repo's mobile e2e runner (Maestro) on the simulator, or the web app's browser driver, with a local-only session. Check the resulting DB rows, not only the screen. Take the screenshots for Visuals as you go: one per changed screen or state.
   - **Nothing leaves the machine.** Before driving, switch outbound side effects to record-only or off: push, SMS, email, analytics, chat webhooks, payments. Never copy push tokens or other delivery credentials. If one can't be stubbed, don't drive that path; list it under Not tested.
   - **Shape the data locally when real data can't reach the path**, e.g. move dates forward, or put some records into each state the flow shows. Change only the local copy, and record each change and why in Setup.
   - **Changed results are cases, not a count.** When the branch shows different data than `main` for the same records, check 3 to 5 of them by hand before quoting a count ("14 of 687 users now show their real plan; 5 checked, all correct").
   - **Test fakes:** if a flow runs through a fake (simulator handlers), check the fake's rule for the changed fields matches the real query before trusting its result.
   - **Earlier comments:** try to reproduce each finding already raised on the PR that a UI run can reach, and add a Results row for each.
   - Anything that can't run here (another platform, a real device, a real delivery, third-party sign-in) goes under Not tested.
7. **Findings.** Keep a finding only if running the code showed it and it isn't in the baseline. Reproduce it once more (`superpowers:systematic-debugging` for the cause, no fixes here). Then:
   - Grade it per WORKFLOW.md → **Findings**. Must → **Blocking**, should → **Not blocking**. An earlier comment that didn't reproduce goes under Not blocking, downgraded, with the Results row that tried it.
   - Attach its evidence: the command, a trimmed output or error excerpt, and the row count or timing behind it.
   - **Evidence goes on a shared page, so never include personal fields** (names, emails, phones, addresses, vehicle or device identifiers), secrets, or row contents. Use counts, shapes, column names, enum values, timings and errors with values masked.
8. **Post.**
   - **One review** as in `/cr-on-pr` step 4, pinned to the tested SHA, with the report in **Evidence post format** below as its body. Each Blocking finding whose lines are in the diff gets an inline `**Must fix (test-drive):**` comment, and each Not blocking one an inline `**Should fix (test-drive):**` comment, each with one line of evidence pointing to the report. Post even when nothing new turned up, because the evidence is the point.
   - **Visuals:** build or refresh the PR's Visuals comment (WORKFLOW.md → PR visuals) with the screenshots from step 6 and the statechart, and link it from the review's Setup.
9. **Close out.** Stop the proxy and anything you started. If it's my PR with a plan file, add the run to `## Verification`. Reply in tldr form with must-fixes above the divider, the review's and Visuals' URLs, and the next step: on my PR, offer `/fix` for each must-fix; on a teammate's, nothing more.

## Evidence post format

Plain prose, first person, past tense, short sentences, no filler. Concrete numbers, states and texts as observed, never "works as expected". Sections in this order; leave out a section only if it would be empty, except Not tested, which always appears.

```
Local run on <real example, e.g. "one real customer's dashboard" | local seed data>, at <short SHA>
I ran every flow this PR changes <on a read-only copy of <scope> from prod | on local seed data>, then <how it was driven, one clause>.

Setup
- Data: <a read-only copy of <entities with counts>, loaded into a local worktree database | local seed data, because <one-line reason>>. <migrations: ran on top without errors | what failed>.
- <Data shaping> (local only): <what real data couldn't reach, what was changed, how many rows, into which mix of states>.
- Nothing sent: <side effects recorded or off>. No <tokens or credentials> were copied.
- How I drove it: <devices and builds, tools (Maestro, browser driver, HTTP), sessions>. Screenshots and statechart: <Visuals comment link>.

Results
| # | Flow | How | Result |
|---|---|---|---|
| 1 | <flow name> | <what ran: simulator steps, browser steps, API calls> | ✅ / ❌ / ⚠️ <observed outcome: UI text, DB rows and statuses, response codes, counts, timings> |
| 1b | <variant of 1, e.g. the empty or forbidden case> | … | … |

Blocking
<One-sentence bug statement> (<file:line>, <"on my earlier comment" if it was raised>). <How it was reproduced on this data>. <What it causes>. <Impact counted on the copied data>. Fix: <concrete change>.

Not blocking, seen while running
<One-sentence statement>. <What was seen>. <When it bites in production, with real numbers and dates if it depends on timing>. <Suggestion or the two options>.
<An earlier comment that didn't reproduce (row N), and how to treat it now.>

Not tested: <platforms, real devices, real deliveries, third-party sign-in, anything listed in steps 3 and 6>.
```

- Name things the way the product does (its own names for the dataset, tenant or region). Never names, contact details or other personal fields of users: describe them by their state, e.g. "a real user whose only earlier records were ...".
- Every ✅ says what was checked, and every ❌ or ⚠️ has a matching entry under Blocking or Not blocking.
- Impact counts come from the copied data and are labelled as such.
