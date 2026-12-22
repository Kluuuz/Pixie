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

typedef ListenEvent = ({Track song, bool qualified});

class Playback extends ChangeNotifier {
  Playback(this.audio, {Stopwatch? listeningClock})
    : _listened = listeningClock ?? Stopwatch() {
    _errors = audio.errorStream.listen((_) => _fail());
    _durations = audio.durationStream.listen((_) => _syncListening());
    _states = audio.playerStateStream.listen((state) {
      _syncListening();
      if (!loading &&
          !failed &&
          state.playing &&
          state.processingState == ProcessingState.completed) {
        if (hasNext) {
          next();
        } else {
          pause();
        }
      }
    });
  }

  final AudioPlayer audio;
  final _listens = StreamController<ListenEvent>.broadcast();
  Stream<ListenEvent> get listens => _listens.stream;
  late final StreamSubscription<Duration?> _durations;
  late final StreamSubscription<PlayerException> _errors;
  late final StreamSubscription<PlayerState> _states;
  List<Track> _queue = const [];
  int _index = -1;
  int _operation = 0;
  bool _playWhenReady = false;
  bool get starting => loading && _playWhenReady;
  Track? get track => _index < 0 ? null : _queue[_index];
  bool get hasPrevious => _index > 0;
  bool get hasNext => _index >= 0 && _index + 1 < _queue.length;
  Future<void> next() async {
    if (hasNext) await select(_index + 1);
  }

  Future<void> previous() async {
    if (hasPrevious) await select(_index - 1);
  }

  void updateQueue(List<Track> visible) {
    final current = track?.uri;
    _queue = visible;
    if (current == null) return;
    _index = visible.indexWhere((item) => item.uri == current);
    if (_index < 0) {
      unawaited(stop());
      return;
    }
    notifyListeners();
  }

  bool loading = false;
  bool failed = false;
  bool _closed = false;

  // Only time spent playing a ready source counts. The playhead can jump
  // arbitrarily on seek, so it never contributes to the listening clock.
  final Stopwatch _listened;
  Timer? _threshold;
  bool _started = false;
  bool _counted = false;
  int _seeks = 0;

  void _syncListening() {
    _threshold?.cancel();
    _threshold = null;
    final song = track;
    if (_closed || song == null || loading || failed || _counted) return;
    final ready =
        _seeks == 0 &&
        audio.playing &&
        audio.processingState == ProcessingState.ready;
    if (!ready) _listened.stop();
    if (!_started && !ready) return;
    if (!_started) {
      _started = true;
      _listens.add((song: song, qualified: false));
    }
    final duration = audio.duration ?? Duration(milliseconds: song.duration);
    final target =
        duration > Duration.zero && duration < const Duration(minutes: 1)
        ? duration ~/ 2
        : const Duration(seconds: 30);
    final remaining = target - _listened.elapsed;
    if (remaining <= Duration.zero) {
      _counted = true;
      _listened.stop();
      _listens.add((song: song, qualified: true));
    } else if (ready) {
      _listened.start();
      // No periodic polling, including when the app is in the background.
      _threshold = Timer(remaining, _syncListening);
    }
  }

  void _resetListening() {
    _threshold?.cancel();
    _threshold = null;
    _listened
      ..stop()
      ..reset();
    _started = _counted = false;
    _seeks = 0;
  }

  void _fail() {
    if (_closed || track == null) return;
    _resetListening();
    failed = true;
    loading = false;
    notifyListeners();
  }

  Future<void> select(int index, {List<Track>? queue}) async {
    if (loading || _closed) return;
    _resetListening();
    // Replace the queue and current index together so the Android media
    // session stays active even if the old track isn't in the new playlist.
    if (queue != null) _queue = queue;
    final operation = ++_operation;
    _index = index;
    _playWhenReady = true;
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
      if (_playWhenReady) {
        _start(operation);
      }
      notifyListeners();
    } catch (_) {
      if (operation == _operation) _fail();
    }
  }

  // just_audio's play future completes on pause or completion. Media commands
  // must return as soon as playback has been requested.
  void _start(int operation) {
    unawaited(
      audio.play().catchError((Object error) {
        if (operation == _operation) _fail();
      }),
    );
  }

  Future<void> toggle() =>
      audio.playing &&
          audio.processingState != ProcessingState.completed &&
          !failed
      ? pause()
      : play();

  Future<void> play() async {
    if (_closed || track == null) return;
    _playWhenReady = true;
    if (loading) {
      notifyListeners();
      return;
    }
    if (failed) return select(_index);
    final operation = _operation;
    try {
      if (audio.processingState == ProcessingState.completed) {
        _resetListening();
        await audio.seek(Duration.zero);
      }
      if (!_closed &&
          operation == _operation &&
          _playWhenReady &&
          !audio.playing) {
        _start(operation);
      }
    } catch (_) {
      if (operation == _operation) _fail();
    }
  }

  Future<void> pause() async {
    _playWhenReady = false;
    if (_closed || track == null) return;
    if (loading) notifyListeners();
    try {
      await audio.pause();
    } catch (_) {
      _fail();
    }
  }

  Future<void> stop() async {
    _resetListening();
    _operation++;
    _index = -1;
    _playWhenReady = loading = failed = false;
    notifyListeners();
    await audio.stop();
  }

  Future<void> seek(Duration position) async {
    if (loading || failed || track == null) return;
    final operation = _operation;
    _seeks++;
    _syncListening();
    try {
      await audio.seek(position);
    } catch (_) {
      if (operation == _operation) _fail();
    } finally {
      if (operation == _operation && !failed && !_closed) {
        _seeks--;
        _syncListening();
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    _resetListening();
    _listens.close();
    _durations.cancel();
    _errors.cancel();
    _states.cancel();
    audio.dispose();
    super.dispose();
  }
}
