import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../collection.dart';
import '../player.dart';

const lavender = Color(0xffd5bdff);
const rose = Color(0xffff66bb);
const plum = Color(0xff300957);
const sky = LinearGradient(
  begin: Alignment(-1, -.5),
  end: Alignment(1, .45),
  colors: [Color(0xff290053), Color(0xff432477), Color(0xff6955a0)],
);

class Cover extends StatelessWidget {
  const Cover(this.history, this.song, {super.key, this.size = 56});
  final ListeningHistory history;
  final Track song;
  final double size;

  Future<Uint8List?> _thumbnail(BuildContext context) {
    if (!Scrollable.recommendDeferredLoadingForContext(context)) {
      return history.artwork(song.uri);
    }
    return _afterFling(context);
  }

  // Avoid queuing native thumbnail reads for rows that fly past.
  Future<Uint8List?> _afterFling(BuildContext context) async {
    do {
      await WidgetsBinding.instance.endOfFrame;
      if (!context.mounted) return null;
    } while (Scrollable.recommendDeferredLoadingForContext(context));
    return history.artwork(song.uri);
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .22),
    child: SizedBox.square(
      dimension: size,
      child: FutureBuilder(
        key: ValueKey(song.uri),
        future: _thumbnail(context),
        builder: (context, snapshot) {
          final fallback = Landscape(
            song.title.codeUnits.fold<int>(0, (a, b) => a + b) % 3,
          );
          if (!snapshot.hasData) return fallback;
          return Image.memory(
            snapshot.data!,
            fit: BoxFit.cover,
            cacheWidth: 160,
            errorBuilder: (_, _, _) => fallback,
          );
        },
      ),
    ),
  );
}

class Landscape extends StatelessWidget {
  const Landscape(this.scene, {super.key, this.emblem});
  final int scene;
  final String? emblem;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _LandscapePainter(scene),
    child: Center(
      child: emblem == null
          ? null
          : PixelIcon(emblem!, size: 35, color: Colors.white, shadow: true),
    ),
  );
}

const _patterns = {
  'grip': [
    '01100110',
    '01100110',
    '00000000',
    '01100110',
    '01100110',
    '00000000',
    '01100110',
    '01100110',
  ],
  'down': [
    '11000000011',
    '11100000111',
    '01110001110',
    '00111011100',
    '00011111000',
    '00001110000',
    '00000100000',
  ],
  'queue': [
    '111111100000',
    '111111100000',
    '000000001111',
    '111111101111',
    '111111101001',
    '000000001000',
    '111110001000',
    '111110001000',
    '000000111000',
    '000001111000',
    '000001111000',
    '000000110000',
  ],
  'play': [
    '00000111111100000',
    '00011111111111000',
    '00111111111001100',
    '01111111111100110',
    '01111100111110110',
    '11111100001111111',
    '11111100000111111',
    '11111100000011111',
    '11111100000001111',
    '11111100000011111',
    '11111100000111111',
    '11111100001111111',
    '01111100111111110',
    '01111111111111110',
    '00111111111111100',
    '00011111111111000',
    '00000111111100000',
  ],
  'pause': [
    '00000111111100000',
    '00011111111111000',
    '00111111111001100',
    '01111111111100110',
    '01111000100010110',
    '11111000100011111',
    '11111000100011111',
    '11111000100011111',
    '11111000100011111',
    '11111000100011111',
    '11111000100011111',
    '11111000100011111',
    '01111000100011110',
    '01111111111111110',
    '00111111111111100',
    '00011111111111000',
    '00000111111100000',
  ],
  'next': [
    '110000110000',
    '111000111000',
    '111100111100',
    '111110111110',
    '111111111111',
    '111111111111',
    '111110111110',
    '111100111100',
    '111000111000',
    '110000110000',
  ],
  'repeat': [
    '00000001000',
    '00000000100',
    '00111111110',
    '01000000100',
    '10000001000',
    '10000000001',
    '10010000001',
    '00100000010',
    '01111111100',
    '00100000000',
    '00010000000',
  ],
  'shuffle': [
    '00000000100',
    '00000000010',
    '11000001111',
    '00100010010',
    '00010100100',
    '00001000000',
    '00010100100',
    '00100010010',
    '11000001111',
    '00000000010',
    '00000000100',
  ],
  'plus': [
    '00011000',
    '00011000',
    '00011000',
    '11111111',
    '11111111',
    '00011000',
    '00011000',
    '00011000',
  ],
  'home': [
    '000010000',
    '000111000',
    '001111100',
    '011111110',
    '111111111',
    '011111110',
    '011000110',
    '011000110',
    '011000110',
  ],
  'download': [
    '000111000',
    '000111000',
    '000111000',
    '011111110',
    '001111100',
    '000111000',
    '100010001',
    '100000001',
    '111111111',
  ],
  'heart': [
    '01100110',
    '11111111',
    '11111111',
    '11111111',
    '01111110',
    '00111100',
    '00011000',
  ],
  'empty': [
    '01100110',
    '10011001',
    '10000001',
    '10000001',
    '01000010',
    '00100100',
    '00011000',
  ],
  'clock': [
    '001111100',
    '010010010',
    '100010001',
    '100010001',
    '100011101',
    '100000001',
    '100000001',
    '010000010',
    '001111100',
  ],
  'bars': [
    '000010000',
    '000010000',
    '001010001',
    '001010101',
    '101010101',
    '101010101',
    '101010101',
    '101010101',
  ],
  'search': [
    '001110000',
    '010001000',
    '100000100',
    '100000100',
    '100000100',
    '010001000',
    '001110100',
    '000000010',
    '000000001',
  ],
  'note': [
    '00011111',
    '00011111',
    '00010001',
    '00010001',
    '00010001',
    '00010111',
    '01110111',
    '11110000',
    '01100000',
  ],
  'star': ['00100', '00100', '11111', '00100', '00100'],
};

class PixelIcon extends StatelessWidget {
  const PixelIcon(
    this.name, {
    super.key,
    this.size = 20,
    this.color = lavender,
    this.shadow = false,
  });
  final String name;
  final double size;
  final Color color;
  final bool shadow;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _PixelPainter(name, color, shadow)),
  );
}

class _PixelPainter extends CustomPainter {
  const _PixelPainter(this.name, this.color, this.shadow);
  static final _paths = <String, Path>{};
  final String name;
  final Color color;
  final bool shadow;
  @override
  void paint(Canvas canvas, Size size) {
    final rows = _patterns[name]!;
    final unit = size.width / rows.first.length;
    final paint = Paint()..isAntiAlias = false;
    final path = _paths.putIfAbsent(name, () {
      final shape = Path();
      final runs = RegExp('1+');
      for (var y = 0; y < rows.length; y++) {
        for (final run in runs.allMatches(rows[y])) {
          shape.addRect(
            Rect.fromLTRB(
              run.start.toDouble(),
              y.toDouble(),
              run.end.toDouble(),
              y + 1.0,
            ),
          );
        }
      }
      return shape;
    });
    canvas.save();
    canvas.translate(0, (size.height - rows.length * unit) / 2);
    canvas.scale(unit);
    if (shadow) {
      canvas.save();
      canvas.translate(.6, 1);
      canvas.drawPath(path, paint..color = plum);
      canvas.restore();
    }
    canvas.drawPath(path, paint..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PixelPainter old) =>
      name != old.name || color != old.color || shadow != old.shadow;
}

// Small original pixel landscapes for local files without embedded cover art.
class _LandscapePainter extends CustomPainter {
  const _LandscapePainter(this.scene);
  final int scene;
  // Three native-size pixel scenes use about 37 KiB of RGBA data.
  static final _images = <int, ui.Image>{};
  static final _paint = Paint()..filterQuality = FilterQuality.none;
  static const palettes = [
    [
      0xff321366,
      0xff823ca6,
      0xffee699e,
      0xffffb881,
      0xff9b4079,
      0xff562362,
      0xff220e42,
    ],
    [
      0xff171653,
      0xff4843a3,
      0xff9879e9,
      0xffffacd3,
      0xff7650b2,
      0xff402c83,
      0xff190e46,
    ],
    [
      0xff122552,
      0xff185d88,
      0xff3eb5bc,
      0xfffee1ae,
      0xff407695,
      0xff204469,
      0xff101838,
    ],
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final image = _images.putIfAbsent(scene, () {
      final recorder = ui.PictureRecorder();
      _drawScene(Canvas(recorder));
      final picture = recorder.endRecording();
      try {
        return picture.toImageSync(56, 56);
      } finally {
        picture.dispose();
      }
    });
    canvas.drawImageRect(
      image,
      const Rect.fromLTWH(0, 0, 56, 56),
      Offset.zero & size,
      _paint,
    );
  }

  void _drawScene(Canvas canvas) {
    final colors = palettes[scene];
    final p = Paint()..isAntiAlias = false;
    final random = math.Random(87 + scene);
    void block(num x, num y, num w, num h, int color) {
      p.color = Color(color);
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()),
        p,
      );
    }

    for (int y = 0; y < 56; y++) {
      final t = math.min(y, 36) / 12;
      final band = math.min(2, t.floor());
      final c = Color.lerp(
        Color(colors[band]),
        Color(colors[band + 1]),
        t - band,
      )!;
      block(0, y, 56, 1, c.toARGB32());
    }
    for (int i = 0; i < 36; i++) {
      final x = random.nextInt(54) + 1, y = random.nextInt(23) + 1;
      block(x, y, 1, 1, 0x99fff5ff);
      if (i % 10 == 0) {
        block(x - 1, y, 3, 1, 0xffffe3ff);
        block(x, y - 1, 1, 3, 0xffffe3ff);
      }
    }
    final cx = scene == 1 ? 14 : 40;
    final cy = scene == 0 ? 18 : 12;
    for (int dy = -7; dy <= 7; dy++) {
      final radius = math.sqrt(51 - dy * dy).round();
      block(cx - radius, cy + dy, radius * 2 + 1, 1, 0xffffedce);
    }
    for (int i = 0; i < 13; i++) {
      final x = random.nextInt(60) - 8, y = 12 + random.nextInt(19);
      block(x, y, random.nextInt(14) + 4, 1, 0x88ffdddf);
      block(x + 3, y - 1, 5, 1, 0x70ffd6ff);
    }
    for (int layer = 0; layer < 3; layer++) {
      final color = colors[4 + layer];
      for (int x = 0; x < 56; x++) {
        final y =
            31 +
            layer * 6 +
            (math.sin(x * .16 + layer * 2) * 5 + math.cos(x * .33 + layer) * 2)
                .round();
        block(x, y, 1, 56 - y, color);
      }
    }
    if (scene == 0) {
      for (int x = 0; x < 56; x += 6) {
        final h = 8 + random.nextInt(16);
        block(x, 56 - h, 6, h, 0xff24103f);
        block(x + 2, 54 - h, 1, 2, 0xff24103f);
        for (int j = 0; j < h - 3; j += 3) {
          for (int k = 1; k < 6; k += 2) {
            if (random.nextBool()) block(x + k, 58 - h + j, 1, 1, 0xffffa1a8);
          }
        }
      }
    } else {
      for (int x = 0; x < 56; x += 3) {
        final h = 5 + random.nextInt(9) + (x - 28).abs() ~/ 3;
        for (int j = 0; j < h; j++) {
          final w = (j * .22).floor();
          block(x - w, 56 - h + j, w * 2 + 1, 1, colors[6]);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_LandscapePainter old) => old.scene != scene;
}
