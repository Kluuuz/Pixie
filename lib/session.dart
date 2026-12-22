part of 'player.dart';

Future<void> saveSession(Map<String, String?> values) async {
  try {
    await MusicLibrary.channel.invokeMethod<void>('saveSession', values);
  } on PlatformException catch (e) {
    debugPrint('Playback preferences unavailable: ${e.code}');
  } on MissingPluginException {
    // The Android activity may already be detached.
  }
}

class _PlaybackSession {
  _PlaybackSession(this.player) {
    player.addListener(sync);
  }
  final Playback player;
  Timer? timer;
  List<Track>? order;
  List<Track>? normal;
  String? lastPosition;
  String? lastPending;
  String? lastMode;

  void restore(Map<String, String> data, Map<String, Track> library) {
    List<String> uris(String key) {
      try {
        final value = jsonDecode(data[key] ?? '[]');
        if (value is List) return value.whereType<String>().toList();
      } on FormatException {
        // Drop just the damaged list.
      }
      return [];
    }

    for (final uri in uris('pending')) {
      if (library[uri] case final song?) {
        player._pending.add((id: Object(), song: song));
      }
    }
    final saved = uris('order');
    final index = int.tryParse(data['index'] ?? '') ?? -1;
    if (index < 0 ||
        index >= saved.length ||
        !library.containsKey(saved[index])) {
      return;
    }
    final queue = [for (final uri in saved) ?library[uri]];
    final current = saved.take(index).where(library.containsKey).length;
    final original = [for (final uri in uris('normal')) ?library[uri]];
    if (original.contains(queue[current])) player._normalOrder = original;
    player._repeat =
        LoopMode.values.where((m) => m.name == data['repeat']).firstOrNull ??
        LoopMode.off;
    player._fixedOrder = data['fixed'] == 'true';
    player._queue = queue;
    final ms = int.tryParse(data['position'] ?? '') ?? 0;
    final length = queue[current].duration;
    unawaited(
      player.select(
        current,
        restoreAt: Duration(
          milliseconds: ms < 0 || (length > 0 && ms >= length) ? 0 : ms,
        ),
      ),
    );
  }

  void sync() {
    if (player.failed || player._closed) {
      timer?.cancel();
      timer = null;
      return;
    }
    if (player.loading) return;
    final changes = <String, String?>{};
    final pending = jsonEncode(player._pending.map((e) => e.song.uri).toList());
    if (lastPending != pending) {
      changes['pending'] = lastPending = pending;
    }
    if (player.track != null) {
      // Large queues are serialized only when their order changes.
      if (!identical(order, player._queue) ||
          !identical(normal, player._normalOrder)) {
        order = player._queue;
        normal = player._normalOrder;
        changes['order'] = jsonEncode(order!.map((t) => t.uri).toList());
        changes['normal'] = normal == null
            ? null
            : jsonEncode(normal!.map((t) => t.uri).toList());
      }
      final mode =
          '${player._index}:${player.repeat.name}:${player._fixedOrder}';
      if (mode != lastMode) {
        lastMode = mode;
        changes['index'] = player._index.toString();
        changes['repeat'] = player.repeat.name;
        changes['fixed'] = player._fixedOrder.toString();
      }
      _position(changes);
    }
    if (changes.isNotEmpty) unawaited(saveSession(changes));
    if (player.track != null && player.audio.playing) {
      timer ??= Timer.periodic(
        const Duration(seconds: 15),
        (_) => savePosition(),
      );
    } else {
      timer?.cancel();
      timer = null;
    }
  }

  void _position(Map<String, String?> changes) {
    final value = player.audio.processingState == ProcessingState.completed
        ? '0'
        : player.audio.position.inMilliseconds.toString();
    if (value != lastPosition) changes['position'] = lastPosition = value;
  }

  void savePosition() {
    if (player.track == null || player.loading || player.failed) return;
    final changes = <String, String?>{};
    _position(changes);
    if (changes.isNotEmpty) unawaited(saveSession(changes));
  }

  void dispose() {
    timer?.cancel();
    player.removeListener(sync);
  }
}
