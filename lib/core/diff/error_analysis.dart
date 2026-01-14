enum EditType { replace, insert, delete }

class EditOp {
  final EditType type;
  final String targetChunk;
  final String spokenChunk;

  const EditOp({
    required this.type,
    required this.targetChunk,
    required this.spokenChunk,
  });
}

List<EditOp> analyzeErrorType(String target, String spoken) {
  final a = target.split('');
  final b = spoken.split('');

  final n = a.length;
  final m = b.length;

  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));

  for (var i = 0; i <= n; i++) dp[i][0] = i;
  for (var j = 0; j <= m; j++) dp[0][j] = j;

  for (var i = 1; i <= n; i++) {
    for (var j = 1; j <= m; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      dp[i][j] = [
        dp[i - 1][j] + 1,      // delete
        dp[i][j - 1] + 1,      // insert
        dp[i - 1][j - 1] + cost // replace/match
      ].reduce((x, y) => x < y ? x : y);
    }
  }

  // backtrace
  var i = n;
  var j = m;
  final ops = <EditOp>[];

  while (i > 0 || j > 0) {
    if (i > 0 && j > 0 && dp[i][j] == dp[i - 1][j - 1] && a[i - 1] == b[j - 1]) {
      i--; j--; // match
      continue;
    }

    // replace
    if (i > 0 && j > 0 && dp[i][j] == dp[i - 1][j - 1] + 1) {
      ops.add(EditOp(
        type: EditType.replace,
        targetChunk: a[i - 1],
        spokenChunk: b[j - 1],
      ));
      i--; j--;
      continue;
    }

    // delete
    if (i > 0 && dp[i][j] == dp[i - 1][j] + 1) {
      ops.add(EditOp(
        type: EditType.delete,
        targetChunk: a[i - 1],
        spokenChunk: '',
      ));
      i--;
      continue;
    }

    // insert
    if (j > 0 && dp[i][j] == dp[i][j - 1] + 1) {
      ops.add(EditOp(
        type: EditType.insert,
        targetChunk: '',
        spokenChunk: b[j - 1],
      ));
      j--;
      continue;
    }

    // fallback (shouldn't happen often)
    if (i > 0) i--;
    if (j > 0) j--;
  }

  return ops.reversed.toList();
}

String formatEditOp(EditOp op) {
  switch (op.type) {
    case EditType.replace:
      return "🔄 **إبدال**: حرف '${op.targetChunk}' استبدل بـ '${op.spokenChunk}'";
    case EditType.delete:
      return "❌ **حذف**: حرف '${op.targetChunk}' مفقود";
    case EditType.insert:
      return "➕ **إضافة**: حرف زائد '${op.spokenChunk}'";
  }
}
