import 'event.dart';
import 'item.dart';
import 'time_record.dart';

/// What is needed to start: the items and time records as they are now, the
/// settings, and when the latest operation happened (null if there is none).
typedef Snapshot = ({
  List<Item> items,
  List<TimeRecord> records,
  Map<String, String> settings,
  DateTime? lastEventAt,
});

/// Names of the settings.
abstract final class SettingKey {
  static const timezone = 'timezone';
  static const theme = 'theme';

  /// 'true' where the Directory leaves out completed tasks.
  static const hideDone = 'directory.hideDone';

  /// Where this device syncs to; missing means it does not.
  static const syncUrl = 'sync.url';
  static const syncToken = 'sync.token';

  /// The last position read from the server, as a number in text.
  static const syncCursor = 'sync.cursor';
}

/// The data could not be read or written.
class StorageException implements Exception {
  StorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where the data is kept. Every method throws [StorageException] on failure.
abstract interface class Storage {
  /// Items are listed in creation order.
  Snapshot load();

  /// Records an operation together with the item as it is afterwards. Either
  /// both are written or neither is.
  void save(LogEvent event, Item item);

  /// As [save], for an operation on a time record.
  void saveRecord(LogEvent event, TimeRecord record);

  /// Replaces a setting; null removes it. Settings have no history.
  void saveSetting(String key, String? value);

  /// Takes in operations held by the sync server, so they are not sent back to
  /// it. Those already held (same id) are ignored, so this can be repeated
  /// safely. If any is new, the items and records are rebuilt from all the
  /// operations.
  /// Returns how many were new.
  int merge(Iterable<LogEvent> events);

  /// Operations that the sync server is not known to have, oldest first.
  List<LogEvent> unpushed(int limit);

  int unpushedCount();

  /// Notes that the sync server has these operations.
  void markPushed(Iterable<String> ids);

  /// Notes that the sync server has none of the operations, for when the
  /// server is another one.
  void forgetPushed();

  /// The value of a setting, or null.
  String? setting(String key);

  /// Every operation on an item or a time record, oldest first.
  List<LogEvent> historyOf(String id);
}
