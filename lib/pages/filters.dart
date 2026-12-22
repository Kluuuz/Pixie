import 'package:flutter/material.dart';

import '../player.dart';
import 'pixel_art.dart';

class FilterSheet extends StatefulWidget {
  const FilterSheet(this.initial, {super.key});
  final Filters initial;

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late int minimum = widget.initial.minimum;
  late final extras = {...widget.initial.extras};

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const PixelIcon('bars', size: 25, color: rose),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Library filters',
                  style: TextStyle(color: Colors.white, fontSize: 20),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  minimum = const Filters().minimum;
                  extras.clear();
                }),
                child: const Text('Reset', style: TextStyle(color: lavender)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Minimum length',
            style: TextStyle(color: lavender, fontSize: 14),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final seconds in [0, 15, 30, 60])
                ChoiceChip(
                  label: Text(seconds == 0 ? 'Any' : '${seconds}s'),
                  selected: minimum == seconds,
                  showCheckmark: false,
                  backgroundColor: const Color(0xff471679),
                  selectedColor: rose,
                  labelStyle: TextStyle(
                    color: minimum == seconds ? plum : Colors.white,
                    fontSize: 14,
                  ),
                  side: BorderSide(
                    color: minimum == seconds ? rose : const Color(0xff9466c7),
                  ),
                  shape: BeveledRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  onSelected: (_) => setState(() => minimum = seconds),
                ),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Include alongside music',
            style: TextStyle(color: lavender, fontSize: 14),
          ),
          const SizedBox(height: 12),
          Material(
            color: const Color(0xff401469),
            shape: BeveledRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final item in Filters.categories.entries)
                  CheckboxListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    activeColor: rose,
                    checkColor: plum,
                    side: const BorderSide(color: lavender, width: 2),
                    title: Text(
                      item.value,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white,
                        height: 1.4,
                      ),
                    ),
                    value: extras.contains(item.key),
                    onChanged: (enabled) => setState(() {
                      if (enabled == true) {
                        extras.add(item.key);
                      } else {
                        extras.remove(item.key);
                      }
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'The length limit applies to every category. Hiding the current song stops playback.',
            style: TextStyle(color: lavender, fontSize: 12, height: 1.6),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(
                context,
                Filters(minimum: minimum, extras: extras),
              ),
              child: const Text('Apply filters'),
            ),
          ),
        ],
      ),
    ),
  );
}
