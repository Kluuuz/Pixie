import 'package:flutter/material.dart';

import '../player.dart';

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
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Library filters', style: TextStyle(fontSize: 21)),
          const SizedBox(height: 20),
          const Text('Minimum length'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final seconds in [0, 15, 30, 60])
                ChoiceChip(
                  label: Text(seconds == 0 ? 'Any' : '${seconds}s'),
                  selected: minimum == seconds,
                  onSelected: (_) => setState(() => minimum = seconds),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const Text('Include alongside music'),
          for (final item in Filters.categories.entries)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.value),
              value: extras.contains(item.key),
              onChanged: (enabled) => setState(() {
                if (enabled) {
                  extras.add(item.key);
                } else {
                  extras.remove(item.key);
                }
              }),
            ),
          const Text(
            'The length limit applies to all categories. Hiding the current song stops playback.',
            style: TextStyle(fontFamily: 'sans-serif', height: 1.4),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            children: [
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  Filters(minimum: minimum, extras: extras),
                ),
                child: const Text('Apply filters'),
              ),
              TextButton(
                onPressed: () => setState(() {
                  minimum = const Filters().minimum;
                  extras.clear();
                }),
                child: const Text('Reset'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
