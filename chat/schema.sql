-- What the chat keeps. No names and no addresses: a visitor is a scrambled number that is deleted the next day.
-- In visitors, a "+" in front counts what was kept without a new answer, and "+" alone is everybody's.
CREATE TABLE IF NOT EXISTS days (day TEXT PRIMARY KEY, salt TEXT NOT NULL, answers INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS visitors (day TEXT NOT NULL, who TEXT NOT NULL, answers INTEGER NOT NULL, PRIMARY KEY (day, who));
CREATE TABLE IF NOT EXISTS questions (
  id INTEGER PRIMARY KEY, asked TEXT NOT NULL, chat TEXT NOT NULL, language TEXT NOT NULL,
  sheet TEXT, kind TEXT NOT NULL, question TEXT NOT NULL, answer TEXT NOT NULL
);
