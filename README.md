# Risk0 (Development Repo Scaffold)

My development root: code repos plus a personal toolbox. Clone it anywhere; that folder is the workspace root (`<root>` below, `$RISK0` in the agent rules), and nothing assumes a fixed path. Risk0 is the scaffold git repo that tracks only the rules, README and folder skeleton. Its `.gitignore` is an allowlist, so code repos (everything inside `repositories/`) and toolbox content are never tracked (except the helper scripts in `toolbox/scripts/` and the jobs in `workers/`).

| Path | What | Notes |
|------|------|-------|
| `repositories/` | Main copy of every cloned code repo | the folder is tracked, its contents are ignored; clone new repos here, see [Setup](#setup) |
| `.claude/skills/` | Workflow commands | `/setup` `/planning` `/implement` `/test` `/fix` `/cr` `/cr-on-pr` `/merge-approval` `/test-drive` `/understand` `/steps` `/push` `/log` `/daily` `/up` `/setup-worktree` `/build` `/groom` `/legend` `/context-manager` `/create-issue` `/evals` `/slack-questions` `/health`, see below. Symlinked into `~/.claude/skills/` |
| `.claude/evals/` | Evals for the workflow skills | Run by `toolbox/scripts/eval.sh` through `claude plugin eval`: nightly (launchd, changed skills; all on Sundays), on push (only the changed skills, in the background) and by hand. See [Skill evals](#skill-evals) |
| `toolbox/` | Personal workspace | daily tracker, work journal, learning notes, plans, helper scripts |
| `workers/` | Work per repo, by role: scheduled jobs and playbooks | `workers/<repo>/<role>/`: jobs as `<job>/` (`job.plist` launchd template + `run.sh`), playbooks as `<name>.md`. Index: `workers/<repo>/README.md`. Install or reload with `workers/<repo>/install.sh [job ...]`, see [Workers](#workers) |
| `worktrees/` | herdr-managed git worktrees | `worktrees/<repo>/<branch-slug>/`, one per feature branch |

herdr is configured to create worktrees here (`[worktrees] directory = "<root>/worktrees"` in `~/.config/herdr/config.toml`).

## Setup

**Tools to install first**

| Tool | Why | Check |
|---|---|---|
| `git` + [`gh`](https://cli.github.com) and/or [`glab`](https://gitlab.com/gitlab-org/cli) | clones, PRs/MRs, issues, CI status for GitHub / GitLab repos; run `gh auth login` / `glab auth login` | `gh auth status` · `glab auth status` |
| [`herdr`](https://herdr.dev) (`brew install herdr`) | creates and removes the git worktrees | `herdr --version` |
| [`no-mistakes`](https://github.com/kunchenguid/no-mistakes) | the review → push → PR → CI gate behind `/push`. Not a Claude plugin and not in Homebrew. Install: `curl -fsSL https://raw.githubusercontent.com/kunchenguid/no-mistakes/main/docs/install.sh \| sh` (other platforms: [installation guide](https://kunchenguid.github.io/no-mistakes/start-here/installation/)) | `no-mistakes doctor` |
| Claude Code | runs the skills and plugins | `claude --version` |
| Node + Docker | whatever the cloned repos need to build and test; see each repo's README | per repo |

**Steps**

1. **Clone this scaffold** into any folder; that folder is `<root>`.
2. **Point herdr at `worktrees/`**: set `[worktrees] directory = "<root>/worktrees"` (absolute path) in `~/.config/herdr/config.toml`.
3. **Link the workflow skills** into `~/.claude/skills/` so worktree sessions (separate git roots) see them: `ln -s <root>/.claude/skills/<name> ~/.claude/skills/<name>` for each skill dir.
4. **Trust the folder in Claude Code** so it offers the plugin dependencies from `.claude/settings.json` (ponytail, superpowers, ui-ux-pro-max, claude-security).
5. **Connect the integrations** agents use, in Claude Code: the Atlassian MCP (only for repos whose tracker is Jira: tickets, status moves) and Slack (for `/daily`). If one isn't authed, `daily.md` keeps its last data marked `⚠️ stale`.
6. **Create the journal files** under `toolbox/journal/` (`daily.md`, `work-journal.md`). Their content is git-ignored, so a fresh clone starts without them; the layout and refresh rules are in [`toolbox/AGENTS.md`](toolbox/AGENTS.md).
7. **Run `/setup <git-url>` per repo.** It clones into `repositories/<name>/`, detects the repo's host (GitHub or GitLab) and repo path, its ticket tracker (Jira, GitHub or GitLab issues), branch naming, worktree setup script and apps (dev/test/lint commands, ports), asks for what it can't detect, and writes `repositories/<name>/.risk0.json`. Every command reads that file for the repo it runs in. It's excluded from the repo's git (`.git/info/exclude`), so it never gets committed. It also offers `no-mistakes init` in that main checkout (never in a worktree; worktrees share its remotes), which adds a `no-mistakes` git remote and a local gate repo for `/push`. Don't develop in the main checkout directly; use worktrees. Re-run `/setup <name>` to update the config.
8. **Per-repo secrets stay local.** `/setup-worktree` writes a worktree's own env values (ports, local database URLs) through `toolbox/scripts/env-set.sh` and copies secrets as files. Agents may only look inside a `.env` through `toolbox/scripts/env-check.sh` and change one through `env-set.sh`, and neither prints a value.

## Workflow

```
 Tickets / PRs ──► toolbox/journal/daily.md ──► plan (toolbox/sandbox/plans/)
                                                   │
                                                   ▼
            toolbox/journal/work-journal.md ◄── implement in <repo> / worktree
```

- **`toolbox/journal/daily.md`** holds today's focus, tickets due in the next 7 days, open PRs/MRs and active Claude sessions. Agents refresh it every chat.
- **`toolbox/journal/work-journal.md`** is a concise day-by-day log of what got done.
- **`toolbox/sandbox/learning/`** holds primers and notes on things I'm learning.
- **`toolbox/sandbox/plans/`** holds plans for tickets and personal projects.
- **`toolbox/scripts/`** holds helper scripts agents run, e.g. `env-check.sh`, a names-only `.env` viewer, and `env-set.sh`, which sets values without printing them (the only ways the Claude hook lets an agent look inside or change one), plus `eval.sh` and its pre-push hook for the [skill evals](#skill-evals), and `pr-screenshots.sh`, which commits PR screenshots to the ticket's `screenshots/<key>` branch and prints the embed lines.

### Workers

Scheduled jobs that run headless Claude sessions on this Mac through launchd. Work is grouped per repo and by the role that owns it, as `workers/<repo>/<role>/`. Jobs are `<role>/<job>/` folders; each has a `job.plist` template (with `__RISK0__`/`__HOME__` placeholders) and usually a `run.sh`. Playbooks are `<role>/<name>.md` files that say how a kind of work is done with the meta skills and the repo's own skills; a workflow that crosses roles lives with the role that starts it. Everything under `workers/<repo>/` is local-only (gitignored); only the rules in [`workers/AGENTS.md`](workers/AGENTS.md) are shared. The jobs I run for a repo:

| Job | Schedule | What |
|---|---|---|
| `eng-mgr/slack-questions` | every hour | runs `/slack-questions`: finds questions asked of me on Slack, investigates each read-only, report in `toolbox/journal/slack-questions-latest.md`; when the questions change it re-runs `daily-digest` so the Daily Update's Asked of you table is current. Never posts in Slack |
| `eng-mgr/health` | daily 02:30, 07:30, 12:15, 17:00, 21:45 | runs `/health <repo>`: read-only full-stack check, republishes the Stack Health page, files tickets for new serious findings, writes `toolbox/journal/health-<repo>.json` for `/daily` |
| `eng-mgr/daily-digest` | weekdays 09:00 | runs `/daily` and republishes the Daily Update artifact |
| `eng-mgr/ops-feedback` | daily 11:00, 16:00 | runs the repo's own `/ops-feedback groom`, then judges each ready ticket build / propose / decline (`eng-mgr/build-judgment.md`) and queues it; report in `toolbox/journal/ops-feedback-latest.md` |
| `dev-eng/build` | when `workers/<repo>/queue/dev-eng/` has a task | runs `/build <ticket>` headless, one task at a time, and files the task under `done/` (PR open) or `failed/`. Never merges |
| `eng-mgr/evals` | nightly 23:30 | runs the fixture evals (`toolbox/scripts/eval.sh`: changed skills, all on Sundays), then `/evals`, the retrospective of the day's workflows and skills; report in `toolbox/journal/evals/<date>.md` (see [Skill evals](#skill-evals)) |
| `test-eng/reviewer` | every 10 min | runs `/cr-on-pr` on each new head commit of my open, non-draft PRs in the repo and posts a comment-only review. `REVIEWER_SCOPE=team` switches it to teammates' PRs; `run.sh --dry-run` shows what it would review |

- **Queue:** roles hand work over through task files in `workers/<repo>/queue/<state>/` (gitignored), one JSON contract (`task.schema.json`) written only by `queue.py`. `queue.py list` shows it; `queue.py approve|decline <ticket>` is how I answer proposals and overrule declines. Rules for workers: [`workers/AGENTS.md`](workers/AGENTS.md).
- **Install / reload:** `bash workers/<repo>/install.sh` (all) or `workers/<repo>/install.sh <job>` (`<role>/<job>` if two roles share a job name). It copies each filled-in plist to `~/Library/LaunchAgents/<Label>.plist` (launchd doesn't reliably load symlinks), so re-run it after editing a `job.plist`.
- **Run now / status:** `launchctl kickstart -k gui/$(id -u)/<Label>` · `launchctl print gui/$(id -u)/<Label>`. Logs go to `~/Library/Logs/<name>.log`.
- **Remove:** `workers/<repo>/install.sh --remove <job>`, then delete its folder.
- The Mac must stay logged in (a locked screen is fine): these are LaunchAgents, so they don't run at the login window.

### Skill evals

Evals check that the skills still behave after I edit one, a plugin updates or the model changes. Each case in `.claude/evals/<skill>-NN-<slug>/` builds a small made-up TypeScript repo, copies in the live `AGENTS.md` and `WORKFLOW.md`, and plants one bug (`planted.patch` as uncommitted work, or `committed.patch` already in history). It then runs the skill and grades the result: regex first, and a Haiku judge only where regex can't decide. Each case runs 3 times and passes at 2 of 3, and the report also shows the score difference against a run without the skill (Δ).

- **Run:** `toolbox/scripts/eval.sh` (all), `eval.sh cr` (one skill), `eval.sh --changed main..HEAD` (skills changed in a range). The result is one line in `toolbox/journal/eval-latest.md`, which the `daily.md` refresh and `/daily` show. A full run costs about $6 and is capped at $8 (`EVAL_MAX_COST`).
- **On push:** `git config core.hooksPath toolbox/scripts/hooks` enables a pre-push hook. It runs the changed skills' evals in the background without the baseline, and never blocks. Skip it once with `EVAL_SKIP=1 git push`.
- **Nightly:** `workers/<repo>/install.sh evals` installs a 23:30 run: the fixture evals for skills changed that day (all of them on Sundays, to catch drift from model and plugin updates), then `/evals`, which judges how each worker workflow and each meta skill did on the day's real tasks: what went right, wrong, gaps, coverage, rework, why and how to prevent it, inefficiency, and what to optimize (models included). It proposes fixes, never applies them.
- **Why `.claude/.claude-plugin/plugin.json`:** `claude plugin eval` loads skills as a plugin, so in an eval they are named `devharness:<skill>`. The runner only loads plugins from inside the folder it evaluates, so `eval.sh` copies the installed ponytail into `.claude/eval-plugins/` (ignored) before each run.
- **Adding a case:** copy a case folder, change the patch, prompt and graders, then run `.claude/evals/_fixture/make-repo.test.sh` and `eval.sh <skill>`. Cases are in a public repo, so use made-up code only, never code from a real repo.

**Plugin dependencies** are declared in `.claude/settings.json` (`extraKnownMarketplaces` + `enabledPlugins`): ponytail, superpowers, ui-ux-pro-max and claude-security. Claude Code offers to install them when the repo is trusted. no-mistakes is not a plugin and is installed separately. Add new plugin dependencies there. [`.claude/SKILLS.md`](.claude/SKILLS.md) catalogues every installed skill, the overlaps and what to trim.

## Commands

Slash commands for my own loop. Each one wires in the best of the installed tools: **ponytail** (smallest change, always on), **superpowers** (design, plans, TDD, debugging, verification), **no-mistakes** (review → PR → CI gate) and the **tldr** reply format. Which tool wins where they overlap is decided in [`.claude/skills/WORKFLOW.md`](.claude/skills/WORKFLOW.md).

| Command | Does | Example |
|---|---|---|
| `/setup` | Clones a repo into `repositories/` and writes its `.risk0.json` config (GitHub/GitLab, Jira/issues, branch naming, apps and their commands) that every other command reads | `/setup git@github.com:org/repo.git` · `/setup repo` |
| `/planning` | Idea or ticket → open questions I answer → exact design, step-by-step plan and a full-coverage test and verification plan, without stopping again, in `toolbox/sandbox/plans/` (never the repo) | `/planning PROJ-938` · `/planning #42` |
| `/implement` | Builds a plan/ticket/task in a herdr worktree test-first (`superpowers:test-driven-development`: failing tests committed, then code built against them), verifies on real shape (WORKFLOW.md → Quality bars). `solo`: I write the first pass and the agent only reviews | `/implement PROJ-938` · `/implement PROJ-940 solo` |
| `/test` | Runs only the tests the change impacts (Jest's import graph via `--findRelatedTests`, with coverage in the same run), adds missing ones, reports coverage of the changed lines against the plan's test plan, and for DB-touching changes copies a scoped, read-only slice of prod rows through the repo's database proxy into the worktree's local DB and runs the changed path on it (`prodData` in `.risk0.json`; `noprod` skips) | `/test` · `/test <app>/src/<module>` · `/test noprod` |
| `/fix` | Root cause first, failing regression test, fix once | `/fix "Cannot find module 'zod'" in simulate CI` |
| `/cr` | Reviews my own WIP (ponytail review plus `/thermo-nuclear-review`) and lists the must-fix and should-fix findings from both; with my PR's number, addresses its review comments | `/cr` · `/cr <app>/src` · `/cr 612` (my PR) |
| `/cr-on-pr` | Runs the `/cr` review on any PR and always posts its must-fix and should-fix findings as inline comments (comment-only, never approves or blocks) | `/cr-on-pr 608` |
| `/merge-approval` | Read-only merge verdict for a PR or my branch: live condition (draft, conflicts, CI, reviews, unresolved threads, verification) plus the `/cr` findings (reused at the same head SHA, else run fresh), graded blocker / must-fix / should-fix / nit, a 0–100 risk score with its reasons, and one verdict (Blocked, Changes needed, Wait, Approve with comments, Approve) with the next step. Never approves, posts or merges | `/merge-approval 612` · `/merge-approval` |
| `/test-drive` | Drives a PR's changed UI flows for real (Maestro on the simulator, or the browser driver), on a real-world example copied read-only from prod when one matters (the account or record the change is about), finds bugs the static `/cr` review missed, and always posts the evidence, screenshots and statechart on the PR (no personal data). Backend-only PRs get only the statechart |  `/test-drive 608` · `/test-drive` |
| `/understand` | Explains code or a system traced through the real code; `save` keeps it in `toolbox/sandbox/learning/` | `/understand order lifecycle save` |
| `/steps` | Does what an agent can, then lists in plain words the manual steps left for me: what to run, click or send, and what I should see | `/steps test PROJ-740 locally` · `/steps` |
| `/log` | Adds a bullet to today's entry in `toolbox/journal/work-journal.md`; no args logs this session's outcomes | `/log shipped PR #599` · `/log` |
| `/daily` | Daily digest (PRs/MRs, tickets, Slack, CI and error health where connected, my work) as one interactive private artifact, one living page. Runs locally; `workers/<repo>/eng-mgr/daily-digest/run.sh` is the headless launcher (scheduled weekdays 09:00), and the page's Refresh button copies its command | `/daily` · `/daily 3` |
| `/up` | Starts dev servers from this one session: named targets, `all`, or inferred from the current task / free text; reports the URLs. Targets come from the repo's `.risk0.json` | `/up` · `/up api web` · `/up all` · `/up the settings page` · `/up api kill-ports` (frees the targets' ports first) |
| `/setup-worktree` | Makes a worktree of any repo ready to run: finds the repo's own setup script and docs, copies config and installs deps, isolates its DB and ports under per-worktree names, then points to `/up` | `/setup-worktree` · `/setup-worktree <repo>/<branch-slug>` |
| `/build` | The whole loop in one go, agentically: `/planning` → `/implement` → `/test` (`/fix` on failures) → `/push` → `/cr` my PR's comments → `/fix` → `/push` again. Stops only for gate questions (security, data, migrations, billing) and repeated failures; never merges | `/build PROJ-938` · `/build add CSV export to reports` |
| `/groom` | Re-runs update → test → review on a branch that already exists: merges `main`, `/test` (`/fix` on failures), `/cr` on changes and open PR comments, fixes, repeats until a pass finds nothing (max 3). Pushes only with `push`; never merges | `/groom` · `/groom push` · `/groom 612` |
| `/legend` | Prints this table | `/legend` |
| `/context-manager` | Lists what I'm working on per session, grouped by work stream with its stage, and helps move each stream to its next stage; changes nothing without my OK | `/context-manager` · `/context-manager PROJ-740` |
| `/create-issue` | Creates one ticket (Jira, or a GitHub/GitLab issue) with assignee, labels, due date, team and status from the repo's `tracker.defaults`; `/planning`, `/implement` and `/push` call it when a change has no ticket | `/create-issue fix duplicate QR scans, due friday` · `/create-issue` |
| `/evals` | Retrospective of the day: judges each worker workflow and each meta skill in the context of the task it served, on eight questions (right, wrong, gaps, covered, rework, why and how to prevent it, inefficient, optimize including model choice), and folds in the fixture evals. Report in `toolbox/journal/evals/<date>.md`; proposes fixes, never applies them. Runs nightly from the `evals` worker | `/evals` · `/evals workers` · `/evals skills cr push` |
| `/slack-questions` | Finds questions people asked me on Slack, investigates each read-only (code, PRs, Jira, PostHog) and writes a suggested answer with evidence to `toolbox/journal/slack-questions-latest.md`; `/daily` shows them in its Asked of you table with a copy-the-answer button. Never posts in Slack. Runs every hour from the `slack-questions` worker | `/slack-questions` · `/slack-questions 48` |
| `/health` | Read-only full-stack health check: one agent per layer (web, backend, jobs, database, infra, third parties, mobile, CI/deploys) reads everything since the last run from the repo's health guide (`health.guide` in `.risk0.json`), rates each layer, files a ticket for each new serious finding (max 3 a run) and republishes one private report page. `/daily` uses it as its health source: the Stack health tile, the Health section right after Now, and a Now row per serious problem, running `/health` first when the last run is over 6 hours old. Runs 5 times a day from the `health` worker | `/health` · `/health <repo> 2d` |
| `/fix-merge-conflicts` | Resolves merge conflicts non-interactively, then validates build and tests (borrowed from Cursor's team kit) | `/fix-merge-conflicts` |
| `/verify-this` | Verifies a claim with baseline vs treatment evidence: VERIFIED / NOT VERIFIED / INCONCLUSIVE (Cursor team kit) | `/verify-this the retry fix stops duplicate sends` |
| `/weekly-review` | Weekly synthesis of my commits by bugfix, tech debt and net-new (Cursor team kit) | `/weekly-review` |
| `/statechart` | Models a system's states and transitions in TLA+, checks the rules, draws a Mermaid chart (pstack). Used in `/planning` for lifecycle tickets; asks first, first run installs TLC and Java | `/statechart order lifecycle` |
| `/thermo-nuclear-review` | Extremely strict structural review (Cursor team kit). Manual extra step before `/push` for risky changes: migrations, auth, billing, public API contracts, oversized diffs | `/thermo-nuclear-review` |
| `/unslop` | Cuts AI tells from prose (pstack). For docs, READMEs, user-facing copy and saved notes, never code | `/unslop README.md` |
| `/socratic-tutor` | Strict Socratic tutor: diagnostic, skill map (levels 0-5), one question at a time, spaced review, final assessment (Jane Street, MIT). Only when I ask to be taught or drilled, not for one-off explains | `/socratic-tutor OCaml GADTs` · `teach me Kubernetes networking` |
| `/push` | no-mistakes gate: review, test, push, PR, CI; drives its gates, fixing only must-fix findings and posting should-fixes as PR comments; posts the PR's Visuals comment (statechart, plus screenshots for UI changes); `yes` auto-accepts fixes | `/push` · `/push yes` |

### `/up` targets

`/up` reads its targets from the `apps` in the repo's `.risk0.json` (written by `/setup`): each app's folder, start steps, port and what it needs. It runs from the current session's checkout (`$ROOT` = the worktree, e.g. `<root>/worktrees/<repo>/<branch-slug>`, or `<root>/repositories/<repo>` outside one). With no argument (or free text) it infers targets from the task: changed folders in `git diff main...HEAD`, the branch name and the conversation. It starts what an app needs first and waits for those ports, gives extra free ports when several apps share a default, runs the repo's worktree setup script on a fresh worktree, never kills a process on a taken port without asking, and never resets or seeds a database.

**Ticket status follows the work automatically** (rules in `.claude/skills/WORKFLOW.md` → Ticket status). Jira: `/planning` or `/implement` → In Progress, `/push` → Waiting for approval plus a PR-link comment, merged PR → Done (on the next `daily.md` refresh). GitHub/GitLab issues: `/push` puts `Closes #n` in the PR/MR so merging closes the issue, plus optional status labels. Only forward, only tickets assigned to me.

Typical loop: `/planning` → `/implement` → `/push`, with `/test`, `/fix`, `/cr`, `/cr-on-pr`, `/merge-approval`, `/test-drive`, `/understand` and `/steps` whenever needed, `/log` to journal it. `/plan`, `/debug` and `/review` are Claude Code built-ins, hence `/planning`, `/fix` and `/cr`.

The skills live in `.claude/skills/` and are symlinked one by one into `~/.claude/skills/` so worktree sessions (separate git roots) see them. A new command needs its own symlink: `ln -s <root>/.claude/skills/<name> ~/.claude/skills/<name>`.

Agent rules: [`AGENTS.md`](AGENTS.md) (root) and [`toolbox/AGENTS.md`](toolbox/AGENTS.md).
