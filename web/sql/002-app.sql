-- For the app. Run once, before deploying the Worker that uses it.
ALTER TABLE players ADD COLUMN apple TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS players_apple ON players (apple);

CREATE TABLE IF NOT EXISTS blocks (
  player TEXT NOT NULL,
  blocked TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (player, blocked)
);

CREATE TABLE IF NOT EXISTS reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  player TEXT NOT NULL,
  about TEXT NOT NULL,
  room TEXT,
  reason TEXT,
  created_at INTEGER NOT NULL
);
