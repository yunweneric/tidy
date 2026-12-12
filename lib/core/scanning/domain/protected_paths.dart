import 'dart:io';

import 'package:tidy/core/scanning/domain/scan_node.dart';

/// Paths the user has told Tidy never to clean — Mole's `--whitelist`, kept
/// in settings and applied to every scan in one place.
///
/// Applied in `ScanBloc` rather than in each module, so a scanner added later
/// honours the list without having to know it exists. A protected finding is
/// not shown unticked: it is not shown at all, because a row you cannot clean
/// is a row you have to read past every time.
///
/// A pattern is a path, with `~` for the home folder. It protects itself and
/// everything below it. `*` matches within one path segment and `**` across
/// segments, so `~/Library/Caches/com.figma.*` and `~/code/**/node_modules`
/// both work.
abstract final class ProtectedPaths {
  /// Where the current patterns come from. Set once at startup from
  /// `AppSettings`; empty until then, so nothing is filtered by accident.
  static List<String> Function() source = () => const [];

  static List<String> get current => source();

  /// True when [path] is, or is inside, something a pattern names.
  static bool isProtected(String path, [List<String>? patterns]) {
    final list = patterns ?? current;
    if (list.isEmpty) return false;
    final home = Platform.environment['HOME'] ?? '';
    for (final raw in list) {
      final pattern = _expand(raw.trim(), home);
      if (pattern.isEmpty) continue;
      if (!pattern.contains('*')) {
        if (path == pattern || path.startsWith('$pattern/')) return true;
        continue;
      }
      final re = _regexFor(pattern);
      if (re.hasMatch(path)) return true;
    }
    return false;
  }

  /// [roots] without any finding a pattern protects. Groups left empty go too.
  static List<ScanNode> prune(List<ScanNode> roots, [List<String>? patterns]) {
    final list = patterns ?? current;
    if (list.isEmpty) return roots;
    return [
      for (final root in roots)
        if (_prune(root, list) case final kept?) kept,
    ];
  }

  static ScanNode? _prune(ScanNode node, List<String> patterns) {
    if (node.isLeaf) {
      return node.paths.any((p) => isProtected(p, patterns)) ? null : node;
    }
    final kids = [
      for (final child in node.children)
        if (_prune(child, patterns) case final kept?) kept,
    ];
    if (kids.isEmpty) return null;
    return kids.length == node.children.length
        ? node
        : node.copyWith(children: kids);
  }

  static String _expand(String pattern, String home) {
    var p = pattern;
    if (p == '~') p = home;
    if (p.startsWith('~/')) p = '$home${p.substring(1)}';
    while (p.length > 1 && p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  static final Map<String, RegExp> _cache = {};

  /// `**` spans folders, `*` stays inside one; the match covers the pattern
  /// itself or anything below it.
  static RegExp _regexFor(String pattern) => _cache.putIfAbsent(pattern, () {
    final buf = StringBuffer('^');
    for (var i = 0; i < pattern.length; i++) {
      final c = pattern[i];
      if (c == '*') {
        final double = i + 1 < pattern.length && pattern[i + 1] == '*';
        buf.write(double ? '.*' : '[^/]*');
        if (double) i++;
      } else {
        buf.write(RegExp.escape(c));
      }
    }
    buf.write(r'(/.*)?$');
    return RegExp(buf.toString());
  });
}
