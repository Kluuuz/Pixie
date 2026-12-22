import 'package:flutter/material.dart';

import '../collection.dart';
import '../player.dart';
import 'pixel_art.dart';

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
              border: Border.symmetric(
                horizontal: BorderSide(color: Color(0xff974ee4), width: 2),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 18, 18, 18),
            child: Row(
              children: [
                const _Record(),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          hasHistory ? 'Welcome back!' : 'Welcome to Pixie!',
                          style: const TextStyle(fontSize: 20),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        hasHistory ? 'Most played' : 'Start listening',
                        style: const TextStyle(fontSize: 12, color: lavender),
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
            const SizedBox(height: 10),
            if (favorites.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(
                  'Tap a heart to save a song here.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: Color(0xffe2d3ff),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, box) {
                  final columns =
                      box.maxWidth < 300 ||
                          MediaQuery.textScalerOf(context).scale(14) > 19
                      ? 1
                      : 2;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      for (final song in favorites.take(4))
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
                              const SizedBox(height: 9),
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
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                ),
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
      Flexible(
        child: Text(text, style: const TextStyle(fontSize: 21, height: 1.4)),
      ),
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
  });
  final ListeningHistory history;
  final Track song;
  final double size;
  final bool selected;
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
            Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: size >= 54 ? 16 : 14,
                color: selected ? const Color(0xffffa8e0) : Colors.white,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: const Color(0xffe1d0fa),
                fontSize: size >= 54 ? 12 : 11,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Record extends StatelessWidget {
  const _Record();
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: MediaQuery.sizeOf(context).width < 360 ? 78 : 112,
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
