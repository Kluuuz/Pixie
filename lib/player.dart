import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

typedef Track = ({
  String title,
  String artist,
  String uri,
  int duration,
  String kind,
});

class Filters {
  const Filters({this.minimum = 30, this.extras = const {}});
  final int minimum;
  final Set<String> extras;
  static const categories = {
    'ringtone': 'Ringtones',
    'alert': 'Notifications and alarms',
    'recording': 'Voice recordings',
    'other': 'Other audio',
  };

  bool allows(Track song) =>
      (song.kind == 'music' || extras.contains(song.kind)) &&
      (song.duration <= 0 || song.duration >= minimum * 1000);

  String encode() =>
      jsonEncode({'minimum': minimum, 'extras': extras.toList()});
  factory Filters.decode(String? raw) {
    if (raw == null) return const Filters();
    final data = jsonDecode(raw);
    return Filters(
      minimum: data['minimum'],
      extras: Set<String>.from(data['extras']),
    );
  }
}

class MusicLibrary {
  static const channel = MethodChannel('pixie/music');

  Future<Filters> preferences() async =>
      Filters.decode(await channel.invokeMethod<String>('filters'));
  Future<void> save(Filters value) =>
      channel.invokeMethod<void>('saveFilters', value.encode());

  Future<List<Track>> load({bool request = false}) async {
    final rows = await channel.invokeListMethod<dynamic>('tracks', request);
    final unique = <String, Track>{};
    for (final row in rows ?? []) {
      final uri = row['uri'] as String;
      unique[uri] = (
        title: row['title'] as String,
        artist: row['artist'] == '<unknown>'
            ? 'Unknown artist'
            : row['artist'] as String,
        uri: uri,
        duration: row['duration'] as int? ?? 0,
        kind: row['kind'] as String? ?? 'music',
      );
    }
    return unique.values.toList(growable: false);
  }

  Future<void> settings() => channel.invokeMethod<void>('settings');
}

class Playback extends ChangeNotifier {
  Playback(this.audio) {
    _errors = audio.errorStream.listen((_) => _fail());
    _states = audio.playerStateStream.listen((state) {
      if (!loading &&
          !failed &&
          state.playing &&
          state.processingState == ProcessingState.completed &&
          hasNext) {
        next();
      }
    });
  }

  final AudioPlayer audio;
  late final StreamSubscription<PlayerException> _errors;
  late final StreamSubscription<PlayerState> _states;
  List<Track> _queue = const [];
  int _index = -1;
  int _operation = 0;
  Track? get track => _index < 0 ? null : _queue[_index];
  bool get hasPrevious => _index > 0;
  bool get hasNext => _index >= 0 && _index + 1 < _queue.length;
  void next() {
    if (hasNext) select(_index + 1);
  }

  void previous() {
    if (hasPrevious) select(_index - 1);
  }

  void updateQueue(List<Track> visible) {
    final current = track?.uri;
    _queue = visible;
    if (current == null) return;
    _index = visible.indexWhere((item) => item.uri == current);
    if (_index < 0) {
      _operation++;
      loading = failed = false;
      unawaited(audio.stop());
    }
    notifyListeners();
  }

  bool loading = false;
  bool failed = false;
  bool _closed = false;

  void _fail() {
    if (_closed) return;
    failed = true;
    loading = false;
    notifyListeners();
  }

  Future<void> select(int index) async {
    if (loading || _closed) return;
    final operation = ++_operation;
    _index = index;
    final song = _queue[index];
    loading = true;
    failed = false;
    notifyListeners();
    try {
      await audio.pause();
      if (_closed || operation != _operation) return;
      await audio.setAudioSource(AudioSource.uri(Uri.parse(song.uri)));
      if (_closed || failed || operation != _operation) return;
      loading = false;
      notifyListeners();
      await audio.play();
    } catch (_) {
      if (operation == _operation) _fail();
    }
  }

  Future<void> toggle() async {
    if (loading || track == null) return;
    if (failed) return select(_index);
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
    _states.cancel();
    audio.dispose();
    super.dispose();
  }
}
