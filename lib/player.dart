import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

part 'session.dart';

typedef Track = ({
  String title,
  String artist,
  String uri,
  int duration,
  String kind,
  String album,
  int albumId,
  String folder,
  int added,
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
    try {
      if (jsonDecode(raw) case {
        'minimum': int minimum,
        'extras': List extras,
      }) {
        return Filters(
          minimum: [0, 15, 30, 60].contains(minimum) ? minimum : 30,
          extras: extras
              .whereType<String>()
              .where(categories.containsKey)
              .toSet(),
        );
      }
    } on FormatException {
      // A damaged preference must not prevent access to the library.
    }
    return const Filters();
  }
}

class MusicLibrary {
  static const channel = MethodChannel('pixie/music');

  Future<Filters> preferences() async =>
      Filters.decode(await channel.invokeMethod<String>('filters'));
  Future<void> save(Filters value) =>
      channel.invokeMethod<void>('saveFilters', value.encode());

  static String label(String? value, String fallback) =>
      value == null || value.trim().isEmpty || value == '<unknown>'
      ? fallback
      : value.trim();

  Future<List<Track>> load({bool request = false, bool rescan = false}) async {
    final rows = await channel.invokeListMethod<dynamic>(
      rescan ? 'rescan' : 'tracks',
      request,
    );
    final unique = <String, Track>{};
    for (final row in rows ?? []) {
      final uri = row['uri'] as String;
      unique[uri] = (
        title: row['title'] as String,
        artist: label(row['artist'], 'Unknown artist'),
        uri: uri,
        duration: row['duration'] as int? ?? 0,
        album: label(row['album'], 'Unknown album'),
        albumId: row['albumId'] as int? ?? 0,
        folder: label(row['folder'], 'Unknown folder'),
        added: row['added'] as int? ?? 0,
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
      _session?.sync();
      _syncListening();
      if (!loading &&
          !failed &&
          !_closed &&
          audio.playing &&
          state.playing &&
          state.processingState == ProcessingState.completed) {
        if (repeat == LoopMode.one && track != null) {
          select(_index);
        } else if (hasNext) {
          next();
        } else {
          pause();
        }
      }
    });
  }

  final AudioPlayer audio;
  _PlaybackSession? _session;
  void restoreSession(Map<String, String> data, Map<String, Track> library) {
    if (_session != null || _closed) return;
    _session = _PlaybackSession(this);
    if (track == null) _session!.restore(data, library);
  }

  void checkpoint() => _session?.savePosition();

  Timer? _sleep;
  DateTime? sleepUntil;
  void setSleepTimer(Duration? delay) {
    _sleep?.cancel();
    sleepUntil = delay == null ? null : DateTime.now().add(delay);
    if (delay != null) {
      _sleep = Timer(delay, () {
        sleepUntil = null;
        unawaited(pause());
        notifyListeners();
      });
    }
    notifyListeners();
  }

  final _listens = StreamController<ListenEvent>.broadcast();
  Stream<ListenEvent> get listens => _listens.stream;
  late final StreamSubscription<Duration?> _durations;
  late final StreamSubscription<PlayerException> _errors;
  late final StreamSubscription<PlayerState> _states;
  List<Track> _queue = const [];
  List<Track>? _normalOrder;
  bool get shuffled => _normalOrder != null;
  LoopMode _repeat = LoopMode.off;
  LoopMode get repeat => _repeat;
  void cycleRepeat() {
    _repeat = switch (_repeat) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    notifyListeners();
  }

  void toggleShuffle() {
    final current = track;
    if (current == null) return;
    if (shuffled) {
      _queue = _normalOrder!;
      _normalOrder = null;
      _index = _queue.indexWhere((item) => item.uri == current.uri);
    } else {
      _shuffle();
    }
    notifyListeners();
  }

  void _shuffle() {
    _normalOrder = _queue;
    final remaining = _queue.toList()
      ..removeAt(_index)
      ..shuffle();
    _queue = [_queue[_index], ...remaining];
    _index = 0;
  }

  // Each queued occurrence needs its own identity, including repeated songs.
  final _pending = <({Object id, Track song})>[];
  bool _fixedOrder = false;
  int get pendingCount => _pending.length;
  Track pendingAt(int index) => _pending[index].song;
  Object pendingId(int index) => _pending[index].id;
  void movePending(int from, int to) {
    if (from == to || from >= pendingCount || to >= pendingCount) return;
    _pending.insert(to, _pending.removeAt(from));
    notifyListeners();
  }

  void enqueue(Track song) {
    _pending.add((id: Object(), song: song));
    notifyListeners();
  }

  void removePending(int index) {
    _pending.removeAt(index);
    notifyListeners();
  }

  void clearPending() {
    _pending.clear();
    notifyListeners();
  }

  Future<void> playPending(int index) async {
    if (loading || _closed) return;
    final song = _pending.removeAt(index).song;
    if (_normalOrder case final original?) {
      if (!original.any((item) => item.uri == song.uri)) {
        _normalOrder = [...original, song];
      }
    }
    // Keep the previous track reachable, and don't replay a promoted song
    // when the automatic list catches up with the manual queue.
    final order = <Track>[
      ..._queue.take(_index + 1),
      song,
      if (_index >= 0)
        ..._queue.skip(_index + 1).where((item) => item.uri != song.uri),
    ];
    _queue = order;
    _fixedOrder = true;
    await select(_index + 1);
  }

  int _index = -1;
  int _operation = 0;
  bool _playWhenReady = false;
  bool get starting => loading && _playWhenReady;
  Track? get track => _index < 0 ? null : _queue[_index];
  bool get _wrap => _index >= 0 && repeat == LoopMode.all;
  bool get hasPrevious => _index > 0 || _wrap;
  bool get hasNext =>
      _index >= 0 &&
      (_pending.isNotEmpty || _index + 1 < _queue.length || _wrap);
  Future<void> next() async {
    if (_pending.isNotEmpty) return playPending(0);
    if (hasNext) await select((_index + 1) % _queue.length);
  }

  Future<void> previous() async {
    if (hasPrevious) await select((_index - 1) % _queue.length);
  }

  void updateQueue(List<Track> visible, {Map<String, Track>? library}) {
    final current = track;
    final lookup = library ?? {for (final song in visible) song.uri: song};
    _pending.removeWhere((entry) => !lookup.containsKey(entry.song.uri));
    for (var i = 0; i < _pending.length; i++) {
      final item = _pending[i];
      _pending[i] = (id: item.id, song: lookup[item.song.uri]!);
    }
    if (current != null && (_fixedOrder || shuffled)) {
      if (_normalOrder case final original?) {
        _normalOrder = [for (final song in original) ?lookup[song.uri]];
      }
      final prior = _queue
          .take(_index)
          .where((song) => lookup.containsKey(song.uri))
          .length;
      _queue = [for (final song in _queue) ?lookup[song.uri]];
      _index = lookup.containsKey(current.uri) ? prior : -1;
    } else {
      _queue = visible;
      _index = current == null
          ? -1
          : visible.indexWhere((item) => item.uri == current.uri);
    }
    if (current == null) {
      notifyListeners();
      return;
    }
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

  Future<void> select(
    int index, {
    List<Track>? queue,
    bool fixedOrder = false,
    Duration? restoreAt,
  }) async {
    if (loading || _closed) return;
    _resetListening();
    // Replace the queue and current index together so the Android media
    // session stays active even if the old track isn't in the new playlist.
    if (queue != null) {
      _queue = queue;
      _fixedOrder = fixedOrder;
    }
    final operation = ++_operation;
    _index = index;
    if (queue != null && shuffled) _shuffle();
    _playWhenReady = restoreAt == null;
    final song = _queue[_index];
    loading = true;
    failed = false;
    notifyListeners();
    try {
      await audio.pause();
      if (_closed || operation != _operation) return;
      await audio.setAudioSource(
        AudioSource.uri(Uri.parse(song.uri)),
        initialPosition: restoreAt,
      );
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
    final operation = _operation;
    try {
      await audio.pause();
    } catch (_) {
      if (operation == _operation) _fail();
    }
  }

  Future<void> stop() async {
    checkpoint();
    _sleep?.cancel();
    sleepUntil = null;
    _resetListening();
    _operation++;
    _normalOrder = null;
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
      if (operation == _operation) checkpoint();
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
    _sleep?.cancel();
    _session?.dispose();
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
