#!/usr/bin/python3
"""Fetches Jose's own Garmin data for Desk, with Garmin's official Personal API (read-only, free).

    /usr/bin/python3 scripts/garmin.py setup     ask for the key, fetch 90 days, then fetch every morning
    /usr/bin/python3 scripts/garmin.py fetch     fetch now
    /usr/bin/python3 scripts/garmin.py remove    forget the key, stop fetching, delete the data

Desk makes no network calls and never sees the key. This script is the only part that talks to Garmin:
- the key lives in the Mac's Keychain and is typed by Jose, unseen, at `setup`;
- the only address it calls is personal.connectapi.garmin.com;
- the answers go to one file on this Mac, `~/Library/Application Support/Desk/garmin.json`: not the vault, not git.

Python's standard library only.
"""
import datetime
import getpass
import json
import os
import pathlib
import plistlib
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HOST = "https://personal.connectapi.garmin.com"
TOKEN = "/personalapitoken-service/personal-api/personal-api-key/token"
KEYS_PAGE = "https://connect.garmin.com/app/settings/personalApiToken"
SERVICE, ACCOUNT = "Desk Garmin", "desk"
FOLDER = pathlib.Path.home() / "Library/Application Support/Desk"
OUTPUT = FOLDER / "garmin.json"
LABEL = "app.desk.garmin"
AGENT = pathlib.Path.home() / "Library/LaunchAgents" / (LABEL + ".plist")
SECURITY = "/usr/bin/security"
FIRST_DAYS, DAYS, KEPT_DAYS = 90, 7, 400
CHUNK = 28
PAUSE = 1.0
HOURS = (8, 11)


class Problem(Exception):
    """A sentence for Jose."""


# MARK: The key

def save_key(key):
    # Through stdin, so that the key is never in the list of running programs.
    line = 'add-generic-password -U -s "{}" -a "{}" -w "{}"\n'.format(SERVICE, ACCOUNT, key)
    done = subprocess.run([SECURITY, "-i"], input=line, text=True, capture_output=True)
    if done.returncode != 0 or load_key() != key:
        raise Problem("The Keychain did not take the key.")


def load_key():
    done = subprocess.run([SECURITY, "find-generic-password", "-s", SERVICE, "-a", ACCOUNT, "-w"], text=True, capture_output=True)
    return done.stdout.strip() if done.returncode == 0 else None


# MARK: Garmin

class NoRedirect(urllib.request.HTTPRedirectHandler):
    """Python would send the key along to wherever an answer points. It goes to Garmin's address only: a redirect is an error."""

    def redirect_request(self, *_):
        return None


OPENER = urllib.request.build_opener(NoRedirect)


class Garmin:
    """`call(method, path, query, header)` returns the answer's text; the tests pass their own."""

    def __init__(self, key, call=None, pause=PAUSE):
        self.call = call or self.http
        self.pause = pause
        self.key = key
        self.bearer = None

    @staticmethod
    def http(method, path, query, authorization):
        url = HOST + path + ("?" + urllib.parse.urlencode(query) if query else "")
        request = urllib.request.Request(url, method=method, data=b"" if method == "POST" else None,
                                         headers={"Authorization": authorization, "Accept": "application/json, text/plain", "User-Agent": "desk-garmin/1"})
        with OPENER.open(request, timeout=30) as answer:
            return answer.read().decode("utf-8")

    def token(self):
        text = self.call("POST", TOKEN, None, "ApiKey " + self.key).strip()
        # Plain text today; an object or a quoted word would do too.
        if text[:1] in "{\"":
            found = json.loads(text)
            text = found if isinstance(found, str) else found.get("access_token") or found.get("token") or found.get("accessToken") or ""
        if not text:
            raise Problem("Garmin gave no access token.")
        return text

    def get(self, path, **query):
        if self.bearer is None:
            self.bearer = "Bearer " + self.token()
        time.sleep(self.pause)
        text = self.call("GET", path, query, self.bearer)
        return json.loads(text) if text.strip() else None


def explain(error):
    if isinstance(error, urllib.error.HTTPError):
        if error.code in (401, 403):
            return "Garmin refused the key. It may have expired: make a new one on {} and run setup again.".format(KEYS_PAGE)
        if error.code == 429:
            return "Garmin asks for a pause (too many calls). It tries again at the next run."
        return "Garmin answered with an error ({}).".format(error.code)
    if isinstance(error, (urllib.error.URLError, TimeoutError, OSError)):
        return "Garmin could not be reached."
    return str(error)


# MARK: Reading the answers

def clock(value):
    """"2026-12-21T23:41:00.0" or milliseconds of local time -> "23:41"."""
    if isinstance(value, (int, float)):
        return (datetime.datetime(1970, 1, 1) + datetime.timedelta(milliseconds=value)).strftime("%H:%M")
    if isinstance(value, str) and len(value) >= 16 and value[13] == ":":
        return value[11:16]
    return None


def whole(value):
    return int(round(value)) if isinstance(value, (int, float)) and not isinstance(value, bool) and value >= 0 else None


def dig(value, *names):
    for name in names:
        value = value.get(name) if isinstance(value, dict) else None
    return value


def listed(value, name=None):
    if name and isinstance(value, dict):
        value = value.get(name)
    return [item for item in value if isinstance(item, dict)] if isinstance(value, list) else []


def read_sleep(answer):
    for night in listed(answer):
        slept = whole(night.get("sleepTimeSeconds"))
        if night.get("calendarDate") and slept:
            yield night["calendarDate"], {
                "sleep_s": slept, "deep_s": whole(night.get("deepSleepSeconds")), "rem_s": whole(night.get("remSleepSeconds")),
                "bed": clock(night.get("sleepStartTimestampLocal")), "up": clock(night.get("sleepEndTimestampLocal")),
                "score": whole(dig(night, "sleepScores", "overall", "value")),
            }


def read_hrv(answer):
    for night in listed(answer, "hrvSummaries"):
        if night.get("calendarDate") and whole(night.get("lastNightAvg")):
            yield night["calendarDate"], {
                "hrv": whole(night["lastNightAvg"]), "hrv_low": whole(dig(night, "baseline", "balancedLow")),
                "hrv_high": whole(dig(night, "baseline", "balancedUpper")),
            }


def read_days(answer):
    for day in listed(answer, "data"):
        if day.get("calendarDate"):
            yield day["calendarDate"], {
                "resting_hr": whole(dig(day, "heartRate", "restingValue")), "battery_high": whole(dig(day, "bodyBattery", "maxValue")),
                "battery_low": whole(dig(day, "bodyBattery", "minValue")), "stress": whole(dig(day, "stress", "avgLevel")),
                "steps": whole(dig(day, "movement", "steps", "value")),
            }


def kind(key):
    """Garmin's activity types, in Desk's words."""
    key = (key or "").lower()
    for part, name in (("run", "Run"), ("cycl", "Ride"), ("bik", "Ride"), ("swim", "Swim"), ("walk", "Walk"), ("hik", "Walk"),
                       ("strength", "Strength"), ("yoga", "Mobility"), ("pilates", "Mobility"), ("mobility", "Mobility")):
        if part in key:
            return name
    return key.replace("_", " ").capitalize() or "Other"


def read_activities(answer):
    for item in listed(answer):
        seconds = whole(item.get("duration"))
        if item.get("activityId") and item.get("startTimeLocal") and seconds:
            yield {
                "id": "garmin-{}".format(item["activityId"]), "date": item["startTimeLocal"].replace(" ", "T")[:16],
                "type": kind(dig(item, "activityType", "typeKey")), "name": item.get("activityName") or "Activity",
                "duration_s": seconds, "distance_m": item.get("distance") or None, "avg_hr": whole(item.get("averageHR")),
            }


# MARK: Fetching

def load(path=None):
    try:
        known = json.loads((path or OUTPUT).read_text())
        return known if isinstance(known, dict) else {}
    except (OSError, ValueError):
        return {}


def fetch(garmin, known, today, days):
    """The known days and activities with the last `days` fetched again. A part Garmin refuses keeps what was known."""
    by_day = {day["date"]: day for day in known.get("days", [])}
    activities = {item["id"]: item for item in known.get("activities", [])}
    problems, answered = [], 0
    end = today
    first = today - datetime.timedelta(days=days - 1)
    while end >= first:
        start = max(first, end - datetime.timedelta(days=CHUNK - 1))
        a, b = start.isoformat(), end.isoformat()
        for read, path, query in (
            (read_sleep, "/sleep-service/sleep/dailySleepSummariesByDate", {"startDate": a, "endDate": b}),
            (read_hrv, "/hrv-service/hrv/daily/{}/{}".format(a, b), {}),
            (read_days, "/usersummary-service/v2/dailysummaries", {"startDate": a, "endDate": b}),
        ):
            try:
                for date, found in read(garmin.get(path, **query)):
                    day = by_day.setdefault(date, {"date": date})
                    day.update({name: value for name, value in found.items() if value is not None})
                answered += 1
            except Problem:
                raise
            except (OSError, ValueError) as error:
                # A refused key is refused everywhere: say so at once.
                if garmin.bearer is None or getattr(error, "code", None) in (401, 429):
                    raise
                problems.append(explain(error))
        try:
            for item in read_activities(garmin.get("/activitylist-service/activities/search/activities", startDate=a, endDate=b, limit=99)):
                activities[item["id"]] = item
            answered += 1
        except (OSError, ValueError) as error:
            problems.append(explain(error))
        end = start - datetime.timedelta(days=1)
    if not answered:
        raise Problem(problems[0])
    oldest = (today - datetime.timedelta(days=KEPT_DAYS)).isoformat()
    result = {
        "updated": datetime.datetime.now().isoformat(timespec="minutes"),
        "days": [by_day[date] for date in sorted(by_day) if date >= oldest],
        "activities": [item for item in sorted(activities.values(), key=lambda item: item["date"]) if item["date"] >= oldest],
    }
    return result, sorted(set(problems))


def save(result, path=None):
    path = path or OUTPUT
    path.parent.mkdir(parents=True, exist_ok=True)
    draft = path.with_suffix(".new")
    # Only for him: health data.
    with os.fdopen(os.open(str(draft), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as file:
        json.dump(result, file, indent=1, ensure_ascii=False)
    draft.replace(path)


def run(days=None):
    key = load_key()
    if not key:
        raise Problem("There is no key yet. Run: /usr/bin/python3 scripts/garmin.py setup")
    known = load()
    result, problems = fetch(Garmin(key), known, datetime.date.today(), days or (DAYS if known.get("days") else FIRST_DAYS))
    save(result)
    print("{} days and {} activities are in {}".format(len(result["days"]), len(result["activities"]), OUTPUT))
    for problem in problems:
        print("Not everything came: " + problem)


# MARK: Setting it up

def setup():
    print("Make a key on " + KEYS_PAGE + " (Create Key). Garmin shows it once.")
    key = getpass.getpass("Paste it here, it stays invisible, then press Return: ").strip()
    if len(key) < 8 or any(c.isspace() or c in "\"\\" for c in key):
        raise Problem("That does not look like a key. Nothing was saved.")
    # A key Garmin refuses is not kept.
    Garmin(key).token()
    save_key(key)
    run(FIRST_DAYS)
    script = FOLDER / "garmin.py"
    if pathlib.Path(__file__).resolve() != script.resolve():
        shutil.copyfile(__file__, script)
    AGENT.parent.mkdir(parents=True, exist_ok=True)
    with AGENT.open("wb") as file:
        plistlib.dump({
            "Label": LABEL, "ProgramArguments": ["/usr/bin/python3", str(script), "fetch"],
            "StartCalendarInterval": [{"Hour": hour, "Minute": 10} for hour in HOURS],
            "StandardOutPath": str(FOLDER / "garmin.log"), "StandardErrorPath": str(FOLDER / "garmin.log"),
        }, file)
    domain = "gui/{}".format(os.getuid())
    subprocess.run(["/bin/launchctl", "bootout", domain + "/" + LABEL], capture_output=True)
    done = subprocess.run(["/bin/launchctl", "bootstrap", domain, str(AGENT)], text=True, capture_output=True)
    if done.returncode != 0:
        raise Problem("The data is there, but the daily job could not be started: " + done.stderr.strip())
    print("Done. It fetches again every day at {}.".format(" and ".join("{}:10".format(hour) for hour in HOURS)))


def remove():
    subprocess.run(["/bin/launchctl", "bootout", "gui/{}/{}".format(os.getuid(), LABEL)], capture_output=True)
    subprocess.run([SECURITY, "delete-generic-password", "-s", SERVICE, "-a", ACCOUNT], capture_output=True)
    for path in (AGENT, OUTPUT, FOLDER / "garmin.py", FOLDER / "garmin.log"):
        if path.exists():
            path.unlink()
    print("Gone: the key, the daily job and the data. Delete the key on {} too.".format(KEYS_PAGE))


def main(words):
    actions = {"setup": setup, "fetch": run, "remove": remove}
    if len(words) != 1 or words[0] not in actions:
        print(__doc__)
        return 2
    try:
        actions[words[0]]()
        return 0
    except (Problem, OSError, ValueError) as error:
        print(explain(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
