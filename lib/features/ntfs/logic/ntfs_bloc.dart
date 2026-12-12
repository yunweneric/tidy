import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/logging/logging.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/features/ntfs/data/ntfs_bridge.dart';
import 'package:tidy/features/ntfs/domain/ntfs_volume.dart';
import 'package:tidy/features/ntfs/logic/ntfs_event.dart';
import 'package:tidy/features/ntfs/logic/ntfs_state.dart';

/// NTFS Drives — NTFSTool's feature set, inside Tidy.
///
/// One instance for the whole app, started at launch rather than when the
/// page opens: auto-mount has to work while the window is closed (the app
/// lives on in the menu bar), and the page should open onto a list that is
/// already there.
class NtfsBloc extends Bloc<NtfsEvent, NtfsState> {
  NtfsBloc({required AppSettings settings})
    : _settings = settings,
      super(const NtfsState()) {
    on<NtfsStarted>(_onStarted);
    on<NtfsRefreshed>(_onRefreshed);
    on<NtfsDisksChanged>(_onDisksChanged);
    on<NtfsMountRequested>(_onMount);
    on<NtfsUnmountRequested>(_onUnmount);
    on<NtfsEjectRequested>(_onEject);
    on<NtfsRepairRequested>(_onRepair);
    on<NtfsRemoveHibernationRequested>(_onRemoveHibernation);
    on<NtfsRevealRequested>(_onReveal);
    on<NtfsNoticeDismissed>(
      (_, emit) => emit(state.copyWith(clearNotice: true)),
    );
  }

  final AppSettings _settings;
  StreamSubscription<NtfsDiskEvent>? _events;
  int _serial = 0;

  Future<void> _onStarted(NtfsStarted event, Emitter<NtfsState> emit) async {
    _events ??= NtfsBridge.events().listen(
      (e) => add(NtfsDisksChanged(appeared: e.appeared)),
    );
    await _load(emit, showSpinner: true);
  }

  Future<void> _onRefreshed(NtfsRefreshed event, Emitter<NtfsState> emit) =>
      _load(emit, showSpinner: false);

  Future<void> _load(
    Emitter<NtfsState> emit, {
    required bool showSpinner,
  }) async {
    if (showSpinner && state.status != NtfsStatus.ready) {
      emit(state.copyWith(status: NtfsStatus.loading));
    }
    try {
      final results = await Future.wait([
        NtfsBridge.environment(),
        NtfsBridge.list(),
      ]);
      emit(
        state.copyWith(
          status: NtfsStatus.ready,
          environment: results[0] as NtfsEnvironment,
          volumes: results[1] as List<NtfsVolume>,
        ),
      );
    } catch (e) {
      AppLog.ntfs.failed('list NTFS drives', e);
      emit(
        state.copyWith(
          status: NtfsStatus.failed,
          error: 'Tidy could not read the connected drives. $e',
        ),
      );
    }
  }

  Future<void> _onDisksChanged(
    NtfsDisksChanged event,
    Emitter<NtfsState> emit,
  ) async {
    await _load(emit, showSpinner: false);

    if (!_settings.ntfsAutoMount || !state.environment.ready) return;
    final ignored = _settings.ntfsIgnoredDrives.toSet();
    for (final volume in state.volumes) {
      if (!event.appeared.contains(volume.device)) continue;
      if (ignored.contains(volume.key)) continue;
      if (!volume.state.canMountReadWrite || volume.state.isHibernated) {
        continue;
      }
      if (state.busy.containsKey(volume.device)) continue;
      AppLog.ntfs.info('auto-mounting', fields: {'device': volume.device});
      add(NtfsMountRequested(volume, automatic: true));
    }
  }

  Future<void> _onMount(
    NtfsMountRequested event,
    Emitter<NtfsState> emit,
  ) async {
    final v = event.volume;
    emit(
      _busy(v.device, event.readOnly ? 'Mounting…' : 'Mounting read-write…'),
    );

    final result =
        event.readOnly
            ? await NtfsBridge.mountReadOnly(v.device)
            : await NtfsBridge.mountReadWrite(
              v.device,
              windowsNames: _settings.ntfsWindowsNames,
            );

    await _finish(
      emit,
      v,
      result,
      title: event.readOnly ? null : 'Mounted read-write',
      notifyTitle:
          result.ok ? '${v.name} is ready' : 'Could not mount ${v.name}',
    );
    if (result.ok && !event.readOnly && _settings.ntfsOpenAfterMount) {
      final point = result.mountPoint;
      if (point != null) await NtfsBridge.reveal(point);
    }
  }

  Future<void> _onUnmount(
    NtfsUnmountRequested event,
    Emitter<NtfsState> emit,
  ) async {
    final v = event.volume;
    emit(_busy(v.device, 'Unmounting…'));
    final result = await NtfsBridge.unmount(v.device);
    await _finish(
      emit,
      v,
      result.ok
          ? NtfsActionResult(ok: true, message: '${v.name} was unmounted.')
          : result,
      notifyTitle: result.ok ? '${v.name} unmounted' : null,
    );
  }

  Future<void> _onEject(
    NtfsEjectRequested event,
    Emitter<NtfsState> emit,
  ) async {
    final v = event.volume;
    emit(_busy(v.device, 'Ejecting…'));
    final result = await NtfsBridge.eject(v.device);
    await _finish(
      emit,
      v,
      result.ok
          ? NtfsActionResult(
            ok: true,
            message: '${v.name} can be unplugged safely.',
          )
          : result,
      notifyTitle: result.ok ? 'Safe to unplug ${v.name}' : null,
    );
  }

  Future<void> _onRepair(
    NtfsRepairRequested event,
    Emitter<NtfsState> emit,
  ) async {
    final v = event.volume;
    emit(_busy(v.device, 'Repairing…'));
    final result = await NtfsBridge.repair(v.device);
    await _finish(emit, v, result, title: result.ok ? 'Repair finished' : null);
  }

  Future<void> _onRemoveHibernation(
    NtfsRemoveHibernationRequested event,
    Emitter<NtfsState> emit,
  ) async {
    final v = event.volume;
    emit(_busy(v.device, 'Mounting read-write…'));
    final result = await NtfsBridge.removeHibernation(
      v.device,
      windowsNames: _settings.ntfsWindowsNames,
    );
    await _finish(
      emit,
      v,
      result,
      title: result.ok ? 'Mounted read-write' : null,
    );
  }

  Future<void> _onReveal(
    NtfsRevealRequested event,
    Emitter<NtfsState> emit,
  ) async {
    final point = event.volume.mountPoint;
    if (point == null) return;
    final result = await NtfsBridge.reveal(point);
    if (!result.ok) {
      emit(state.copyWith(notice: _notice(result)));
    }
  }

  /// Clears the busy mark, re-reads the list, and reports.
  Future<void> _finish(
    Emitter<NtfsState> emit,
    NtfsVolume volume,
    NtfsActionResult result, {
    String? title,
    String? notifyTitle,
  }) async {
    final busy = {...state.busy}..remove(volume.device);
    emit(state.copyWith(busy: busy));
    await _load(emit, showSpinner: false);
    emit(
      state.copyWith(
        notice: _notice(result, title: title),
        fuseBlocked:
            result.fuseBlocked
                ? true
                : result.ok && title == 'Mounted read-write'
                ? false
                : null,
      ),
    );

    if (_settings.ntfsNotify && notifyTitle != null && !result.cancelled) {
      await NtfsBridge.notify(notifyTitle, result.message);
    }
  }

  NtfsNotice _notice(NtfsActionResult result, {String? title}) => NtfsNotice(
    message: result.message,
    ok: result.ok,
    title: title,
    cancelled: result.cancelled,
    fuseBlocked: result.fuseBlocked,
    needsDiskAccess: result.needsDiskAccess,
    serial: ++_serial,
  );

  NtfsState _busy(String device, String label) =>
      state.copyWith(busy: {...state.busy, device: label}, clearNotice: true);

  @override
  Future<void> close() async {
    await _events?.cancel();
    return super.close();
  }
}
