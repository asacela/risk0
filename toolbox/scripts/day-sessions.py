#!/usr/bin/env python3
"""Digest of the Claude sessions active in a time window, one JSON object per line, for /evals.
Reads ~/.claude/projects/*/*.jsonl and never prints file contents beyond short excerpts of my own prompts.

Per session: file, session, cwd, branch, kind (worker | gate | interactive), first prompt, skills used (Skill tool
calls and slash commands, with args), tool errors, my follow-up messages (where corrections show up), and the
session's cost, duration, models and lines changed (cumulative for the session, from its last cost-state line).

Usage: python3 toolbox/scripts/day-sessions.py [--hours 24] [--projects ~/.claude/projects]
Self-check: python3 toolbox/scripts/day-sessions.py --selftest
"""
import glob, json, os, sys, time
from datetime import datetime, timezone

WORKER_MARKERS = ("scheduled run", "unattended run")  # phrases every workers/*/run.sh prompt contains


def ts(s):
    try: return datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError): return None


def text_of(content):
    if isinstance(content, str): return content
    if isinstance(content, list):
        return "\n".join(b.get("text", "") for b in content if isinstance(b, dict) and b.get("type") == "text")
    return ""


def digest(path, since):
    s = {"file": path, "session": None, "cwd": None, "branch": None, "kind": "interactive", "first_prompt": None,
         "skills": [], "tool_errors": 0, "followups": [], "cost_usd": None, "duration_min": None, "models": [],
         "lines": None}
    seen = False
    for line in open(path, errors="ignore"):
        try: d = json.loads(line)
        except ValueError: continue
        s["session"] = s["session"] or d.get("sessionId")
        s["cwd"] = s["cwd"] or d.get("cwd")
        s["branch"] = s["branch"] or d.get("gitBranch")
        if d.get("type") == "cost-state":  # cumulative; the last one wins
            s["cost_usd"] = d.get("totalCostUSD")
            s["duration_min"] = round((d.get("totalDuration") or 0) / 60000, 1)
            s["models"] = sorted((d.get("modelUsage") or {}).keys())
            s["lines"] = [d.get("totalLinesAdded"), d.get("totalLinesRemoved")]
            continue
        t = ts(d.get("timestamp"))
        if t is None or t < since: continue
        seen = True
        msg = d.get("message") or {}
        content = msg.get("content")
        if d.get("type") == "assistant" and isinstance(content, list):
            for b in content:
                if b.get("type") == "tool_use" and b.get("name") == "Skill":
                    s["skills"].append({"skill": b["input"].get("skill"), "args": (b["input"].get("args") or "")[:120],
                                        "at": d["timestamp"], "via": "tool"})
        elif d.get("type") == "user":
            if isinstance(content, list):
                s["tool_errors"] += sum(1 for b in content if isinstance(b, dict) and b.get("type") == "tool_result" and b.get("is_error"))
            txt = text_of(content)
            if "<command-name>" in txt:
                name = txt.split("<command-name>", 1)[1].split("</command-name>", 1)[0].lstrip("/")
                args = txt.split("<command-args>", 1)[1].split("</command-args>", 1)[0] if "<command-args>" in txt else ""
                s["skills"].append({"skill": name, "args": args[:120], "at": d["timestamp"], "via": "slash"})
                if s["first_prompt"] is None:  # worker prompts start with their slash command; the marker is in the args
                    s["first_prompt"] = f"/{name} {args}"[:300]
                    s["worker"] = any(m in args.lower() for m in WORKER_MARKERS)
            elif txt.strip() and not txt.lstrip().startswith("<") and not d.get("isMeta"):
                if s["first_prompt"] is None: s["first_prompt"] = txt[:300]
                else: s["followups"].append({"at": d["timestamp"], "text": txt[:200]})
    if not seen: return None
    if s.pop("worker", False) or any(m in (s["first_prompt"] or "").lower() for m in WORKER_MARKERS): s["kind"] = "worker"
    elif "/.no-mistakes/" in (s["cwd"] or ""): s["kind"] = "gate"
    return s


def main(argv):
    hours, root = 24.0, os.path.expanduser("~/.claude/projects")
    if "--hours" in argv: hours = float(argv[argv.index("--hours") + 1])
    if "--projects" in argv: root = os.path.expanduser(argv[argv.index("--projects") + 1])
    since = time.time() - hours * 3600
    for f in sorted(glob.glob(os.path.join(root, "*", "*.jsonl")), key=os.path.getmtime):
        if os.path.getmtime(f) < since: continue
        d = digest(f, since)
        if d: print(json.dumps(d))


def selftest():
    import tempfile
    now = datetime.now(timezone.utc)
    iso = lambda dt: dt.isoformat().replace("+00:00", "Z")
    old, new = iso(datetime.fromtimestamp(now.timestamp() - 3 * 86400, timezone.utc)), iso(now)
    rows = [
        {"type": "user", "timestamp": old, "sessionId": "s1", "cwd": "/w", "message": {"content": "old prompt"}},
        {"type": "user", "timestamp": new, "message": {"content": "/build STIC-1 This is an unattended run from the queue"}},
        {"type": "user", "timestamp": new, "message": {"content": "<command-name>/cr</command-name>\n<command-args>608</command-args>"}},
        {"type": "assistant", "timestamp": new, "message": {"content": [{"type": "tool_use", "name": "Skill", "input": {"skill": "push"}}]}},
        {"type": "user", "timestamp": new, "message": {"content": [{"type": "tool_result", "is_error": True, "content": "x"}]}},
        {"type": "user", "timestamp": new, "message": {"content": "no, that's wrong"}},
        {"type": "cost-state", "totalCostUSD": 1.5, "totalDuration": 120000, "modelUsage": {"claude-sonnet-5-5": {}}},
    ]
    with tempfile.TemporaryDirectory() as d:
        os.mkdir(os.path.join(d, "p"))
        with open(os.path.join(d, "p", "s1.jsonl"), "w") as f: f.write("\n".join(json.dumps(r) for r in rows) + "\n")
        r = digest(os.path.join(d, "p", "s1.jsonl"), now.timestamp() - 86400)
    assert r["kind"] == "worker" and r["session"] == "s1", r
    with tempfile.TemporaryDirectory() as d:
        long_args = "groom all three pages. " + "x" * 400 + " This is a scheduled run with no one watching"
        with open(os.path.join(d, "s2.jsonl"), "w") as f:
            f.write(json.dumps({"type": "user", "timestamp": new, "message": {"content": f"<command-name>/ops-feedback</command-name><command-args>{long_args}</command-args>"}}) + "\n")
        r2 = digest(os.path.join(d, "s2.jsonl"), now.timestamp() - 86400)
    assert r2["kind"] == "worker" and r2["first_prompt"].startswith("/ops-feedback groom"), r2
    assert [(x["skill"], x["via"]) for x in r["skills"]] == [("cr", "slash"), ("push", "tool")], r["skills"]
    assert r["skills"][0]["args"] == "608" and r["tool_errors"] == 1
    assert [x["text"] for x in r["followups"]] == ["no, that's wrong"], r["followups"]  # old prompt is outside the window
    assert r["cost_usd"] == 1.5 and r["duration_min"] == 2.0 and r["models"] == ["claude-sonnet-5-5"]
    print("selftest ok")


if __name__ == "__main__":
    selftest() if "--selftest" in sys.argv else main(sys.argv[1:])
