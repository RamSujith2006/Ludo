import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SoundService {
  static final SoundService instance = SoundService._();
  SoundService._();

  bool _muted = false;
  bool get muted => _muted;

  final Map<String, String> _files = const {
    'roll': 'static/sounds/roll.mpeg',
    'step': 'static/sounds/step.mp3',
    'enter': 'static/sounds/enter.mpeg',
    'capture': 'static/sounds/capture.mpeg',
    'home': 'static/sounds/home.mpeg',
    'nomove': 'static/sounds/nomove.mp3',
    'win': 'static/sounds/win.mpeg',
  };

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _muted = prefs.getBool('ludo_muted') ?? false;
  }

  Future<void> toggleMute() async {
    _muted = !_muted;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ludo_muted', _muted);
  }

  Future<void> play(String name) async {
    if (_muted) return;
    final asset = _files[name];
    if (asset == null) return;
    try {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.release);
      await player.play(AssetSource(asset));
    } catch (_) {
      // Ignore audio errors on unsupported platforms
    }
  }
}
