import 'dart:math' as math;

import 'package:flutter/material.dart';

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xff290454), Color(0xff290454), Color(0xff8182b2)],
        stops: [0, .53, 1],
      ),
    ),
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = math.min(
            340.0,
            math.min(bounds.maxWidth * .77, bounds.maxHeight * .59),
          );
          return Align(
            alignment: const Alignment(0, -.33),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/branding/pixie.png',
                  width: width * .72,
                  height: width * .72,
                  filterQuality: FilterQuality.none,
                  excludeFromSemantics: true,
                ),
                SizedBox(height: width * .16),
                Semantics(
                  label: 'Loading Pixie',
                  liveRegion: true,
                  child: RepaintBoundary(
                    child: Container(
                      width: width,
                      height: width * .095,
                      decoration: ShapeDecoration(
                        color: const Color(0xff280551),
                        shape: const StadiumBorder(
                          side: BorderSide(color: Color(0xff16022c)),
                        ),
                      ),
                      child: const _LoadingDot(),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _LoadingDot extends StatefulWidget {
  const _LoadingDot();
  @override
  State<_LoadingDot> createState() => _LoadingDotState();
}

class _LoadingDotState extends State<_LoadingDot>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      motion.stop();
    } else if (!motion.isAnimating) {
      motion.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlignTransition(
    alignment: AlignmentTween(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    ).animate(motion.drive(CurveTween(curve: Curves.easeInOut))),
    child: const AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xff923bf6),
        ),
      ),
    ),
  );
}
