import 'dart:io';

import 'package:flutter/material.dart';
import 'package:tidy/core/design/app_icons.dart';
import 'package:tidy/core/logging/app_log.dart';
import 'package:tidy/core/platform/system_bridge.dart';
import 'package:tidy/core/scanning/domain/scan_module.dart';
import 'package:tidy/core/scanning/domain/scan_node.dart';
import 'package:tidy/core/utils/byte_format.dart';

/// Rebuildable build output inside your own projects — `node_modules`,
/// `target`, `build`, `.dart_tool` and the like — grouped by project.
///
/// Different from Developer Junk, which clears the *shared* caches your tools
/// keep under `~/Library`. This walks the folders you keep code in and finds
/// what each project would make again on its next install or build.
///
/// What is pre-ticked is the whole question here, so:
///
/// - Output left untouched for a week is [SafetyLevel.safe]: the next build
///   makes it again, and a project you have not built in a week is not one you
///   are building right now.
/// - Output touched in the last [recentWindow] is [SafetyLevel.review]: you are
///   probably working in it, and deleting it mid-session costs a rebuild now.
/// - A folder holding files git tracks, or key material, is never offered at
///   all. Someone committed it, so it is not build output whatever it is called.
class PurgeScanModule implements ScanModule {
  PurgeScanModule({List<String> Function()? roots}) : _roots = roots;

  final List<String> Function()? _roots;

  @override
  ModuleId get id => ModuleId.purge;

  @override
  IconData get icon => AppIcons.developerJunk;

  @override
  bool get mayNeedAdmin => false;

  @override
  bool get needsFullDiskAccess => false;

  /// Output touched more recently than this is listed but not pre-ticked.
  static const Duration recentWindow = Duration(days: 7);

  /// How far below a scan root a project can sit. Deep enough for
  /// `~/code/client/monorepo/packages/app`, shallow enough that a home folder
  /// full of checkouts does not take minutes.
  static const int maxDepth = 6;

  /// Folders that are build output, and the files that make their parent a
  /// project. A `build` folder next to nothing is somebody's documents; next to
  /// a `pubspec.yaml` it is Flutter's output.
  static const Map<String, Set<String>> artifacts = {
    'node_modules': {'package.json'},
    '.next': {'package.json'},
    '.nuxt': {'package.json'},
    '.turbo': {'package.json'},
    '.parcel-cache': {'package.json'},
    'dist': {'package.json', 'pyproject.toml', 'setup.py'},
    'target': {'Cargo.toml', 'pom.xml'},
    'build': {
      'pubspec.yaml',
      'build.gradle',
      'build.gradle.kts',
      'package.json',
      'CMakeLists.txt',
    },
    '.dart_tool': {'pubspec.yaml'},
    '.build': {'Package.swift'},
    'Pods': {'Podfile'},
    '.gradle': {'build.gradle', 'build.gradle.kts', 'settings.gradle'},
    'DerivedData': {},
    '.venv': {'pyproject.toml', 'requirements.txt', 'setup.py'},
    'venv': {'pyproject.toml', 'requirements.txt', 'setup.py'},
    '__pycache__': {},
  };

  /// Where to look when settings name nothing that exists.
  static List<String> defaultRoots(String home) => [
    for (final name in const [
      'Documents/code',
      'Developer',
      'Projects',
      'projects',
      'src',
      'code',
      'dev',
      'workspace',
    ])
      '$home/$name',
  ];

  static const Set<String> _keyMaterial = {
    '.pem',
    '.p12',
    '.p8',
    '.key',
    '.keystore',
    '.jks',
    '.mobileprovision',
  };

  @override
  Stream<ScanProgress> scan(ScanRequest request) async* {
    yield const ScanProgress(roots: [], fraction: 0);

    final home = Platform.environment['HOME'];
    if (home == null) {
      yield const ScanProgress.done([]);
      return;
    }

    final configured = _roots?.call() ?? const <String>[];
    final roots =
        {
          if (request.root != null) request.root!,
          if (request.root == null)
            ...(configured.isEmpty ? defaultRoots(home) : configured),
        }.where((r) => Directory(r).existsSync()).toList();

    // project folder -> its artifact folders
    final found = <String, List<String>>{};
    for (final (i, root) in roots.indexed) {
      yield ScanProgress(
        roots: const [],
        fraction: roots.isEmpty ? null : i / roots.length * 0.5,
        currentPath: collapseHome(root, home),
      );
      await _walk(Directory(root), 0, found);
    }

    final all = [for (final list in found.values) ...list];
    yield ScanProgress(
      roots: const [],
      fraction: 0.55,
      currentPath: 'Measuring ${all.length} folders',
    );
    final sizes = await SystemBridge.sizeOfPaths(all);

    final now = DateTime.now();
    final projects = <ScanNode>[];
    var checked = 0;
    for (final entry in found.entries) {
      final project = entry.key;
      final kids = <ScanNode>[];
      for (final artifact in entry.value) {
        checked++;
        final bytes = sizes[artifact] ?? 0;
        if (bytes == 0) continue;
        if (await _isTracked(project, artifact) || _holdsKeys(artifact)) {
          continue;
        }
        final touched = _lastTouched(artifact);
        final recent =
            touched == null || now.difference(touched) < recentWindow;
        final name = artifact.substring(project.length + 1);
        kids.add(
          ScanNode(
            id: artifact,
            title: name,
            subtitle: collapseHome(artifact, home),
            paths: [artifact],
            sizeBytes: bytes,
            safety: recent ? SafetyLevel.review : SafetyLevel.safe,
            detail:
                recent
                    ? 'Changed ${_ago(touched, now)}, so you may be working '
                        'in this project. Your next build makes it again.'
                    : 'Last changed ${_ago(touched, now)}. Your next install '
                        'or build makes it again.',
          ),
        );
      }
      if (checked % 20 == 0) {
        yield ScanProgress(
          roots: const [],
          fraction: 0.55 + 0.45 * checked / (all.isEmpty ? 1 : all.length),
          currentPath: collapseHome(project, home),
        );
      }
      if (kids.isEmpty) continue;
      projects.add(
        ScanNode(
          id: 'purge:$project',
          title: project.split('/').last,
          subtitle: collapseHome(project, home),
          detail: 'Build output inside this project.',
          children: kids,
        ).sortedBySize(),
      );
    }

    if (projects.isEmpty) {
      yield const ScanProgress.done([]);
      return;
    }
    projects.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
    yield ScanProgress.done([
      ScanNode(
        id: 'purge',
        title: 'Project build output',
        detail:
            'Folders your projects make again on their next install or build. '
            'Anything changed this week is left unticked.',
        children: projects,
      ),
    ]);
  }

  /// Depth-first, never following links and never descending into an artifact
  /// (a `node_modules` inside a `node_modules` is part of the first one).
  Future<void> _walk(
    Directory dir,
    int depth,
    Map<String, List<String>> found,
  ) async {
    if (depth > maxDepth) return;
    final List<FileSystemEntity> children;
    try {
      children = await dir.list(followLinks: false).toList();
    } catch (e) {
      AppLog.cleanup.failed(
        'list a project folder',
        e,
        fields: {'path': dir.path},
      );
      return;
    }
    final names = {for (final c in children) c.path.split('/').last};
    for (final child in children) {
      if (child is! Directory) continue;
      final name = child.path.split('/').last;
      final markers = artifacts[name];
      if (markers != null && (markers.isEmpty || markers.any(names.contains))) {
        found.putIfAbsent(dir.path, () => []).add(child.path);
        continue;
      }
      // Hidden folders (.git, .cache, .Trash) and app bundles hold nothing of
      // ours, and walking them is most of the time a scan would otherwise take.
      if (name.startsWith('.') || name.endsWith('.app') || name == 'Library') {
        continue;
      }
      await _walk(child, depth + 1, found);
    }
  }

  /// True when git tracks anything inside [artifact]. Someone committed it, so
  /// it is source, whatever the folder is called.
  Future<bool> _isTracked(String project, String artifact) async {
    try {
      final result = await Process.run('/usr/bin/git', [
        '-C',
        project,
        'ls-files',
        '--',
        artifact,
      ]);
      // Not a repository (128) or no git: nothing is tracked.
      if (result.exitCode != 0) return false;
      return (result.stdout as String).trim().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Signing keys and certificates sometimes land in `build` or `dist`; a
  /// folder with any of those at its top is left alone.
  bool _holdsKeys(String artifact) {
    try {
      for (final f in Directory(artifact).listSync(followLinks: false)) {
        final lower = f.path.toLowerCase();
        if (_keyMaterial.any(lower.endsWith)) return true;
      }
    } catch (_) {}
    return false;
  }

  /// The newest change to the folder or anything directly in it. Cheap rather
  /// than exact: a full walk of `node_modules` to find one recent file would
  /// cost more than the rest of the scan.
  DateTime? _lastTouched(String path) {
    try {
      var newest = FileStat.statSync(path).modified;
      for (final f in Directory(path).listSync(followLinks: false)) {
        final m = FileStat.statSync(f.path).modified;
        if (m.isAfter(newest)) newest = m;
      }
      return newest;
    } catch (_) {
      return null;
    }
  }

  static String _ago(DateTime? at, DateTime now) {
    if (at == null) return 'at an unknown time';
    final days = now.difference(at).inDays;
    if (days == 0) return 'today';
    if (days == 1) return 'yesterday';
    if (days < 60) return '$days days ago';
    return '${days ~/ 30} months ago';
  }
}
