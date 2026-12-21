import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

typedef Track = ({String title, String artist, String uri});

class MusicLibrary {
  static const channel = MethodChannel('pixie/music');

  Future<List<Track>> load({bool request = false}) async {
    final rows = await channel.invokeListMethod<dynamic>('tracks', request);
    return [
      for (final row in rows ?? [])
        (
          title: row['title'] as String,
          artist: row['artist'] == '<unknown>'
              ? 'Unknown artist'
              : row['artist'] as String,
          uri: row['uri'] as String,
        ),
    ];
  }

  Future<void> settings() => channel.invokeMethod<void>('settings');
}

class Playback extends ChangeNotifier {
  Playback(this.audio) {
    _errors = audio.errorStream.listen((_) => _fail());
  }

  final AudioPlayer audio;
  late final StreamSubscription<PlayerException> _errors;
  Track? track;
  bool loading = false;
  bool failed = false;
  bool _closed = false;

  void _fail() {
    if (_closed) return;
    failed = true;
    loading = false;
    notifyListeners();
  }

  Future<void> select(Track song) async {
    if (loading) return;
    loading = true;
    failed = false;
    track = song;
    notifyListeners();
    try {
      await audio.pause();
      if (_closed) return;
      await audio.setAudioSource(AudioSource.uri(Uri.parse(song.uri)));
      if (_closed || failed) return;
      loading = false;
      notifyListeners();
      await audio.play();
    } catch (_) {
      if (track == song) _fail();
    }
  }

  Future<void> toggle() async {
    if (loading || track == null) return;
    if (failed) return select(track!);
    try {
      if (audio.processingState == ProcessingState.completed) {
        await audio.seek(Duration.zero);
      } else if (audio.playing) {
        await audio.pause();
        return;
      }
      if (!_closed) await audio.play();
    } catch (_) {
      _fail();
    }
  }

  Future<void> seek(Duration position) async {
    try {
      await audio.seek(position);
    } catch (_) {
      _fail();
    }
  }

  @override
  void dispose() {
    _closed = true;
    _errors.cancel();
    audio.dispose();
    super.dispose();
  }
}
