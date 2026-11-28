import 'event.dart';
import 'item.dart';

/// What is needed to start: the items as they are now, and the settings.
typedef Snapshot = ({List<Item> items, Map<String, String> settings});

/// Names of the settings.
abstract final class SettingKey {
  static const timezone = 'timezone';
  static const theme = 'theme';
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

  /// Replaces a setting; null removes it. Settings have no history.
  void saveSetting(String key, String? value);

  /// Every operation on an item, oldest first.
  List<LogEvent> historyOf(String itemId);
}
