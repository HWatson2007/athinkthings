/// Zone files (TZif) gathered in one file, for platforms without a zoneinfo
/// directory.
///
/// Layout: the text `ATZ1`, the number of entries (uint32), then for every
/// entry the length of its name (one byte), the name, and where its data lies
/// (uint32 offset from the start of the data, uint32 length), then the data.
/// Entries with the same content share one copy. Numbers are big-endian.
///
/// `tool/pack_zones.dart` builds the file from a system's zoneinfo directory.
library;

import 'dart:convert';
import 'dart:typed_data';

class ZoneArchive {
  ZoneArchive._(this._bytes, this._dataStart, this._entries);

  static const _magic = 'ATZ1';

  final Uint8List _bytes;
  final int _dataStart;
  final Map<String, ({int offset, int length})> _entries;

  /// Packs [files], which are named by path relative to the zoneinfo directory.
  static Uint8List pack(Map<String, Uint8List> files) {
    final names = files.keys.toList()..sort();
    final placed = <String, ({int offset, int length})>{};
    final shared = <String, ({int offset, int length})>{};
    final data = BytesBuilder(copy: false);
    for (final name in names) {
      final content = files[name]!;
      // Equal files (links such as Asia/Calcutta) are stored once.
      final place = shared.putIfAbsent(base64Encode(content), () {
        final at = (offset: data.length, length: content.length);
        data.add(content);
        return at;
      });
      placed[name] = place;
    }

    final out = BytesBuilder(copy: false)..add(ascii.encode(_magic));
    void number(int value) =>
        out.add((ByteData(4)..setUint32(0, value)).buffer.asUint8List());
    number(names.length);
    for (final name in names) {
      final encoded = ascii.encode(name);
      if (encoded.length > 255) throw ArgumentError('Name too long: $name');
      out
        ..addByte(encoded.length)
        ..add(encoded);
      number(placed[name]!.offset);
      number(placed[name]!.length);
    }
    return (out..add(data.takeBytes())).takeBytes();
  }

  /// Throws a [FormatException] if [bytes] is not an archive.
  factory ZoneArchive.parse(Uint8List bytes) {
    FormatException broken() => const FormatException('Not a zone archive');
    if (bytes.length < 8 || ascii.decode(bytes.sublist(0, 4)) != _magic) {
      throw broken();
    }
    final view = ByteData.sublistView(bytes);
    final count = view.getUint32(4);
    final entries = <String, ({int offset, int length})>{};
    var pos = 8;
    for (var i = 0; i < count; i++) {
      if (pos >= bytes.length) throw broken();
      final nameLength = bytes[pos++];
      if (pos + nameLength + 8 > bytes.length) throw broken();
      final name = ascii.decode(bytes.sublist(pos, pos + nameLength));
      pos += nameLength;
      entries[name] = (
        offset: view.getUint32(pos),
        length: view.getUint32(pos + 4),
      );
      pos += 8;
    }
    for (final entry in entries.values) {
      if (pos + entry.offset + entry.length > bytes.length) throw broken();
    }
    return ZoneArchive._(bytes, pos, entries);
  }

  Iterable<String> get names => _entries.keys;

  /// The content of the file [name], or null if there is none.
  Uint8List? read(String name) {
    final entry = _entries[name];
    if (entry == null) return null;
    final start = _dataStart + entry.offset;
    return Uint8List.sublistView(_bytes, start, start + entry.length);
  }
}
