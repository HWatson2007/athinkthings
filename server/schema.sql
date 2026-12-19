-- Every operation any device has made. Rows are only ever added: `seq` is the
-- order in which the server received them, and devices ask for what is after
-- the last `seq` they have seen. AUTOINCREMENT keeps a number from being reused.
CREATE TABLE IF NOT EXISTS events (
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  id TEXT NOT NULL UNIQUE,
  at TEXT NOT NULL,
  zone TEXT NOT NULL,
  type TEXT NOT NULL,
  item_id TEXT NOT NULL,
  data TEXT NOT NULL
);
