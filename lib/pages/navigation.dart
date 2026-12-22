import 'package:flutter/material.dart';

import 'pixel_art.dart';

enum PixieTab {
  home('Home', 'home'),
  songs('All Songs', 'note'),
  downloads('Downloads', 'download');

  const PixieTab(this.label, this.icon);
  final String label;
  final String icon;
}

class PixieNavigation extends StatelessWidget {
  const PixieNavigation({
    super.key,
    required this.current,
    required this.onSelect,
  });

  final PixieTab current;
  final ValueChanged<PixieTab> onSelect;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff2b0b50),
    child: SafeArea(
      top: false,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final tab in PixieTab.values) Expanded(child: _button(tab)),
          ],
        ),
      ),
    ),
  );

  Widget _button(PixieTab tab) {
    final selected = current == tab;
    return Semantics(
      selected: selected,
      button: true,
      child: Ink(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: selected ? rose : const Color(0xff8656bc),
              width: 2,
            ),
          ),
          gradient: selected
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xff592477), Color(0xff2b0b50)],
                )
              : null,
        ),
        child: InkWell(
          onTap: () => onSelect(tab),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PixelIcon(
                  tab.icon,
                  color: selected ? rose : lavender,
                  size: 22,
                ),
                const SizedBox(height: 7),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tab.label,
                    style: TextStyle(
                      fontSize: 12,
                      color: selected ? Colors.white : lavender,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DownloadsPlaceholder extends StatelessWidget {
  const DownloadsPlaceholder({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PixelIcon('download', size: 48, color: rose, shadow: true),
          SizedBox(height: 22),
          Text(
            'Coming soon',
            style: TextStyle(fontSize: 22),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 12),
          Text(
            'MP3 downloads and YouTube to MP3',
            textAlign: TextAlign.center,
            style: TextStyle(color: lavender, height: 1.5),
          ),
        ],
      ),
    ),
  );
}
