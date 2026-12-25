# aThinkThings: guide to the code

A schedule manager and time tracker for the Linux desktop and Android, written in Flutter. Each
device keeps its data in a local SQLite database; an optional small server relays changes between
devices. [README.md](README.md) says what the app does for its user. This file says how the code
is put together and what is easy to get wrong. Update it when the structure or a rule changes.

## Before running the app

By default it opens the user's real data (`~/.local/share/athinkthings`), may upgrade the database
(older versions then refuse to open it), and syncs if that data is set up to. Run development
builds on an empty folder:

```bash
ATHINKTHINGS_DATA_DIR=/tmp/att-dev flutter run -d linux
```

Do not run on a copy of real data either: it carries the sync server and token, so test changes
would reach the real server.

## Commands

```bash
flutter analyze
flutter test
dart format lib test tool
cd server && pnpm install && pnpm test   # the sync server, run locally
```

## Map

```
lib/main.dart       startup: data folder, zones, database, Store, SyncService
lib/host.dart       Android method channel (data folder, current zone)
lib/core/           no Flutter: CivilDate, time zones (reads TZif), time input, line diff
lib/data/
  event.dart          LogEvent and every EventType
  item.dart           Item (folder or task), Schedule (AllDay or Timed)
  time_record.dart    TimeRecord, Pause, Mark
  apply.dart          the rules that turn an event into a change; replay
  store.dart          app state (ChangeNotifier): queries and operations on items
  time_store.dart     the same for time records (`part of` store.dart, an extension)
  storage.dart        the Storage interface; setting keys
  sqlite_storage.dart schema, upgrades, transactions
  sync.dart           SyncService: push, pull, merge
  open_data.dart      locks and opens the data folder
  journal.dart        reads the data of versions before 0.4.0, to import it
lib/ui/
  app.dart            the shell: layout, shortcuts, Back, what floats over the page
  app_state.dart      UiState (view, date, selection, drafts), AppScope
  schedule_view, directory_view, time_view, trash_view, more_view   the pages
  sidebar.dart        desktop sidebar; the phone's bottom bar (PhoneBar, drawn by dock.dart)
  detail_panel        right-hand panel of a task or folder   (both built on side_panel)
  record_panel        right-hand panel of a time record
  timer.dart          timer card, floating timer, live duration
  day_header, history_list, notes, task_time, pickers, sync_view, item_actions
  widgets, glass, theme, format    shared widgets, surfaces, design tokens, text formats
  liquid.dart         liquid glass (Android only)
  fonts.dart          loads the UI fonts from their files
  gliding_column.dart rows that glide when their order changes
server/             Cloudflare Worker + D1 (src/index.js, schema.sql), with its own tests
android/, linux/    platform hosts
packaging/          the Debian package
tool/, assets/      time zone rules shipped for Android
```

`time_store.dart` is a part of `store.dart`: to call its methods, import `data/store.dart`.

## How data works

Every operation on a task, folder or time record is an immutable `LogEvent`
(`id, at, zone, type, itemId, data`). The `events` table is only appended to; `items` and
`records` hold the current state derived from it. Settings are not events.

- **A change:** UI → `Store` method → event → rule in `apply.dart` → `Storage.save` or
  `saveRecord` writes the event and the new state in one transaction → memory is updated →
  listeners are told. A failed write changes nothing and sets `store.error`.
- **Sync:** `SyncService` sends unsent events and pulls the others, and `Storage.merge` rebuilds
  `items` and `records` by replaying **all** events in `(at, id)` order. The server only stores
  and returns events; it does not interpret them.

Rules to keep:

- Apply rules are deterministic and return null for an event that no longer makes sense, so every
  device skips it alike. Unknown types are skipped, and kept.
- Make events only through `Store`, which stamps each one later than every event it knows of, so
  a slow clock cannot put an effect before its cause.
- Events already written never change: read a new `data` field as optional.
- Deleting is soft; history is never removed.
- Instants are UTC, shown in `store.zone`. A timed task is an instant, an all-day one a date.
  Take the time from `store.now`, not `DateTime.now()`.
- An unfinished record has no `end`; durations are worked out from stored instants. One is timed
  at a time and the others wait paused: `Store` pauses the rest (one `timePause` each) when a timer
  starts or goes on. After a sync several can still be ticking. `runningRecords` lists all
  unfinished ones, paused too; the first is what the controls act on (`activeRecord`).

## Common changes

- **New operation:** constant in `EventType` → case in `applyEvent` or `applyTimeEvent` → method
  in `Store` or `TimeStore` using `_commit` or `_track` (log nothing if nothing changes) → wording
  in `history_list.dart` → tests, including a two-device merge.
- **New field:** the class, and `Item.takeStateOf` or `TimeRecord.copy` (miss it and the value is
  lost) → apply rule → columns, row functions and upgrade in `sqlite_storage.dart` → the `fields`
  helpers in the tests.
- **Schema change:** raise `_schemaVersion`, add a step to `_upgrades` and update `_schema`. Older
  apps can then no longer open the data: say so in the README and the release notes.
- **New event type that others may already have received** (they keep what they cannot apply):
  also raise the version and replay in the upgrade, as version 4 does. Otherwise it takes effect
  only at the next sync that brings something new.
- **New `Storage` method:** `TestStorage` in `test/support.dart` implements the interface too.

## UI rules

- Pages are not routes: `UiState.view` picks one. Dialogs and menus use `showGlassDialog` and
  `showGlassMenu`.
- A field whose unsaved text must not be lost registers with `ui.drafts` (`CommitField`, the
  note fields and the directory's new-item row do). Navigation saves drafts first; do the same before an action that hides or changes
  what is being edited.
- Under 600 wide is the phone layout (`isCompact`); under 1180 the right panels float. The Linux
  window is at least 960×600. `touchScreen` (Android) is about input: nothing there may need
  hover, a right click or a drag.
- The children of the shell's `Stack` are keyed. Without keys, the bar coming and going would
  rebuild the panel and lose what is being typed.
- On a phone, scrolling pages end with `barClearance`. Every `TextField` has
  `onTapOutside: dropFocus`.
- Look: glass surfaces without outlines, capsules or `squircle`, large text. Colours come from
  `context.palette`, sizes from `FontSize`, styles from `sans`, `mono` and
  `monoSpan` (lengths of time).
- Cost: never animate `FontWeight` (each new weight costs tens of ms on Linux). Blur only where
  something lies behind (GPU memory). Linux draws with Skia, not Impeller
  (`linux/runner/my_application.cc`). `Glass.blur` and `Glass.liquid` must not change while the
  widget lives.
- For the passing of time the app rebuilds once a minute (`ui.tick`); only `LiveDuration` does
  every second.

## Tests

`test/support.dart` has `TestStorage` (SQLite in memory; `failing` makes writes fail),
`FakeClock`, `makeStore`, `pumpApp`, and `Device` for merges between two devices. For Android
behaviour use `TargetPlatformVariant.only(TargetPlatform.android)` and a phone size.

| Files | Cover |
| --- | --- |
| `store_test`, `time_test` | the data layer |
| `merge_test`, `sync_test` | merging and upgrades; syncing against `fake_server.dart` |
| `app_test`, `phone_test`, `time_ui_test`, `liquid_test` | the interface |
| `core_test`, `zone_archive_test` | `lib/core`; zones are compared with the system's `date` |

The sync test against a real server is skipped unless `SYNC_URL` and `SYNC_TOKEN` are set.

## Conventions and releases

- English for code, UI, documents and commit messages.
- Commit, tag and publish only when the maintainer asks. The sync token is theirs: never print or
  commit it.
- A release: raise `version:` in `pubspec.yaml` in the same commit as the changes; before
  committing, build both packages (`packaging/build-deb.sh`, and
  `flutter build apk --release --target-platform android-arm64`); tag `vX.Y.Z`, annotated, with
  the message `aThinkThings X.Y.Z`; push `master` and that tag; make a GitHub Release with
  `athinkthings_X.Y.Z_amd64.deb`, `athinkthings_X.Y.Z_arm64.apk`, what is new, how to install and
  SHA-256 sums.
- The APK is signed with the debug key of the machine that builds it, so updates must be built on
  the same machine.
