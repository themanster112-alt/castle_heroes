import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'race_game.dart';

class GameSound {
  /// Sound effects off.
  static final muted = ValueNotifier(false);

  /// Background music off (separate: many parents keep only the effects).
  static final musicMuted = ValueNotifier(false);
  static void toggle() => muted.value = !muted.value;
}

class SoundToggleButton extends StatelessWidget {
  const SoundToggleButton({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: GameSound.muted,
    builder: (context, muted, _) => IconButton(
      tooltip: muted ? 'تشغيل المؤثرات الصوتية' : 'كتم المؤثرات الصوتية',
      onPressed: GameSound.toggle,
      icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
    ),
  );
}

/// One shared player keeps menu taps from creating overlapping sounds.
class MenuAudio {
  /// The sword click is loud in the file itself; play it softly.
  static const clickVolume = 0.25;
  static AudioPlayer? _player;
  static bool _starting = false;

  static Future<void> initialize() async {
    try {
      final player = _player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(AssetSource('audio/menu_click.m4a'));
      GameSound.muted.addListener(_applyMute);
      await player.setVolume(GameSound.muted.value ? 0 : clickVolume);
    } catch (error) {
      debugPrint('Menu sound unavailable: $error');
    }
  }

  static void _applyMute() {
    final player = _player;
    if (player != null) {
      unawaited(player.setVolume(GameSound.muted.value ? 0 : clickVolume));
    }
  }

  static Future<void> playClick() async {
    final player = _player;
    GameAudio.nudge();
    if (player == null || _starting || GameSound.muted.value) return;
    _starting = true;
    try {
      await player.seek(Duration.zero);
      await player.resume();
    } catch (error) {
      debugPrint('Menu sound unavailable: $error');
    } finally {
      _starting = false;
    }
  }
}

/// What changed in a match, as counters, to pick one sound per change.
class _Marks {
  final int correct, wrong, timedOut, steals, eliminated, extended;
  final bool armed, won;
  const _Marks(
    this.correct,
    this.wrong,
    this.timedOut,
    this.steals,
    this.eliminated,
    this.extended,
    this.armed,
    this.won,
  );

  static int _sum(List<int> values) => values.fold(0, (a, b) => a + b);
  static int _count(List<bool> values) => values.where((v) => v).length;

  factory _Marks.of(RaceMatch game) => _Marks(
    _sum(game.correctAnswers),
    _sum(game.wrongAnswers),
    _sum(game.timedOutAnswers),
    _sum(game.steals),
    _count(game.eliminateUsed),
    _count(game.extendUsed),
    game.cannonArmed,
    game.finished && game.resultWinner != null,
  );

  /// The sound for going from [old] to this, most important first.
  String? since(_Marks old) {
    if (won && !old.won) return 'win';
    if (steals > old.steals) return 'steal';
    if (correct > old.correct) return 'correct';
    if (wrong > old.wrong) return 'wrong';
    if (timedOut > old.timedOut) return 'time_up';
    if (armed && !old.armed) return 'cannon';
    if (eliminated > old.eliminated) return 'remove_answer';
    if (extended > old.extended) return 'extra_time';
    return null;
  }
}

/// Background music and sound effects (files in assets/audio/).
class GameAudio {
  static const _musicVolume = .35;
  static final _effects = <String, AudioPlayer>{};
  static AudioPlayer? _music;
  static String? _track;
  static bool _playing = false, _quiet = false, _background = false;
  static AppLifecycleListener? _lifecycle;
  static final _marks = Expando<_Marks>();

  /// Restores the saved switches; call once at start-up.
  static Future<void> initialize() async {
    // The music stops while the player is outside the game (home button,
    // another app, screen off) and comes back when they return.
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) {
        final away =
            state != AppLifecycleState.resumed &&
            state != AppLifecycleState.inactive;
        if (away == _background) return;
        _background = away;
        unawaited(_update());
      },
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      GameSound.muted.value = prefs.getBool('sound_muted') ?? false;
      GameSound.musicMuted.value = prefs.getBool('music_muted') ?? false;
    } catch (_) {}
    GameSound.muted.addListener(() => _save('sound_muted', GameSound.muted));
    GameSound.musicMuted.addListener(() {
      _save('music_muted', GameSound.musicMuted);
      unawaited(_update());
    });
  }

  static void _save(String key, ValueNotifier<bool> value) {
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool(key, value.value))
        .catchError((Object _) => false);
  }

  /// A short effect: correct, wrong, time_up, cannon, steal, win, medal,
  /// remove_answer, extra_time, tick, tick_urgent.
  static Future<void> effect(String name, {double volume = .8}) async {
    if (GameSound.muted.value) return;
    try {
      final player = _effects[name] ??= AudioPlayer()
        ..setReleaseMode(ReleaseMode.stop);
      await player.stop();
      await player.play(AssetSource('audio/sfx_$name.wav'), volume: volume);
    } catch (error) {
      debugPrint('Sound unavailable: $error');
    }
  }

  /// Plays the sound for whatever changed in [game] since the last call with
  /// the same [key] (the game itself by default). The first call is silent.
  static void react(RaceMatch game, {Object? key}) {
    final owner = key ?? game;
    final now = _Marks.of(game);
    final old = _marks[owner];
    _marks[owner] = now;
    final sound = old == null ? null : now.since(old);
    if (sound != null) unawaited(effect(sound));
  }

  /// 'menu' or 'castle'. Browsers start music only after a tap, so the menu
  /// click calls this again until it plays.
  static Future<void> music(String track) async {
    _track = track;
    await _update();
  }

  /// Silences the music while a question is on screen.
  static Future<void> quiet(bool value) async {
    if (_quiet == value) return;
    _quiet = value;
    await _update();
  }

  static String? _loaded;
  static Future<void> _update() async {
    final track = _track;
    if (track == null) return;
    try {
      // No player is created while the music is off.
      if (GameSound.musicMuted.value || _quiet || _background) {
        if (_playing) await _music?.pause();
        _playing = false;
        return;
      }
      final player = _music ??= AudioPlayer()..setReleaseMode(ReleaseMode.loop);
      if (_loaded != track) {
        _loaded = track;
        await player.stop();
        await player.setSource(AssetSource('audio/music_$track.wav'));
        await player.setVolume(_musicVolume);
        _playing = false;
      }
      if (!_playing) {
        await player.resume();
        _playing = true;
      }
    } catch (error) {
      _playing = false;
      debugPrint('Music unavailable: $error');
    }
  }

  /// Called on every menu tap: starts the music the browser blocked.
  static void nudge() {
    if (!_playing) unawaited(_update());
  }
}

class MusicToggleButton extends StatelessWidget {
  const MusicToggleButton({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: GameSound.musicMuted,
    builder: (context, muted, _) => IconButton(
      tooltip: muted ? 'تشغيل الموسيقى' : 'إيقاف الموسيقى',
      onPressed: () => GameSound.musicMuted.value = !muted,
      icon: Icon(muted ? Icons.music_off : Icons.music_note),
    ),
  );
}
