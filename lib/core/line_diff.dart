enum DiffKind { same, added, removed }

class DiffLine {
  const DiffLine(this.kind, this.text);

  final DiffKind kind;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is DiffLine && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => '${kind.name}:$text';
}

/// 超过这个规模时不再做最长公共子序列，直接整段替换。
const _maxCells = 4000000;

/// 按行比较两段文本（最长公共子序列）。
List<DiffLine> diffLines(String before, String after) {
  final a = before.isEmpty ? <String>[] : before.split('\n');
  final b = after.isEmpty ? <String>[] : after.split('\n');

  var head = 0;
  while (head < a.length && head < b.length && a[head] == b[head]) {
    head++;
  }
  var tail = 0;
  while (tail < a.length - head &&
      tail < b.length - head &&
      a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
    tail++;
  }

  final x = a.sublist(head, a.length - tail);
  final y = b.sublist(head, b.length - tail);
  final result = <DiffLine>[
    for (final line in a.take(head)) DiffLine(DiffKind.same, line),
  ];

  var i = 0;
  var j = 0;
  if (x.length * y.length <= _maxCells) {
    // lengths[i][j]：x 从 i 起与 y 从 j 起的公共子序列长度。
    final lengths = List.generate(
      x.length + 1,
      (_) => List<int>.filled(y.length + 1, 0),
    );
    for (var p = x.length - 1; p >= 0; p--) {
      for (var q = y.length - 1; q >= 0; q--) {
        lengths[p][q] = x[p] == y[q]
            ? lengths[p + 1][q + 1] + 1
            : lengths[p + 1][q] >= lengths[p][q + 1]
            ? lengths[p + 1][q]
            : lengths[p][q + 1];
      }
    }
    while (i < x.length && j < y.length) {
      if (x[i] == y[j]) {
        result.add(DiffLine(DiffKind.same, x[i]));
        i++;
        j++;
      } else if (lengths[i + 1][j] >= lengths[i][j + 1]) {
        result.add(DiffLine(DiffKind.removed, x[i++]));
      } else {
        result.add(DiffLine(DiffKind.added, y[j++]));
      }
    }
  }
  result.addAll(x.skip(i).map((line) => DiffLine(DiffKind.removed, line)));
  result.addAll(y.skip(j).map((line) => DiffLine(DiffKind.added, line)));
  result.addAll(
    a.skip(a.length - tail).map((line) => DiffLine(DiffKind.same, line)),
  );
  return result;
}
