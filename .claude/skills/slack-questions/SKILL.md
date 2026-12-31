---
name: slack-questions
description: Find questions people asked me on Slack (DMs, mentions, threads I'm in), investigate each one read-only in the code, PRs, tickets and data, and write a report with a suggested answer, which /daily shows in its Asked of you table. Never replies in Slack. Use for /slack-questions, "what am I being asked on Slack", "answer my Slack questions", "who's waiting on me in Slack".
argument-hint: "[hours back, default 72]"
---

# /slack-questions

Read-only everywhere except the report file. **Never post, react, draft or schedule anything in Slack**: Alec sends every answer himself. It runs every hour headless from `$RISK0/workers/<repo>/eng-mgr/slack-questions/run.sh` with no one watching, so never ask a question; skip and report instead.

## 1. Window
`$ARGUMENTS` = hours back. Default: 72 hours, so a question stays listed until it's answered even when it was asked days ago; questions already in the previous report are carried over, not re-investigated (step 2), which keeps hourly runs cheap.

## 2. Find the questions
- Who I am: `slack_read_user_profile` with no user (falls back to `slack_search_users` for my email's name). Keep my user id.
- Search (`slack_search_public_and_private`, `after:<date>`): `<@MY_ID>` (mentions), `to:<@MY_ID>` (DMs), and `is:thread` messages in threads I've posted in. Read each hit's thread (`slack_read_thread`) for context.
- Keep a message only when **someone else is asking me, or my team, something answerable**: a direct question, a "can you check / why does / is X live / did Y ship", a request for a decision. Drop chatter, FYIs, thanks, bots, and questions already answered in the thread (by me or anyone, with an answer the asker accepted).
- Already in the previous report with no new replies since: carry it over as-is (keep its answer), don't re-investigate. When I've replied since, drop it.

## 3. Investigate each one (read-only, max ~10 min each)
Pick the sources the question needs, cheapest first, and stop once the answer is clear:
- **Code / behaviour** ("how does X work", "why does Y happen"): Grep/Read in `$RISK0/repositories/<repo>/` (main checkout, pull nothing), `git log -S`/`--grep` for when it changed. Cite `file:line`.
- **Shipped? / status** ("is X live", "when does Y land"): `gh pr list --search`, `gh pr view`, `gh run list --branch main`, Jira (`searchJiraIssuesUsingJql`, `getJiraIssue`).
- **Data / errors** ("how many", "is it broken for user Z"): PostHog (`mcp__plugin_posthog_posthog__exec`, read-only queries), error tracking. Never the prod database, never a write.
- Can't answer from these (needs a decision, a person, prod DB, money): say what you found and what only Alec can decide.

Never guess. Every claim in the answer cites its source (link, `file:line`, ticket, PR).

## 4. Report
Overwrite `$RISK0/toolbox/journal/slack-questions-latest.md` (Markdown, nothing else):
- Line 1: `_Slack questions: YYYY-MM-DD HH:MM PT · <N> open · <N> answered-ready · <N> need you_` (prefix ⚠️ when a search failed or a question was skipped).
- Then one `## <asker> in #<channel or DM> · <age>` block per question, oldest first:
  - `**Q:** <the question in one line>` + the message permalink.
  - `**Status:** ready` (answer below is solid) or `needs-you` (decision or info only Alec has) or `partial`.
  - `**Answer draft:**` 1–4 sentences Alec can paste, in his plain voice, no hedging filler.
  - `**Evidence:**` bullets with links / `file:line`.
  - `**Open for you:**` only when status isn't ready: the decision or fact he must supply.
- Then `Skipped:` bullets (message link + why).
- Write the report even when there are no questions (line 1 with zeros) or the run failed (⚠️ and the error).

Reply with line 1 of the report and the count per status. Nothing else.
