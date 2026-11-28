/// Reads the JSON Lines journal, one event per line, in which earlier versions
/// kept their data. It is only read, to import it.
library;

import 'dart:convert';
import 'dart:io';

import 'event.dart';

/// The events of a journal and the number of lines that could not be read.
({List<LogEvent> events, int damagedLines}) readJournal(File file) {
  final events = <LogEvent>[];
  var damaged = 0;
  final text = utf8.decode(file.readAsBytesSync(), allowMalformed: true);
  for (final line in text.split('\n')) {
    if (line.trim().isEmpty) continue;
    final event = LogEvent.tryDecode(line);
    if (event == null) {
      damaged++;
    } else {
      events.add(event);
    }
  }
  return (events: events, damagedLines: damaged);
}
