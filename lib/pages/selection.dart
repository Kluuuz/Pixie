import 'package:flutter/material.dart';

import '../collection.dart';
import '../player.dart';
import 'pixel_art.dart';
import 'type.dart';

class SelectionHeader extends StatelessWidget {
  const SelectionHeader({
    super.key,
    required this.history,
    required this.featured,
    required this.favorites,
    required this.onOpen,
    required this.onCreate,
    required this.onPlay,
    required this.onFavorite,
    required this.hasHistory,
  });
  final ListeningHistory history;
  final Track featured;
  final List<Track> favorites;
  final ValueChanged<Shelf> onOpen;
  final VoidCallback onCreate;
  final ValueChanged<Track> onPlay;
  final ValueChanged<Track> onFavorite;
  final bool hasHistory;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onPlay(featured),
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xff300665), Color(0xff614494)],
              ),
              border: Border(
                top: BorderSide(color: Color(0xff974ee4), width: 2),
                bottom: BorderSide(color: Color(0xffb589ff), width: 2),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const _Record(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasHistory ? 'Welcome back!' : 'Welcome to Pixie!',
                        style: heading,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        hasHistory ? 'Most played' : 'Start listening',
                        style: const TextStyle(fontSize: 17, color: lavender),
                      ),
                      const SizedBox(height: 6),
                      TrackLabel(history, featured, size: 44),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: SectionTitle('Favorites', 'heart')),
                if (favorites.isNotEmpty)
                  IconButton(
                    tooltip: 'See all favorites',
                    onPressed: () => onOpen(Shelf.favorites),
                    icon: const Icon(Icons.chevron_right),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (favorites.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(
                  'Tap a heart to save a song here.',
                  style: TextStyle(
                    fontSize: 18,
                    height: 1.2,
                    color: Color(0xffe2d3ff),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, box) {
                  final columns =
                      box.maxWidth < 324 ||
                          MediaQuery.textScalerOf(context).scale(20) > 24
                      ? 1
                      : 2;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      for (final song in favorites.take(columns * 2))
                        SizedBox(
                          width: (box.maxWidth - (columns - 1) * 14) / columns,
                          child: InkWell(
                            onTap: () => onFavorite(song),
                            child: TrackLabel(history, song, size: 52),
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 22),
            const SectionTitle('Your playlists', 'note'),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, box) {
                final largeText =
                    MediaQuery.textScalerOf(context).scale(12) > 15;
                final columns = box.maxWidth < 320 || largeText ? 2 : 4;
                const gap = 12.0;
                final width = (box.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: 14,
                  children: [
                    for (final shelf in <Shelf?>[
                      null,
                      Shelf.recent,
                      Shelf.favorites,
                      Shelf.popular,
                    ])
                      SizedBox(
                        width: width,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: shelf == null ? onCreate : () => onOpen(shelf),
                          child: Column(
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: RepaintBoundary(
                                    child: shelf == null
                                        ? Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              Image.asset(
                                                'assets/branding/create_playlist.png',
                                                fit: BoxFit.cover,
                                                filterQuality:
                                                    FilterQuality.none,
                                                excludeFromSemantics: true,
                                              ),
                                              const Center(
                                                child: PixelIcon(
                                                  'plus',
                                                  size: 32,
                                                  color: Colors.white,
                                                  shadow: true,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Landscape(
                                            shelf.index,
                                            emblem: switch (shelf) {
                                              Shelf.recent => 'clock',
                                              Shelf.favorites => 'heart',
                                              Shelf.popular => 'bars',
                                            },
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                switch (shelf) {
                                  null => 'Create',
                                  Shelf.recent => 'Recent',
                                  _ => shelf.label,
                                },
                                semanticsLabel: shelf == null
                                    ? 'Create playlist'
                                    : null,
                                textAlign: TextAlign.center,
                                style: tabLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, this.icon, {super.key});
  final String text, icon;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(child: Text(text, style: heading)),
      const SizedBox(width: 10),
      PixelIcon(
        icon,
        color: icon == 'heart' ? rose : lavender,
        size: 17,
        shadow: true,
      ),
    ],
  );
}

class TrackLabel extends StatelessWidget {
  const TrackLabel(
    this.history,
    this.song, {
    super.key,
    this.size = 54,
    this.selected = false,
    this.preserveTitleEnd = false,
  });
  final ListeningHistory history;
  final Track song;
  final double size;
  final bool selected;
  final bool preserveTitleEnd;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Cover(history, song, size: size),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (preserveTitleEnd)
              _LibraryTitle(song.title, selected)
            else
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: trackTitle,
              ),
            const SizedBox(height: 2),
            Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: trackArtist,
            ),
          ],
        ),
      ),
    ],
  );
}

// Only the scrolling library needs middle truncation. LayoutBuilder keeps
// measurements local to mounted rows and out of the playback position stream.
class _LibraryTitle extends StatelessWidget {
  const _LibraryTitle(this.title, this.selected);
  final String title;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final style = selected
        ? trackTitle.copyWith(color: const Color(0xffffa8e0))
        : trackTitle;
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final width = box.maxWidth;
        final label = _fitTitle(
          title,
          width,
          DefaultTextStyle.of(context).style.merge(style),
          scaler,
          Directionality.of(context),
        );
        return Text(
          label,
          semanticsLabel: title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}

// Reverse scrolling and returning from the player often display the same
// names. Keep a few screens of labels, never the full library or TextPainters.
final _labels =
    <(String, double, TextStyle, TextScaler, TextDirection), String>{};

String _fitTitle(
  String title,
  double width,
  TextStyle style,
  TextScaler scaler,
  TextDirection direction,
) {
  if (title.isEmpty || title.length * scaler.scale(style.fontSize!) <= width) {
    return title;
  }
  final key = (title, width, style, scaler, direction);
  final cached = _labels[key];
  if (cached != null) return cached;

  final painter = TextPainter(
    textDirection: direction,
    textScaler: scaler,
    maxLines: 1,
  );
  double measure(String text) {
    painter.text = TextSpan(text: text, style: style);
    painter.layout();
    return painter.width;
  }

  // Measure once at natural width. Estimate how many clusters fit from
  // their average advance, then correct for wider letters at either end.
  var label = title;
  final natural = measure(title);
  if (natural > width) {
    final letters = title.characters;
    const limit = 256;
    final prefix = letters.take(limit + 1).toList();
    final suffix = prefix.length <= limit
        ? prefix
        : letters.takeLast(limit ~/ 2).toList();
    final length = prefix.length > limit ? letters.length : prefix.length;
    var count = (length * width / natural).floor().clamp(0, prefix.length - 1);
    label = '\u2026';
    while (count > 1) {
      final start = prefix.take((count + 1) ~/ 2).join();
      final end = suffix.skip(suffix.length - count ~/ 2).join();
      final candidate = '$start\u2026$end';
      final measured = measure(candidate);
      if (measured <= width) {
        label = candidate;
        break;
      }
      count = (count * width / measured).floor().clamp(0, count - 1);
    }
  }
  painter.dispose();
  if (_labels.length >= 128) _labels.remove(_labels.keys.first);
  _labels[key] = label;
  return label;
}

class _Record extends StatelessWidget {
  const _Record();
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: (MediaQuery.sizeOf(context).shortestSide * .26).clamp(
      64.0,
      MediaQuery.sizeOf(context).height < 680 ||
              MediaQuery.textScalerOf(context).scale(19) > 23
          ? 72.0
          : 112.0,
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final scale in [1.0, .88, .78, .68, .58])
          FractionallySizedBox(
            widthFactor: scale,
            heightFactor: scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: scale == 1
                    ? const SweepGradient(
                        colors: [
                          Color(0xff1b082f),
                          Color(0xff664684),
                          Color(0xff170626),
                          Color(0xff190a31),
                          Color(0xff6b4888),
                          Color(0xff1b082f),
                        ],
                      )
                    : null,
                border: Border.all(
                  color: scale == 1 ? lavender : const Color(0x660d062a),
                  width: 1.5,
                ),
              ),
            ),
          ),
        const FractionallySizedBox(
          widthFactor: .48,
          heightFactor: .48,
          child: ClipOval(child: Landscape(0)),
        ),
        const PixelIcon('note', size: 20, color: Colors.white, shadow: true),
        const Positioned(
          top: 3,
          right: 6,
          child: PixelIcon('star', size: 16, color: Color(0xffffc4ec)),
        ),
        const Positioned(
          bottom: 9,
          left: 2,
          child: PixelIcon('star', size: 12, color: Colors.white),
        ),
      ],
    ),
  );
}
