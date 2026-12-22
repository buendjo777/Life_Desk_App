"""Checks `garmin.py` against made-up answers in the shape of Garmin's own specification. No internet, no Keychain.

    /usr/bin/python3 scripts/test_garmin.py
"""
import datetime
import http.server
import json
import pathlib
import stat
import sys
import tempfile
import threading
import unittest
import urllib.error

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import garmin  # noqa: E402

TODAY = datetime.date(2026, 11, 11)


def answers(path, query):
    if "sleep-service" in path:
        return [{"calendarDate": "2026-11-11", "sleepTimeSeconds": 25200, "deepSleepSeconds": 5400, "remSleepSeconds": 6000,
                 "sleepStartTimestampLocal": "2026-11-10T23:41:00.0", "sleepEndTimestampLocal": 1794381120000,
                 "sleepScores": {"overall": {"value": 81, "qualifierKey": "GOOD"}}},
                {"calendarDate": "2026-11-10", "sleepTimeSeconds": None}]
    if "hrv-service" in path:
        return {"hrvSummaries": [{"calendarDate": "2026-11-11", "lastNightAvg": 62, "baseline": {"balancedLow": 55, "balancedUpper": 78}}]}
    if "dailysummaries" in path:
        return {"data": [{"calendarDate": "2026-11-11", "heartRate": {"restingValue": 49}, "bodyBattery": {"maxValue": 88, "minValue": 21},
                          "stress": {"avgLevel": -1}, "movement": {"steps": {"value": 8123}}}]}
    return [{"activityId": 7, "activityName": "Morning run", "activityType": {"typeKey": "trail_running"}, "startTimeLocal": "2026-11-09 07:30:18",
             "distance": 6100.4, "duration": 2400.9, "averageHR": 151.0}]


class Fake:
    def __init__(self, fail=None):
        self.calls, self.fail = [], fail or (lambda path: None)

    def __call__(self, method, path, query, authorization):
        self.calls.append((method, path, query, authorization))
        error = self.fail(path)
        if error:
            raise urllib.error.HTTPError(path, error, "", None, None)
        return "a.b.c\n" if method == "POST" else json.dumps(answers(path, query))


def fetched(fake, known=None, days=7):
    return garmin.fetch(garmin.Garmin("the-key", call=fake, pause=0), known or {}, TODAY, days)


class GarminTests(unittest.TestCase):
    def test_reads_the_answers(self):
        fake = Fake()
        result, problems = fetched(fake)
        self.assertEqual(problems, [])
        self.assertEqual(result["days"], [{"date": "2026-11-11", "sleep_s": 25200, "deep_s": 5400, "rem_s": 6000, "bed": "23:41", "up": "07:12", "score": 81,
                                           "hrv": 62, "hrv_low": 55, "hrv_high": 78, "resting_hr": 49, "battery_high": 88, "battery_low": 21, "steps": 8123}])
        self.assertEqual(result["activities"], [{"id": "garmin-7", "date": "2026-11-09T07:30", "type": "Run", "name": "Morning run",
                                                 "duration_s": 2401, "distance_m": 6100.4, "avg_hr": 151}])

    def test_the_key_goes_only_to_the_token_address(self):
        fake = Fake()
        fetched(fake)
        self.assertEqual([call for call in fake.calls if "the-key" in str(call)], [("POST", garmin.TOKEN, None, "ApiKey the-key")])
        self.assertEqual({call[3] for call in fake.calls[1:]}, {"Bearer a.b.c"})
        self.assertTrue(all(call[0] == "GET" for call in fake.calls[1:]))

    def test_the_key_does_not_follow_a_redirect(self):
        asked = []

        class Elsewhere(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                asked.append(self.path)
                self.send_response(302)
                self.send_header("Location", "/elsewhere")
                self.end_headers()

            do_GET = do_POST

            def log_message(self, *_):
                pass

        server = http.server.HTTPServer(("127.0.0.1", 0), Elsewhere)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        host, garmin.HOST = garmin.HOST, "http://127.0.0.1:{}".format(server.server_port)
        try:
            with self.assertRaises(urllib.error.HTTPError):
                garmin.Garmin("the-key", pause=0).token()
        finally:
            garmin.HOST = host
            server.shutdown()
            server.server_close()
        self.assertEqual(asked, [garmin.TOKEN])

    def test_long_spans_are_cut_up(self):
        fake = Fake()
        fetched(fake, days=90)
        starts = [call[2]["startDate"] for call in fake.calls if "sleep-service" in call[1]]
        self.assertEqual(starts, ["2026-10-15", "2026-09-17", "2026-08-20", "2026-08-14"])

    def test_a_missing_part_keeps_what_was_known(self):
        known = {"days": [{"date": "2026-11-11", "hrv": 40}, {"date": "2020-01-01", "hrv": 1}], "activities": []}
        result, problems = fetched(Fake(lambda path: 500 if "hrv" in path else None), known)
        self.assertEqual([(day["date"], day["hrv"], day["sleep_s"]) for day in result["days"]], [("2026-11-11", 40, 25200)])
        self.assertEqual(problems, ["Garmin answered with an error (500)."])

    def test_a_refused_key_stops_at_once(self):
        fake = Fake(lambda path: 401)
        with self.assertRaises(urllib.error.HTTPError) as caught:
            fetched(fake)
        self.assertEqual(len(fake.calls), 1)
        self.assertIn("expired", garmin.explain(caught.exception))

    def test_the_file_is_private(self):
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder) / "Desk" / "garmin.json"
            garmin.save({"days": []}, path)
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
            self.assertEqual(garmin.load(path), {"days": []})
            path.write_text("not json")
            self.assertEqual(garmin.load(path), {})


if __name__ == "__main__":
    unittest.main()
