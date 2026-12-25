# aThinkThings

A schedule manager and time tracker for the Linux desktop and for Android phones, written in Flutter (Dart). Data stays on your device unless you turn on [sync](#sync).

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

## Android

The same app runs on Android 8 (API 26) and later. On a screen narrower than 600 dp it has one
column with a bar at the bottom (**Schedule**, **Directory**, **Time**, **More**); **More** is a
page with the calendar, the trash, sync, the time zone and the theme. Tap a task to open its
details, and use Back to close them. Press and hold a row in the directory for its menu (rename,
move, delete, add inside a folder); on a touch screen there is no dragging, so items are moved with
**Move to…**. A new task or folder being typed is given up with the **✕** at the end of its row,
and hiding the keyboard lets the field go.

A round button floats above the bar and starts a [time record](#time-records). While one runs, the
button shows how long it has been; tap it to pause, flag a moment, finish, or open the record, and
to start another or go back to a paused one.

You need the Android SDK (`flutter doctor` checks it). The first build downloads Gradle and the
Android NDK, which is large and takes several minutes. To build an APK for current phones (64-bit
ARM):

```bash
flutter build apk --release --target-platform android-arm64
```

The result is `build/app/outputs/flutter-apk/app-release.apk`. Copy it to the phone and open it
(allow installing from that source when asked). The package is signed with the debug key of the
machine that built it, because the app is not distributed through a store; an update can only be
installed over the version it replaces if it was built on the same machine, otherwise uninstall
first (the data is then gone, so turn on [sync](#sync) beforehand).

On the phone the data is kept in the app's private storage, which no other app can read. Android's
own cloud backup is switched off for the app, because it would copy the sync token. Use sync to
keep the data safe and to move it to another phone.

## Fonts

The UI uses Ubuntu Sans (shipped with Ubuntu) and falls back to the system default font when it is
not installed, as it is not on Android, where the system font is used.

## Rendering

On Linux the app turns off Impeller, Flutter's default renderer, and draws with Skia to use less
GPU memory. The switch is in `linux/runner/my_application.cc`.

On Android it keeps Impeller, and the surfaces that float over other content (the bottom bar,
menus, dialogs and messages) are liquid glass, drawn by
[g1455](https://github.com/PlugFox/g1455): they bend what lies behind them. The chosen item of the
bar is carried to the next one by a drop of clear glass, which can also be dragged. The top of the
Directory, the status bar included, is blurred as the list scrolls under it. Linux keeps the plain
frosted glass.

## Features

**Schedule** shows one day, split into all-day entries and a timeline. Type into the box at the top
and press Enter to add. Start with a time (such as `9:30 Standup`) to make a timed entry. A done
all-day entry sinks to the bottom of its section; the timeline stays in order of time.

**Directory** is a hierarchy of folders inside folders. Right-click or hover to create, rename, move
and delete, or drag items around. In each folder the done tasks sink to the bottom. The **⋯**
button (by the title, staying at the top of a phone's screen) can leave completed tasks out
altogether.

**Details**: select a task to change its title, date, time and folder, write a note, and read the
full history of operations on it.

**Note revisions**: `Ctrl+S`, the Save button or leaving the field creates a new revision. Each one
has a line diff and can be restored. Restoring creates a new revision and keeps the ones in between.

**Time zone**: choose one at the bottom left, or follow the system.

**Trash**: deleting loses nothing, and tasks, folders and time records can be restored at any
time. A deleted item can be
opened and read; until it is restored, the only change possible is adding lines to the end of its
note (each addition is a revision). Restore it from its details, or with a right click or long
press.

| Shortcut | Action |
| --- | --- |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+3` | Schedule / Directory / Time |
| `Ctrl+N` | New task |
| `Alt+←` / `Alt+→` / `Alt+T` | Previous day / next day / today |
| `Ctrl+S` or `Ctrl+Enter` | Save the note |
| `Esc` | Discard a single-line edit / close details |

## Time records

A record is a stretch of time you spent: when it started and ended, the pauses in it, the tasks it
went to (none, one or several), the moments you flagged, and a note.

**The timer** is under the calendar in the sidebar. Press ▶ to start it; while it runs the card has
pause, flag and finish (✓). Touching the card elsewhere opens the records, or the running one. The
timer is worked out from the moments you pressed, so it keeps counting while the app is closed.
Finishing while paused ends the record where the pause began.

**Several things at once:** one record is timed at a time, and others can wait, paused. On a paused
record the flag button gives way to **+**, which starts another. The waiting ones are listed under
the timer, each with ▶ to go back to it, which pauses the one that was running. Where the window is
too short for the list, a number beside the time says how many wait, and they are on the **Time**
page. A record stays unfinished, and on the timeline of each day since it started, until you press
✓ on it.

**Time** (`Ctrl+3`) shows one day as a timeline, with the time recorded that day and that week, the
total for each task, and the stretches between records that are not accounted for. A record that
crosses midnight is counted on each day for the part that falls in it. **Add time** enters a stretch
afterwards.

**A record** can be opened to correct its start, end and pauses, link or unlink tasks, label or
remove flags, and write a note. Every change is kept in its history, with what it was before, and
note revisions can be compared and restored as for tasks. A deleted record goes to the trash.

A task's details show the time spent on it, and can start a timer for it, go on with its paused
one, or add the task to the current record. Starting or going on pauses whatever else was running.

## Time and time zones

- Every operation on a task, folder or time record says when it happened (UTC) and the time zone
  in use.
- A time record's moments are fixed instants, shown in the chosen zone, which also decides the day
  they fall on.
- A **timed entry** is a fixed instant. Changing time zone converts its time, and possibly its date.
- An **all-day entry** is only a date and does not move between time zones.
- Zone rules are read from the system's `/usr/share/zoneinfo` and update with the system. Android
  has no such directory, so the app ships its own copy (`assets/zoneinfo.bin`, made by
  `dart run tool/pack_zones.dart` from a system's zoneinfo) and takes the name of the current zone
  from the phone. Its rules are as old as the release; the zone is looked up again whenever the
  app comes back to the front, so travelling is followed.

## Data

Data is kept in a SQLite database, `~/.local/share/athinkthings/athinkthings.db` by default
(following `XDG_DATA_HOME`). The `ATHINKTHINGS_DATA_DIR` environment variable overrides the
directory. On Android it is in the app's private folder.

| Table | Contents |
| --- | --- |
| `items` | each task and folder as it is now; read at startup |
| `records` | each time record as it is now; read at startup |
| `events` | one row for each operation, only appended to, and whether the sync server has it; read when an item or record is opened |
| `settings` | the theme and time zone, and the sync server and token; current values only |

An operation and the change it makes are written in one transaction. To back up, close the app and
copy the directory. Only one instance can open the same data at a time.

Version 4 of the database, which added time records, cannot be opened by earlier versions of the
app.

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
items and time records, so a device can be offline for as long as it likes.

- If two devices change the same thing, the later change wins. For a note the other revision
  stays in its history and can be restored.
- A new operation is stamped later than every operation the device has seen, so a slow clock
  cannot make a change apply before what it was based on.
- If two devices each start a timer before they sync, both records are kept and both run, the
  timer's buttons working the one started later, until one of them is paused, finished or chosen.
- A move that would put a folder inside itself, because of a move made on another device, is
  skipped on every device.
- The theme, time zone and whether the Directory lists completed tasks are not synced; each device
  keeps its own.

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
of the server. In the app, open **Sync** at the bottom left (on a phone, under **More**), enter the address and the token,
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
- Update every device to see time records on it. An app without them keeps their operations, and
  shows them once updated. The server is the same, so it needs no new deployment.

## Layout

[AGENTS.md](AGENTS.md) says how the code is put together, for anyone (or any agent) changing it.

```
lib/core/   dates, time zones, time parsing, line diff (no UI)
lib/data/   events, the database, journal import, application state (Store), time records, syncing
lib/ui/     the interface
test/       unit and widget tests
server/     the sync server (a Cloudflare Worker) and its tests
packaging/  icon, menu entry and the Debian package script
android/    the Android app around it: the host channel (data folder, time zone), icon, manifest
assets/     time zone rules for Android
tool/       the script that makes them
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
