#!/usr/bin/env python3
"""Copies what visitors asked the website's chat ("Ask me") into Jose's vault, so he can go through it.

  chat-questions.py            read the questions from Cloudflare and write the note
  chat-questions.py --local    the same from the test chat on this Mac, printed instead of written

It writes one note, Career/Website questions.md, again each time: the newest day first, each conversation whole.
The note is a mirror of what Cloudflare keeps, so a question deleted there after 90 days, as the chat's notice
promises, also leaves the note. Git must ignore the note (GitHub would keep it for ever): the script checks that first.
A copy of this file runs every day at 08:30 from ~/Library/LaunchAgents/desk.questions.plist.
"""
import collections
import datetime as dt
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

BASE = Path.home() / "Library/Application Support/AboutJose"
VAULT = Path(os.environ.get("CHAT_VAULT", Path.home() / "jose-brain"))
NOTE = "Career/Website questions.md"
DATABASE = "about-jose-chat"
QUERY = "SELECT id, asked, chat, language, sheet, kind, question, answer FROM questions ORDER BY id"
KINDS = {"chip": "suggested question", "full": "not answered: the chat was full", "down": "not answered: the chat was down"}


def read(local):
    """The rows, or an error: an answer that cannot be read must never look like an empty table."""
    env = dict(os.environ, PATH=f"{BASE}/tools/node/bin:/usr/bin:/bin", WRANGLER_SEND_METRICS="false", CI="1")
    command = [f"{BASE}/tools/wrangler/node_modules/.bin/wrangler", "d1", "execute", DATABASE,
               "--local" if local else "--remote", "--json", "--command", QUERY]
    # Outside the test chat's folder, Wrangler finds the live database by its name.
    done = subprocess.run(command, cwd=BASE / ("chat" if local else "tools"), env=env, capture_output=True, text=True, timeout=120)
    if done.returncode:
        sys.exit("Cloudflare could not be read: " + (done.stderr or done.stdout).strip()[-400:])
    answer = json.loads(done.stdout[done.stdout.index("["):])
    if not answer[0].get("success"):
        sys.exit("Cloudflare could not be read.")
    return answer[0]["results"]


def block(text):
    """A visitor's words in a code block: no link, picture or instruction in them comes alive in the note."""
    longest = max([len(run) for run in re.findall("`+", text)] or [0])
    fence = "`" * max(3, longest + 1)
    return f"{fence}text\n{text}\n{fence}"


def local_time(asked):
    return dt.datetime.fromisoformat(asked.replace("Z", "+00:00")).astimezone()


def note(rows, now):
    out = ["# Website questions", "",
           "What visitors asked \"Ask me\" on the website. Hub: [[Career]]", "",
           "This note is written again every day, so don't write in it. Cloudflare deletes each question after 90 days, and it then leaves this note too. It stays on this Mac.", "",
           f"Updated {now:%d %b %Y, %H:%M}. "]
    chats = collections.OrderedDict()
    for row in rows:
        chats.setdefault(row["chat"] or f"alone-{row['id']}", []).append(row)
    count, talks = len(rows), len(chats)
    out[-1] += f"**{count} question{'' if count == 1 else 's'} in {talks} conversation{'' if talks == 1 else 's'}.**" if rows else "**No questions yet.**"
    day = None
    for talk in sorted(chats.values(), key=lambda talk: talk[0]["id"], reverse=True):
        start = local_time(talk[0]["asked"])
        if start.date() != day:
            day = start.date()
            out += ["", f"## {day:%d %b %Y}"]
        out += ["", f"### {start:%H:%M}, {len(talk)} question{'' if len(talk) == 1 else 's'}, {talk[0]['language']}"]
        for row in talk:
            extra = KINDS.get(row["kind"])
            out += ["", "Visitor" + (f" ({extra})" if extra else "") + ":", "", block(row["question"])]
            if row["answer"]:
                out += ["", "The chat:", "", block(row["answer"])]
    return "\n".join(out) + "\n"


def main():
    local = "--local" in sys.argv
    if not local and subprocess.run(["git", "-C", str(VAULT), "check-ignore", "-q", NOTE]).returncode:
        sys.exit(f"Git does not ignore {NOTE}: nothing written.")
    text = note(read(local), dt.datetime.now().astimezone())
    if local:
        print(text)
        return
    path = VAULT / NOTE
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=path.parent, prefix=".questions-", delete=False) as file:
        file.write(text)
    os.replace(file.name, path)
    print(f"{dt.datetime.now():%F %T} written: {NOTE}")


if __name__ == "__main__":
    main()
