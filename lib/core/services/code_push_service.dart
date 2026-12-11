import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

/// Abstraction over [ShorebirdUpdater] so tests can inject a deterministic client.
abstract class CodePushClient {
  bool get isAvailable;
  Future<Patch?> readCurrentPatch();
  Future<Patch?> readNextPatch();
  Future<UpdateStatus> checkForUpdate({UpdateTrack? track});
  Future<void> update({UpdateTrack? track});
}

class _ShorebirdCodePushClient implements CodePushClient {
  _ShorebirdCodePushClient([ShorebirdUpdater? updater])
      : _updater = updater ?? ShorebirdUpdater();

  final ShorebirdUpdater _updater;

  @override
  bool get isAvailable => _updater.isAvailable;

  @override
  Future<Patch?> readCurrentPatch() => _updater.readCurrentPatch();

  @override
  Future<Patch?> readNextPatch() => _updater.readNextPatch();

  @override
  Future<UpdateStatus> checkForUpdate({UpdateTrack? track}) =>
      _updater.checkForUpdate(track: track);

  @override
  Future<void> update({UpdateTrack? track}) => _updater.update(track: track);
}

/// High-level state of over-the-air code push updates.
enum CodePushStatus {
  idle,
  unavailable,
  checking,
  downloading,
  upToDate,
  restartRequired,
  error,
}

/// Immutable snapshot of the app's Shorebird update state.
@immutable
class CodePushState {
  const CodePushState({
    required this.isAvailable,
    required this.status,
    this.currentPatchNumber,
    this.nextPatchNumber,
    this.lastCheckedAt,
    this.errorMessage,
  });

  const CodePushState.initial()
      : isAvailable = false,
        status = CodePushStatus.idle,
        currentPatchNumber = null,
        nextPatchNumber = null,
        lastCheckedAt = null,
        errorMessage = null;

  final bool isAvailable;
  final CodePushStatus status;
  final int? currentPatchNumber;
  final int? nextPatchNumber;
  final DateTime? lastCheckedAt;
  final String? errorMessage;

  bool get isBusy =>
      status == CodePushStatus.checking ||
      status == CodePushStatus.downloading;

  /// Human-readable status text suitable for shopkeeper-facing UI.
  String get summaryText {
    switch (status) {
      case CodePushStatus.checking:
        return 'Checking for updates...';
      case CodePushStatus.downloading:
        return 'Downloading update...';
      case CodePushStatus.restartRequired:
        final patchLabel = nextPatchNumber != null
            ? 'Patch #$nextPatchNumber ready'
            : 'Update ready';
        return '$patchLabel — restart app to apply';
      case CodePushStatus.upToDate:
        if (currentPatchNumber != null) {
          return 'Up to date • Patch #$currentPatchNumber';
        }
        return 'Up to date';
      case CodePushStatus.error:
        return 'Could not check for updates — tap to retry';
      case CodePushStatus.unavailable:
        return 'Available in release builds';
      case CodePushStatus.idle:
        if (!isAvailable) return 'Available in release builds';
        if (currentPatchNumber != null) {
          return 'Patch #$currentPatchNumber installed';
        }
        return 'Tap to check for updates';
    }
  }

  CodePushState copyWith({
    bool? isAvailable,
    CodePushStatus? status,
    int? currentPatchNumber,
    bool clearCurrentPatch = false,
    int? nextPatchNumber,
    bool clearNextPatch = false,
    DateTime? lastCheckedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CodePushState(
      isAvailable: isAvailable ?? this.isAvailable,
      status: status ?? this.status,
      currentPatchNumber: clearCurrentPatch
          ? null
          : (currentPatchNumber ?? this.currentPatchNumber),
      nextPatchNumber:
          clearNextPatch ? null : (nextPatchNumber ?? this.nextPatchNumber),
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages Shorebird OTA code push checks and downloads without blocking startup.
class CodePushService {
  CodePushService._();

  static final CodePushService instance = CodePushService._();

  /// Optional compile-time override via `--dart-define=SHOREBIRD_TRACK=beta`.
  static const String _envTrack = String.fromEnvironment('SHOREBIRD_TRACK');

  /// Minimum interval between automatic background checks on app resume.
  static const Duration backgroundCheckCooldown = Duration(hours: 4);

  /// Can be enabled in automated tests to avoid instantiating native FFI bindings.
  static bool disableForTests = false;

  final ValueNotifier<CodePushState> stateNotifier =
      ValueNotifier<CodePushState>(const CodePushState.initial());

  CodePushClient? _client;
  Future<CodePushStatus>? _inFlightCheck;
  bool _initialized = false;

  CodePushState get state => stateNotifier.value;

  /// Resolves the active update track from `--dart-define=SHOREBIRD_TRACK`.
  static UpdateTrack resolveTrack([String? override]) {
    final raw = (override ?? _envTrack).trim();
    if (raw.isEmpty || raw == UpdateTrack.stable.name) {
      return UpdateTrack.stable;
    }
    if (raw == UpdateTrack.beta.name) return UpdateTrack.beta;
    if (raw == UpdateTrack.staging.name) return UpdateTrack.staging;
    return UpdateTrack(raw);
  }

  /// Replaces the underlying client and resets state (intended for tests).
  @visibleForTesting
  void configureForTesting(CodePushClient? client) {
    _client = client;
    _inFlightCheck = null;
    _initialized = false;
    stateNotifier.value = const CodePushState.initial();
  }

  CodePushClient? _getOrCreateClient() {
    if (_client != null) return _client;
    if (disableForTests) return null;
    _client = _ShorebirdCodePushClient();
    return _client;
  }

  /// Initializes patch metadata and schedules a non-blocking update check.
  Future<void> init({bool checkInBackground = true}) async {
    if (_initialized) return;
    _initialized = true;

    final client = _getOrCreateClient();
    if (client == null || !client.isAvailable) {
      stateNotifier.value = const CodePushState(
        isAvailable: false,
        status: CodePushStatus.unavailable,
      );
      return;
    }

    await _refreshPatchNumbers(client);

    if (checkInBackground) {
      unawaited(checkAndUpdate());
    }
  }

  /// Triggers a throttled background update check when the app returns to foreground.
  void checkInBackgroundIfDue() {
    if (!state.isAvailable || state.isBusy) return;
    final lastChecked = state.lastCheckedAt;
    if (lastChecked != null &&
        DateTime.now().difference(lastChecked) < backgroundCheckCooldown) {
      return;
    }
    unawaited(checkAndUpdate());
  }

  /// Checks Shorebird for a new patch and downloads it if one is available.
  Future<CodePushStatus> checkAndUpdate({bool userInitiated = false}) {
    final existing = _inFlightCheck;
    if (existing != null) return existing;

    final future = _runCheckAndUpdate(userInitiated: userInitiated);
    _inFlightCheck = future;
    future.whenComplete(() {
      if (identical(_inFlightCheck, future)) {
        _inFlightCheck = null;
      }
    });
    return future;
  }

  Future<CodePushStatus> _runCheckAndUpdate({
    required bool userInitiated,
  }) async {
    final client = _getOrCreateClient();
    if (client == null || !client.isAvailable) {
      stateNotifier.value = state.copyWith(
        isAvailable: false,
        status: CodePushStatus.unavailable,
        clearError: true,
      );
      return CodePushStatus.unavailable;
    }

    if (!_initialized) {
      _initialized = true;
      await _refreshPatchNumbers(client);
    }

    stateNotifier.value = state.copyWith(
      isAvailable: true,
      status: CodePushStatus.checking,
      clearError: true,
    );

    final track = resolveTrack();
    try {
      final updateStatus = await client.checkForUpdate(track: track);

      if (updateStatus == UpdateStatus.unavailable) {
        stateNotifier.value = state.copyWith(
          isAvailable: false,
          status: CodePushStatus.unavailable,
          lastCheckedAt: DateTime.now(),
        );
        return CodePushStatus.unavailable;
      }

      if (updateStatus == UpdateStatus.outdated) {
        stateNotifier.value = state.copyWith(
          status: CodePushStatus.downloading,
        );
        await client.update(track: track);
        await _refreshPatchNumbers(client);
        final nextStatus = await client.checkForUpdate(track: track);
        final finalStatus = switch (nextStatus) {
          UpdateStatus.restartRequired => CodePushStatus.restartRequired,
          UpdateStatus.upToDate => CodePushStatus.upToDate,
          UpdateStatus.unavailable => CodePushStatus.unavailable,
          UpdateStatus.outdated => CodePushStatus.idle,
        };
        stateNotifier.value = state.copyWith(
          status: finalStatus,
          lastCheckedAt: DateTime.now(),
          clearError: true,
        );
        return finalStatus;
      }

      await _refreshPatchNumbers(client);
      final finalStatus = updateStatus == UpdateStatus.restartRequired
          ? CodePushStatus.restartRequired
          : CodePushStatus.upToDate;
      stateNotifier.value = state.copyWith(
        status: finalStatus,
        lastCheckedAt: DateTime.now(),
        clearError: true,
      );
      return finalStatus;
    } catch (e) {
      debugPrint('[CodePushService] Update check failed: $e');
      if (!userInitiated && state.status != CodePushStatus.error) {
        // Keep background failures quiet unless the user explicitly checked.
        final fallback = state.currentPatchNumber != null ||
                state.nextPatchNumber != null
            ? (state.nextPatchNumber != state.currentPatchNumber
                ? CodePushStatus.restartRequired
                : CodePushStatus.upToDate)
            : CodePushStatus.idle;
        stateNotifier.value = state.copyWith(
          status: fallback,
          lastCheckedAt: DateTime.now(),
          errorMessage: e.toString(),
        );
        return fallback;
      }

      stateNotifier.value = state.copyWith(
        status: CodePushStatus.error,
        lastCheckedAt: DateTime.now(),
        errorMessage: e.toString(),
      );
      return CodePushStatus.error;
    }
  }

  Future<void> _refreshPatchNumbers(CodePushClient client) async {
    try {
      final results = await Future.wait([
        client.readCurrentPatch(),
        client.readNextPatch(),
      ]);
      stateNotifier.value = state.copyWith(
        isAvailable: true,
        currentPatchNumber: results[0]?.number,
        clearCurrentPatch: results[0] == null,
        nextPatchNumber: results[1]?.number,
        clearNextPatch: results[1] == null,
      );
    } catch (e) {
      debugPrint('[CodePushService] Failed to read patch numbers: $e');
    }
  }
}
