import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../collection.dart';
import '../player.dart';
import 'pixel_art.dart';
import 'type.dart';

const _ink = Color(0xff3b087e);
const _violet = Color(0xff985aff);

class _SleepTimer extends StatelessWidget {
  const _SleepTimer(this.player);
  final Playback player;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Sleep timer',
    icon: Icon(
      Icons.bedtime_outlined,
      color: player.sleepUntil == null ? Colors.white : rose,
    ),
    onPressed: () async {
      final minutes = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('Sleep timer'),
              subtitle: Text(
                player.sleepUntil == null
                    ? 'Pause playback after…'
                    : 'Pauses at ${TimeOfDay.fromDateTime(player.sleepUntil!).format(context)}',
                style: const TextStyle(color: lavender),
              ),
            ),
            for (final m in [5, 10, 15, 30, 45, 60, 90])
              ListTile(
                leading: const Icon(Icons.timer_outlined, color: lavender),
                title: Text('$m minutes'),
                onTap: () => Navigator.pop(context, m),
              ),
            if (player.sleepUntil != null)
              ListTile(
                title: const Text(
                  'Cancel timer',
                  style: TextStyle(color: rose),
                ),
                onTap: () => Navigator.pop(context, 0),
              ),
          ],
        ),
      );
      if (context.mounted && minutes != null) {
        player.setSleepTimer(minutes == 0 ? null : Duration(minutes: minutes));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              minutes == 0
                  ? 'Sleep timer canceled'
                  : 'Playback will pause in $minutes minutes',
            ),
          ),
        );
      }
    },
  );
}

class NowPlaying extends StatelessWidget {
  const NowPlaying(
    this.player, {
    super.key,
    required this.history,
    required this.onFavorite,
    required this.openQueue,
  });
  final Playback player;
  final ListeningHistory history;
  final Future<void> Function(Track) onFavorite;
  final VoidCallback openQueue;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff210444),
            Color(0xff5914a1),
            Color(0xff310964),
            Color(0xff1c073c),
          ],
          stops: [0, .4, .76, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const RepaintBoundary(child: CustomPaint(painter: _Stars())),
          SafeArea(
            child: ListenableBuilder(
              listenable: player,
              builder: (context, _) {
                final song = player.track;
                if (song == null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted &&
                        ModalRoute.isCurrentOf(context) == true &&
                        player.track == null) {
                      Navigator.pop(context);
                    }
                  });
                  return const SizedBox.expand();
                }
                return LayoutBuilder(
                  builder: (context, box) {
                    final width = math.min(440.0, box.maxWidth * .86);
                    final scaler = MediaQuery.textScalerOf(context);
                    final extraText =
                        2 * (scaler.scale(28) - 28) +
                        2 * (scaler.scale(21) - 21);
                    final available = box.maxHeight - math.max(0.0, extraText);
                    final gap = ((available - width - 310) / 5).clamp(
                      10.0,
                      38.0,
                    );
                    final art = math.min(
                      width,
                      math.max(120.0, available - 310 - gap * 4),
                    );
                    return SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Center(
                          child: SizedBox(
                            width: width,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Minimize player',
                                      onPressed: () => Navigator.pop(context),
                                      icon: const PixelIcon(
                                        'down',
                                        size: 23,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const Expanded(
                                      child: Center(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            children: [
                                              PixelIcon(
                                                'bars',
                                                size: 18,
                                                color: rose,
                                              ),
                                              SizedBox(width: 10),
                                              Text(
                                                'Now playing',
                                                style: heading,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    _SleepTimer(player),
                                    IconButton(
                                      tooltip: 'Queue',
                                      onPressed: openQueue,
                                      icon: Badge.count(
                                        count: player.pendingCount,
                                        isLabelVisible: player.pendingCount > 0,
                                        backgroundColor: rose,
                                        textColor: plum,
                                        child: const PixelIcon(
                                          'queue',
                                          size: 24,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: gap),
                                GestureDetector(
                                  onVerticalDragEnd: (details) {
                                    if ((details.primaryVelocity ?? 0) > 250) {
                                      Navigator.pop(context);
                                    }
                                  },
                                  child: SizedBox.square(
                                    dimension: art,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      fit: StackFit.expand,
                                      children: [
                                        _PixelFrame(
                                          child: _Artwork(
                                            song,
                                            key: ValueKey(song.uri),
                                          ),
                                        ),
                                        const Positioned(
                                          top: -9,
                                          right: 15,
                                          child: PixelIcon(
                                            'star',
                                            size: 21,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const Positioned(
                                          top: 13,
                                          right: -6,
                                          child: PixelIcon(
                                            'star',
                                            size: 12,
                                            color: rose,
                                          ),
                                        ),
                                        const Positioned(
                                          bottom: 16,
                                          left: -8,
                                          child: PixelIcon(
                                            'star',
                                            size: 17,
                                            color: lavender,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                SizedBox(height: gap + 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            song.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 28,
                                              height: 1.12,
                                              color: Colors.white,
                                              shadows: [
                                                Shadow(
                                                  offset: Offset(0, 3),
                                                  color: Color(0xff26054b),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 7),
                                          Text(
                                            song.artist,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 21,
                                              height: 1.15,
                                              color: lavender,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatefulBuilder(
                                      builder: (context, refresh) {
                                        final liked = history.liked(song);
                                        return IconButton(
                                          tooltip: liked
                                              ? 'Remove from favorites'
                                              : 'Add to favorites',
                                          onPressed: () async {
                                            await onFavorite(song);
                                            if (context.mounted) refresh(() {});
                                          },
                                          icon: PixelIcon(
                                            liked ? 'heart' : 'empty',
                                            color: liked ? rose : lavender,
                                            size: 28,
                                            shadow: true,
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                StreamBuilder<Duration?>(
                                  stream: player.audio.durationStream,
                                  initialData: player.audio.duration,
                                  builder: (context, snapshot) => Progress(
                                    player,
                                    player.loading || player.failed
                                        ? Duration.zero
                                        : snapshot.data ??
                                              Duration(
                                                milliseconds: song.duration,
                                              ),
                                    key: ValueKey(song.uri),
                                    expanded: true,
                                  ),
                                ),
                                SizedBox(height: gap + 4),
                                if (player.failed)
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 12),
                                    child: Text(
                                      'Cannot play this file.',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                _Transport(player),
                                SizedBox(height: gap + 14),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _Stars extends CustomPainter {
  const _Stars();
  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(58);
    final paint = Paint()..isAntiAlias = false;
    for (var i = 0; i < 100; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      if (x > size.width * .06 &&
          x < size.width * .94 &&
          y > size.height * .54) {
        continue;
      }
      paint.color = i % 3 == 0
          ? const Color(0x70ff99e2)
          : const Color(0x55ceb7ff);
      final d = i % 4 == 0 ? 3.0 : 1.6;
      canvas.drawRect(Rect.fromLTWH(x, y, d, d), paint);
      if (i % 13 == 0) {
        canvas.drawRect(Rect.fromLTWH(x - d, y, d * 3, d), paint);
        canvas.drawRect(Rect.fromLTWH(x, y - d, d, d * 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Stars oldDelegate) => false;
}

// Two steps at each corner keep the artwork and control deck on the same pixel grid.
class _Corners extends CustomClipper<Path> {
  const _Corners();
  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    return Path()
      ..moveTo(12, 0)
      ..lineTo(w - 12, 0)
      ..lineTo(w - 12, 6)
      ..lineTo(w - 6, 6)
      ..lineTo(w - 6, 12)
      ..lineTo(w, 12)
      ..lineTo(w, h - 12)
      ..lineTo(w - 6, h - 12)
      ..lineTo(w - 6, h - 6)
      ..lineTo(w - 12, h - 6)
      ..lineTo(w - 12, h)
      ..lineTo(12, h)
      ..lineTo(12, h - 6)
      ..lineTo(6, h - 6)
      ..lineTo(6, h - 12)
      ..lineTo(0, h - 12)
      ..lineTo(0, 12)
      ..lineTo(6, 12)
      ..lineTo(6, 6)
      ..lineTo(12, 6)
      ..close();
  }

  @override
  bool shouldReclip(_Corners oldClipper) => false;
}

class _PixelFrame extends StatelessWidget {
  const _PixelFrame({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      Transform.translate(
        offset: const Offset(0, 6),
        child: const ClipPath(
          clipper: _Corners(),
          child: ColoredBox(color: Color(0xff190434)),
        ),
      ),
      ClipPath(
        clipper: const _Corners(),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xffe4cdff), _violet, Color(0xff773ad8)],
              stops: [0, .45, 1],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: ClipPath(
              clipper: const _Corners(),
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      ),
    ],
  );
}

class _Artwork extends StatefulWidget {
  const _Artwork(this.song, {super.key});
  final Track song;
  @override
  State<_Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<_Artwork> {
  late final image = MusicLibrary.channel.invokeMethod<Uint8List>(
    'playerArtwork',
    widget.song.uri,
  );
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: image,
    builder: (context, snapshot) {
      final fallback = Landscape(
        widget.song.title.codeUnits.fold<int>(0, (a, b) => a + b) % 3,
      );
      return snapshot.hasData
          ? Image.memory(
              snapshot.data!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback;
    },
  );
}

class _Transport extends StatelessWidget {
  const _Transport(this.player);
  final Playback player;
  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 385).clamp(.84, 1.13);
    Widget button(
      String label,
      String icon,
      double size,
      VoidCallback? action, {
      bool active = false,
      bool primary = false,
      bool reverse = false,
      bool one = false,
    }) => Expanded(
      flex: primary ? 5 : 4,
      child: Center(
        child: IconButton(
          tooltip: label,
          onPressed: action,
          isSelected: active,
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            backgroundColor: active
                ? const Color(0xffffb6e5)
                : Colors.transparent,
          ),
          icon: Stack(
            alignment: Alignment.center,
            children: [
              if (primary)
                Container(
                  width: 48 * scale,
                  height: 48 * scale,
                  color: const Color(0xffff93cd),
                ),
              Transform.flip(
                flipX: reverse,
                child: PixelIcon(
                  icon,
                  size: size * scale,
                  color: action == null ? _ink.withValues(alpha: .48) : _ink,
                ),
              ),
              if (one)
                const Text(
                  '1',
                  style: TextStyle(
                    fontFamily: displayFont,
                    fontSize: 9,
                    color: _ink,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final repeat = player.repeat;
    return SizedBox(
      height: 94 * scale,
      child: _PixelFrame(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xffe3ccff), Color(0xffc29bf6)],
            ),
          ),
          child: Row(
            children: [
              button(
                'Repeat: ${repeat.name}',
                'repeat',
                24,
                player.cycleRepeat,
                active: repeat != LoopMode.off,
                one: repeat == LoopMode.one,
              ),
              button(
                'Previous',
                'next',
                32,
                player.hasPrevious && !player.loading ? player.previous : null,
                reverse: true,
              ),
              if (player.loading)
                const Expanded(
                  flex: 5,
                  child: Center(child: CircularProgressIndicator(color: _ink)),
                )
              else if (player.failed)
                Expanded(
                  flex: 5,
                  child: TextButton(
                    onPressed: player.toggle,
                    child: const FittedBox(
                      child: Text('Retry', style: TextStyle(color: _ink)),
                    ),
                  ),
                )
              else
                StreamBuilder<PlayerState>(
                  stream: player.audio.playerStateStream,
                  initialData: player.audio.playerState,
                  builder: (context, snapshot) {
                    final state = snapshot.requireData;
                    final playing =
                        state.playing &&
                        state.processingState != ProcessingState.completed;
                    return button(
                      playing ? 'Pause' : 'Play',
                      playing ? 'pause' : 'play',
                      60,
                      player.toggle,
                      primary: true,
                    );
                  },
                ),
              button(
                'Next',
                'next',
                32,
                player.hasNext && !player.loading ? player.next : null,
              ),
              button(
                'Shuffle',
                'shuffle',
                24,
                player.toggleShuffle,
                active: player.shuffled,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String stamp(int ms) =>
    '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

class Progress extends StatefulWidget {
  const Progress(this.player, this.length, {super.key, this.expanded = false});
  final Playback player;
  final Duration length;
  final bool expanded;
  @override
  State<Progress> createState() => _ProgressState();
}

class _ProgressState extends State<Progress> {
  double? dragging;
  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
    stream: TickerMode.valuesOf(context).enabled
        ? widget.player.audio.positionStream
        : null,
    initialData: widget.player.audio.position,
    builder: (context, snapshot) {
      final end = widget.length.inMilliseconds;
      final value = (dragging ?? snapshot.data?.inMilliseconds ?? 0)
          .clamp(0, end)
          .toDouble();
      final slider = Semantics(
        label: 'Playback position',
        child: Slider(
          semanticFormatterCallback: (ms) => end > 0
              ? '${stamp(ms.round())} of ${stamp(end)}'
              : 'Duration unknown',
          activeColor: rose,
          inactiveColor: const Color(0xff8965bc),
          value: value,
          max: end.toDouble(),
          onChanged: end == 0 ? null : (v) => setState(() => dragging = v),
          onChangeEnd: (v) {
            widget.player.seek(Duration(milliseconds: v.round()));
            setState(() => dragging = null);
          },
        ),
      );
      if (widget.expanded) {
        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 6,
                trackShape: const RectangularSliderTrackShape(),
                thumbColor: Colors.white,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayColor: rose.withValues(alpha: .2),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: SizedBox(height: 48, child: slider),
            ),
            DefaultTextStyle(
              style: DefaultTextStyle.of(context).style
                  .copyWith(fontSize: 17, color: lavender),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(stamp(value.round())),
                  Text(end > 0 ? stamp(end) : '--:--'),
                ],
              ),
            ),
          ],
        );
      }
      return DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 16, color: lavender),
        child: Row(
          children: [
            Text(stamp(value.round())),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5,
                  ),
                ),
                child: SizedBox(height: 48, child: slider),
              ),
            ),
            Text(stamp(end)),
          ],
        ),
      );
    },
  );
}
