import 'dart:io';

import 'package:flutter/material.dart';
import 'package:tidy/core/design/app_icons.dart';
import 'package:tidy/core/scanning/domain/scan_module.dart';
import 'package:tidy/core/scanning/domain/scan_node.dart';
import 'package:tidy/core/utils/byte_format.dart';

/// Disk images, packages and installer archives left behind after the install.
///
/// Looks in every place they collect — Downloads and Desktop, Homebrew's
/// download cache, Mail's attachments folder, Telegram — not just Downloads.
/// An installer has done its job once the app is installed, but "you already
/// ran this" is an inference, so only installers older than [safeAfter] are
/// pre-ticked; newer ones are listed for review.
class InstallerScanModule implements ScanModule {
  @override
  ModuleId get id => ModuleId.installers;

  @override
  IconData get icon => AppIcons.downloads;

  @override
  bool get mayNeedAdmin => false;

  @override
  bool get needsFullDiskAccess => true;

  /// Older than this, an installer is pre-ticked.
  static const Duration safeAfter = Duration(days: 30);

  /// How deep below each location to look. Downloads tends to grow folders of
  /// its own; a disk image three levels down is still an installer.
  static const int maxDepth = 3;

  static const Set<String> installerExtensions = {
    '.dmg',
    '.pkg',
    '.mpkg',
    '.iso',
    '.xip',
  };

  /// Where installers collect, by the heading they are filed under.
  static Map<String, String> locations(String home) => {
    'Downloads': '$home/Downloads',
    'Desktop': '$home/Desktop',
    'Homebrew': '$home/Library/Caches/Homebrew/downloads',
    'Mail':
        '$home/Library/Containers/com.apple.mail/Data/Library/Mail Downloads',
    'Telegram':
        '$home/Library/Group Containers/6N38VWS5BX.ru.keepcoder.Telegram/'
        'account-1/postbox/media',
    'iCloud Downloads':
        '$home/Library/Mobile Documents/com~apple~CloudDocs/Downloads',
  };

  /// True for a file this module treats as an installer.
  static bool isInstaller(String path) {
    final lower = path.toLowerCase();
    if (installerExtensions.any(lower.endsWith)) return true;
    return lower.endsWith('.zip') && _zipHoldsInstaller(path);
  }

  @override
  Stream<ScanProgress> scan(ScanRequest request) async* {
    yield const ScanProgress(roots: [], fraction: 0);
    final home = Platform.environment['HOME'];
    if (home == null) {
      yield const ScanProgress.done([]);
      return;
    }

    final places = locations(home).entries.toList();
    final now = DateTime.now();
    final groups = <ScanNode>[];
    var unreadable = false;

    for (final (i, place) in places.indexed) {
      final dir = Directory(place.value);
      if (!dir.existsSync()) continue;
      yield ScanProgress(
        roots: groups,
        fraction: i / places.length,
        currentPath: collapseHome(place.value, home),
      );
      final files = <File>[];
      try {
        _collect(dir, 0, files);
      } on FileSystemException {
        unreadable = true;
        continue;
      }
      final kids = <ScanNode>[];
      for (final f in files) {
        final FileStat stat;
        try {
          stat = f.statSync();
        } catch (_) {
          continue;
        }
        final age = now.difference(stat.modified);
        kids.add(
          ScanNode(
            id: f.path,
            title: f.path.split('/').last,
            subtitle: collapseHome(f.path, home),
            paths: [f.path],
            // Logical size is right for a disk image or package: they are
            // never sparse and never cloned in practice.
            sizeBytes: stat.size,
            safety: age >= safeAfter ? SafetyLevel.safe : SafetyLevel.review,
            detail:
                age >= safeAfter
                    ? 'Downloaded ${_ago(age)}. Once an app is installed, its '
                        'installer is no longer needed.'
                    : 'Downloaded ${_ago(age)} — you may not have installed it '
                        'yet.',
          ),
        );
      }
      if (kids.isEmpty) continue;
      groups.add(
        ScanNode(
          id: 'installers:${place.key}',
          title: place.key,
          subtitle: collapseHome(place.value, home),
          detail: 'Installers in ${place.key}.',
          children: kids,
        ).sortedBySize(),
      );
    }

    groups.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
    yield ScanProgress.done(
      groups,
      skippedForPermission:
          unreadable || (!request.hasFullDiskAccess && groups.isEmpty),
    );
  }

  /// Files below [dir] that are installers. Links are never followed, so a
  /// link to somewhere else on the disk cannot pull that place into the scan.
  void _collect(Directory dir, int depth, List<File> out) {
    for (final e in dir.listSync(followLinks: false)) {
      final name = e.path.split('/').last;
      if (name.startsWith('.')) continue;
      if (e is File) {
        if (isInstaller(e.path)) out.add(e);
      } else if (e is Directory && depth < maxDepth && !name.endsWith('.app')) {
        try {
          _collect(e, depth + 1, out);
        } on FileSystemException {
          // One unreadable subfolder should not hide the rest of the place.
        }
      }
    }
  }

  /// A zip is an installer when it carries an app or a package at its top.
  /// Reads only the zip's central directory, by way of `zipinfo -1`, so a
  /// multi-gigabyte archive costs a few kilobytes of reading.
  static bool _zipHoldsInstaller(String path) {
    try {
      final result = Process.runSync('/usr/bin/zipinfo', ['-1', path]);
      if (result.exitCode != 0) return false; // corrupt or unreadable: skip
      for (final line in (result.stdout as String).split('\n')) {
        final top = line.split('/').first.toLowerCase();
        if (top.endsWith('.app') ||
            top.endsWith('.pkg') ||
            top.endsWith('.dmg')) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  static String _ago(Duration age) {
    final days = age.inDays;
    if (days == 0) return 'today';
    if (days == 1) return 'yesterday';
    if (days < 60) return '$days days ago';
    if (days < 730) return '${days ~/ 30} months ago';
    return '${days ~/ 365} years ago';
  }
}
