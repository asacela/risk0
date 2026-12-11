---
name: create-issue
description: Create one ticket (Jira, or a GitHub/GitLab issue) with assignee, labels, due date, team and status set from the repo's tracker defaults. Use for /create-issue, "make a ticket for X", "file an issue for X". Other commands call it when a change has no ticket.
argument-hint: "<title or description> [type, assignee, labels, due, team, status, parent]"
---

# /create-issue

Read `$RISK0/.claude/skills/WORKFLOW.md` first (Repo config → `tracker`, Tickets, Ticket status). This skill only creates. Finding the topic's existing ticket is the caller's job (WORKFLOW.md → Ticket for every change: one ticket per topic); a caller reaches here only when none covers the topic. Invoked directly: run one quick topic search first; if an open ticket of mine already covers it, say its key and ask before creating a duplicate.

`tracker: null` (or no config): say there is no tracker and stop.

## 1. Fields

Take what `$ARGUMENTS` (or the caller) gives; fill the rest from `tracker.defaults` in the config; anything neither names stays unset. Ask only when there is no title and nothing to derive one from, one line.

| Field | Input | Default | Never |
|---|---|---|---|
| Title | short imperative summary | none | invent one from nothing |
| Description | goal + acceptance criteria (from the plan or intent, else the input) | the title | pad it |
| Type | `Subtask` when the parent is a Story (see Parent below); otherwise `Bug` for a fix, `Story` for a user-facing feature, else `Task` | `Task` | `Epic` unless asked |
| Assignee | a person's name | `defaults.assignee` (`me` = the current user) | assign to someone unasked |
| Labels | list | `defaults.labels` | create new label names unasked |
| Due date | a date, "friday", "in 2 weeks" (resolve to `YYYY-MM-DD`) | `defaults.dueInDays` days from today, else none | invent a date |
| Team | a team name | `defaults.team` | |
| Status | a status name | `defaults.status`, else the tracker's initial one | Done, On Hold or any closed state unless asked by name |
| Parent | a ticket key | the most specific fitting parent (Parent below) | `tracker.parentEpic` for anything but epic-level work |

## Parent

Pick the **most specific** open parent that fits the ticket's area, not the top-level epic. If the config has `tracker.parentGuide` (a repo-relative path to a doc or skill listing the tracker's parents per area), read it first and follow it; its rules win over this section. `tracker.parentEpic` is only for work that is clearly epic-level (spans the whole product); a normal feature, fix or chore never goes there. A parent given in the input wins. Unsure between two parents: pick by which app or surface the change ships in; still unsure, ask in one line with the two candidates. When the parent is a Story, the new ticket is a `Subtask` (Jira allows nothing else under a Story); keep its Bug/Story/Task nature in the title and description.

## 2. Create

**`jira`** (Atlassian MCP, `cloudId` = `tracker.site`):
1. Current user for `me`: `atlassianUserInfo`. Another person: `lookupJiraAccountId`; several matches or none: leave unassigned and say so.
2. Field ids differ per site, so read them: `getJiraIssueTypeMetaWithFields` (`requiredFieldsOnly: false`) for the project and type. Team is the field whose schema ends in `atlassian-team`; labels and `duedate` are standard.
3. `createJiraIssue`: `projectKey` = `tracker.project`, `issueTypeName`, `summary`, `description`, `assignee_account_id`, `parent` (if it rejects `parent` for an epic, put `{"parent": {"key": "<KEY>"}}` in `additional_fields`), and in `additional_fields`: `labels` (array of strings), `duedate` (`"YYYY-MM-DD"`), the team field (the team's id from `defaults.team.id`; a name only: find its id from an existing ticket, `searchJiraIssuesUsingJql` with `Team is not EMPTY`, reading that field).
4. Check the parent exists and isn't Done first (`getJiraIssue`); if not, pick again per Parent above; none fits: create without it and say so.
5. Status: a new ticket starts in the workflow's first status. If the wanted one differs, `getTransitionsForJiraIssue`, pick the transition by its **target status name**, `transitionJiraIssue`. No such transition: leave it and say so.

**`github` / `gitlab`:** `gh issue create` / `glab issue create -R <host.repo>` with title, body, `--assignee` (`@me` or the login), `--label` for each label. Due date: GitHub has none on issues (put it in the body, or a milestone if one fits); GitLab `--due-date`. Team: a `team:<name>` label only if that label already exists. Status: `labels.inProgress` when asked for in-progress, otherwise open is the status. A field the tracker can't hold is skipped and named in the reply.

## 3. Reply

One block: the key and URL, then each field as set (`assignee: Alec · labels: none · due: 2026-12-01 · team: Engineering · status: To Do · parent: PROJ-1`), then anything left unset and why. A field that failed to set doesn't undo the ticket: say it in one line.
