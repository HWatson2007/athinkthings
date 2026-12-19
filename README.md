# aThinkThings

A schedule manager for the Linux desktop, written in Flutter (Dart). Data stays on your machine unless you turn on [sync](#sync).

## Running

You need Flutter 3.50 or later and the Linux desktop toolchain (`flutter doctor` checks both).
The first build also downloads a prebuilt SQLite library, published with the releases of the
[`sqlite3`](https://pub.dev/packages/sqlite3) package, and ships it with the app.

```bash
flutter run -d linux
```

To make a release build:

```bash
flutter build linux --release
```

The result is in `build/linux/x64/release/bundle/`. Copy the whole directory and run the
`athinkthings` binary inside it.

## Installing

On Ubuntu and other Debian-based systems, build a package and install it:

```bash
packaging/build-deb.sh
```

```bash
sudo apt install ./build/deb/athinkthings_*.deb
```

This adds aThinkThings to the application menu and an `athinkthings` command. The version comes
from `pubspec.yaml`. A package built on one distribution release may not run on older ones.

To uninstall, run `sudo apt remove athinkthings`. Your data is left in place.

## Fonts

The UI uses Ubuntu Sans (shipped with Ubuntu) and falls back to the system default font when it is
not installed.

## Rendering

The app turns off Impeller, Flutter's default renderer, and draws with Skia to use less GPU memory.
The switch is in `linux/runner/my_application.cc`.

## Features

**Schedule** shows one day, split into all-day entries and a timeline. Type into the box at the top
and press Enter to add. Start with a time (such as `9:30 Standup`) to make a timed entry.

**Directory** is a hierarchy of folders inside folders. Right-click or hover to create, rename, move
and delete, or drag items around.

**Details**: select a task to change its title, date, time and folder, write a note, and read the
full history of operations on it.

**Note revisions**: `Ctrl+S`, the Save button or leaving the field creates a new revision. Each one
has a line diff and can be restored. Restoring creates a new revision and keeps the ones in between.

**Time zone**: choose one at the bottom left, or follow the system.

**Trash**: deleting loses nothing, and items can be restored at any time.

| Shortcut | Action |
| --- | --- |
| `Ctrl+1` / `Ctrl+2` | Schedule / Directory |
| `Ctrl+N` | New task |
| `Alt+←` / `Alt+→` / `Alt+T` | Previous day / next day / today |
| `Ctrl+S` or `Ctrl+Enter` | Save the note |
| `Esc` | Discard a single-line edit / close details |

## Time and time zones

- Every operation on a task or folder records when it happened (UTC) and the time zone in use.
- A **timed entry** is a fixed instant. Changing time zone converts its time, and possibly its date.
- An **all-day entry** is only a date and does not move between time zones.
- Zone rules are read from the system's `/usr/share/zoneinfo` and update with the system.

## Data

Data is kept in a SQLite database, `~/.local/share/athinkthings/athinkthings.db` by default
(following `XDG_DATA_HOME`). The `ATHINKTHINGS_DATA_DIR` environment variable overrides the
directory.

| Table | Contents |
| --- | --- |
| `items` | each task and folder as it is now; read at startup |
| `events` | one row for each operation, only appended to, and whether the sync server has it; read when an item is opened |
| `settings` | the theme and time zone, and the sync server and token; current values only |

An operation and the change it makes are written in one transaction. To back up, close the app and
copy the directory. Only one instance can open the same data at a time.

### Upgrading from `journal.jsonl`

Versions before 0.4.0 kept their data in `journal.jsonl`. It is imported when the app first starts
without a database, and then renamed to `journal.jsonl.bak`. Of the old theme and time zone changes
only the latest value is imported.

Earlier versions cannot read the database, so replace any installed copy: one started afterwards
shows no data.

## Sync

Optional. Each device keeps its own database and works without a connection. With sync on,
devices exchange their operations (the rows of `events`) through a small server, and end up with
the same data. The server is one you run yourself; it is in `server/`.

**How devices agree.** Every operation has a unique id and a time. A device sends the operations
the server does not have, asks for those it does not have, and rebuilds its items by applying all
of them in order of time (equal times by id). The same operations in any order give the same
items, so a device can be offline for as long as it likes.

- If two devices change the same thing, the later change wins. For a note the other revision
  stays in its history and can be restored.
- A new operation is stamped later than every operation the device has seen, so a slow clock
  cannot make a change apply before what it was based on.
- A move that would put a folder inside itself, because of a move made on another device, is
  skipped on every device.
- The theme and time zone are not synced; each device keeps its own.

**Setting up the server.** It is a Cloudflare Worker with a D1 database, which fits the free
plan. You need a Cloudflare account, Node.js and [pnpm](https://pnpm.io/installation).

```bash
cd server
pnpm install
pnpm exec wrangler login
pnpm exec wrangler d1 create athinkthings
```

Put the `database_id` it prints into `server/wrangler.jsonc`, then:

```bash
pnpm exec wrangler d1 execute athinkthings --remote --file=schema.sql
openssl rand -hex 32
pnpm exec wrangler secret put SYNC_TOKEN
pnpm exec wrangler deploy
```

The random string from `openssl` is the token: paste it when asked. `deploy` prints the address
of the server. In the app, open **Sync** at the bottom left, enter the address and the token,
and press Turn on. Use the same address and token on every device. Without a token set the
server refuses everything.

**Good to know.**

- The server holds all your text unencrypted, and the token is kept unencrypted in the local
  database. Anyone with the token can read and write everything. If it leaks, set a new one with
  `wrangler secret put SYNC_TOKEN` and enter it on each device.
- Only `https` addresses are accepted, apart from `localhost` for development.
- Operations made while the server cannot be reached are kept and sent later. The sidebar shows
  how many are waiting, or what went wrong.
- Pointing the app at a different server sends it everything again and reads it from the start.
  Turning sync off keeps the data on the device.
- One operation can carry at most 1,000,000 characters (a note revision).
- Version 3 of the database, which holds the sync state, cannot be opened by earlier versions.

## Layout

```
lib/core/   dates, time zones, time parsing, line diff (no UI)
lib/data/   events, the database, journal import, application state (Store), syncing
lib/ui/     the interface
test/       unit and widget tests
server/     the sync server (a Cloudflare Worker) and its tests
packaging/  icon, menu entry and the Debian package script
```

```bash
flutter test
```

The server has its own tests. They start the Worker on a local copy of D1, so nothing leaves the
machine.

```bash
cd server && pnpm install && pnpm test
```

To run the sync test against a server, start one with `pnpm exec wrangler dev --var SYNC_TOKEN:some-long-token`
and set `SYNC_URL` and `SYNC_TOKEN` when running `flutter test test/sync_test.dart`.

The time zone test compares every zone with the output of the system `date` command.
