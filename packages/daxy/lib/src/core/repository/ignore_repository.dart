import 'package:daxy/src/core/model/stream_notifier.dart';

/// The GUI-side store of URI ignore patterns.
///
/// Patterns are persisted on the server under [PersistCollection.ignore] and
/// used solely to filter which requests are displayed in the GUI.
class IgnoreRepository() extends StreamNotifier<void> {
  final _patterns = <String>[];

  /// An unmodifiable view of the active ignore patterns.
  List<String> get patterns => List.unmodifiable(_patterns);

  /// Adds [pattern] if it is non-empty and not already present, returning
  /// whether the list changed.
  bool addPattern(String pattern) {
    final trimmed = pattern.trim();
    if (trimmed.isEmpty || _patterns.contains(trimmed)) {
      return false;
    }

    _patterns.add(trimmed);
    notifyListeners(null);
    return true;
  }

  /// Returns `true` if [uri] matches any active ignore pattern (exact match
  /// first, then [RegExp] match).
  bool matches(String uri) {
    for (final pattern in _patterns) {
      if (pattern == uri) {
        return true;
      }

      try {
        if (RegExp(pattern).hasMatch(uri)) {
          return true;
        }
      } on FormatException {
        // Ignore invalid regular expressions so a bad edit doesn't crash the UI.
      }
    }

    return false;
  }

  /// Replaces the ignore list with [patterns] (preserving order, dropping
  /// empty entries and duplicates).
  void reload(List<String> patterns) {
    _patterns.clear();
    for (final pattern in patterns) {
      final trimmed = pattern.trim();
      if (trimmed.isNotEmpty && !_patterns.contains(trimmed)) {
        _patterns.add(trimmed);
      }
    }
    notifyListeners(null);
  }
}
