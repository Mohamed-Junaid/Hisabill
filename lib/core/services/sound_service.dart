import 'package:audioplayers/audioplayers.dart';

class SoundService {
  SoundService._();

  static final SoundService instance = SoundService._();

  /// Can be disabled in automated widget tests to avoid platform audio channels.
  bool enabled = true;

  AudioPlayer? _scanPlayer;
  AudioPlayer? _errorPlayer;
  AudioPlayer? _tapPlayer;
  bool _initialized = false;

  Future<void> _ensureConfigured() async {
    if (!enabled || _initialized) return;
    _initialized = true;
    try {
      _scanPlayer = AudioPlayer();
      _errorPlayer = AudioPlayer();
      _tapPlayer = AudioPlayer();
      await _scanPlayer!.setPlayerMode(PlayerMode.lowLatency);
      await _errorPlayer!.setPlayerMode(PlayerMode.lowLatency);
      await _tapPlayer!.setPlayerMode(PlayerMode.lowLatency);
      await _scanPlayer!.setVolume(1.0);
      await _errorPlayer!.setVolume(1.0);
      await _tapPlayer!.setVolume(0.45);
    } catch (_) {}
  }

  /// Barcode scan success beep (used only on barcode scan).
  Future<void> playScanSound() async {
    if (!enabled) return;
    try {
      await _ensureConfigured();
      await _scanPlayer?.stop();
      await _scanPlayer?.play(AssetSource('sound/scan.mp3'), volume: 1.0);
    } catch (_) {}
  }

  /// Loud alert sound when a scanned barcode is not found.
  Future<void> playErrorSound() async {
    if (!enabled) return;
    try {
      await _ensureConfigured();
      await _errorPlayer?.stop();
      await _errorPlayer?.play(AssetSource('sound/error.wav'), volume: 1.0);
    } catch (_) {}
  }

  /// Soft short tap sound for manual item add and quantity increment.
  Future<void> playTapSound() async {
    if (!enabled) return;
    try {
      await _ensureConfigured();
      await _tapPlayer?.stop();
      await _tapPlayer?.play(AssetSource('sound/tap.wav'), volume: 0.45);
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _scanPlayer?.dispose();
    await _errorPlayer?.dispose();
    await _tapPlayer?.dispose();
  }
}
