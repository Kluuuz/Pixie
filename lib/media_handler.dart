import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import 'player.dart';

/// One Android media session for the lifetime of the Flutter engine.
class PixieMediaHandler extends BaseAudioHandler {
  PixieMediaHandler(this.player) {
    player.addListener(_publish);
    final audio = player.audio;
    _subscriptions.addAll([
      audio.playerStateStream.listen((_) => _publish()),
      audio.durationStream.listen((_) => _publish()),
      audio.positionDiscontinuityStream.listen((_) => _publish()),
    ]);
    _publish();
  }

  final Playback player;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Track? _publishedTrack;
  Duration? _publishedDuration;

  void _publish() {
    final track = player.track;
    if (track == null) {
      if (_publishedTrack != null) {
        _publishedTrack = null;
        mediaItem.add(null);
        playbackState.add(PlaybackState());
      }
      return;
    }

    final audio = player.audio;
    final duration =
        (player.loading ? null : audio.duration) ??
        (track.duration > 0 ? Duration(milliseconds: track.duration) : null);
    if (track != _publishedTrack || duration != _publishedDuration) {
      _publishedTrack = track;
      _publishedDuration = duration;
      mediaItem.add(
        MediaItem(
          id: track.uri,
          title: track.title,
          artist: track.artist,
          duration: duration,
        ),
      );
    }

    final processing = switch (audio.processingState) {
      _ when player.failed => AudioProcessingState.error,
      _ when player.loading => AudioProcessingState.loading,
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    // A queue transition briefly pauses the engine to swap sources. Keep the
    // foreground service alive until the new source starts or the user pauses.
    final playing = player.loading
        ? player.starting
        : audio.playing &&
              !player.failed &&
              processing != AudioProcessingState.completed;
    final buttons = [
      if (player.hasPrevious) MediaControl.skipToPrevious,
      playing ? MediaControl.pause : MediaControl.play,
      if (player.hasNext) MediaControl.skipToNext,
    ];
    // Android extrapolates elapsed time from this snapshot. Avoid sending
    // position updates over the platform channel on every UI slider tick.
    playbackState.add(
      PlaybackState(
        controls: buttons,
        androidCompactActionIndices: List.generate(buttons.length, (i) => i),
        systemActions: const {MediaAction.seek, MediaAction.stop},
        playing: playing,
        processingState: processing,
        updatePosition: player.loading ? Duration.zero : audio.position,
        bufferedPosition: player.loading
            ? Duration.zero
            : audio.bufferedPosition,
        errorMessage: player.failed ? 'Cannot play this file' : null,
      ),
    );
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() => player.next();

  @override
  Future<void> skipToPrevious() => player.previous();

  @override
  Future<void> stop() => player.stop();

  @override
  Future<void> onTaskRemoved() async {
    if (!player.audio.playing && !player.loading) await stop();
  }

  void dispose() {
    player.removeListener(_publish);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    player.dispose();
  }
}
