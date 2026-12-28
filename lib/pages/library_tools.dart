import 'package:flutter/material.dart';

import '../player.dart';
import 'pixel_art.dart';
import 'type.dart';

enum SongSort {
  title('Title'),
  artist('Artist'),
  duration('Duration'),
  added('Date added');

  const SongSort(this.label);
  final String label;
}

List<Track> sortedSongs(List<Track> source, SongSort? sort, bool descending) {
  if (sort == null) return source;
  final keys = [
    for (final song in source)
      (
        track: song,
        title: song.title.toLowerCase(),
        artist: sort == SongSort.artist ? song.artist.toLowerCase() : '',
      ),
  ];
  keys.sort((a, b) {
    final value = switch (sort) {
      SongSort.title => a.title.compareTo(b.title),
      SongSort.artist => a.artist.compareTo(b.artist),
      SongSort.duration => a.track.duration.compareTo(b.track.duration),
      SongSort.added => a.track.added.compareTo(b.track.added),
    };
    if (value != 0) return descending ? -value : value;
    final title = a.title.compareTo(b.title);
    return title == 0 ? a.track.uri.compareTo(b.track.uri) : title;
  });
  return [for (final key in keys) key.track];
}

enum GroupBy {
  albums('Albums', Icons.album_outlined),
  artists('Artists', Icons.person_outline),
  folders('Folders', Icons.folder_outlined);

  const GroupBy(this.label, this.icon);
  final String label;
  final IconData icon;

  SongGroup group(Track track) => switch (this) {
    GroupBy.albums => (type: this, name: track.album, id: track.albumId),
    GroupBy.artists => (type: this, name: track.artist, id: 0),
    GroupBy.folders => (type: this, name: track.folder, id: 0),
  };
}

typedef SongGroup = ({GroupBy type, String name, int id});

Future<SongGroup?> pickGroup(
  BuildContext context,
  GroupBy type,
  List<Track> tracks,
) {
  final counts = <SongGroup, int>{};
  final artists = <SongGroup, String>{};
  for (final track in tracks) {
    final key = type.group(track);
    counts[key] = (counts[key] ?? 0) + 1;
    if (type == GroupBy.albums) artists.putIfAbsent(key, () => track.artist);
  }
  final groups = counts.keys.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return showModalBottomSheet<SongGroup>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .72,
    ),
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(type.label, style: heading.copyWith(color: rose)),
        const SizedBox(height: 12),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: groups.length,
            itemBuilder: (context, index) {
              final key = groups[index];
              return ListTile(
                leading: Icon(type.icon, color: lavender),
                title: Text(
                  key.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: artists[key] == null
                    ? null
                    : Text(
                        artists[key]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: Text(
                  '${counts[key]}',
                  style: const TextStyle(color: lavender),
                ),
                onTap: () => Navigator.pop(context, key),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class LibraryMenu extends StatelessWidget {
  const LibraryMenu(
    this.sort,
    this.descending,
    this.onSort,
    this.onGroup, {
    super.key,
  });
  final SongSort? sort;
  final bool descending;
  final void Function(SongSort, bool) onSort;
  final ValueChanged<GroupBy> onGroup;

  @override
  Widget build(BuildContext context) => PopupMenuButton<Enum>(
    tooltip: 'Browse and sort',
    icon: const Icon(Icons.sort, color: lavender),
    onSelected: (value) {
      if (value is GroupBy) onGroup(value);
      if (value is SongSort) {
        onSort(
          value,
          value == (sort ?? SongSort.title)
              ? !descending
              : value == SongSort.added,
        );
      }
    },
    itemBuilder: (_) => [
      for (final type in GroupBy.values)
        PopupMenuItem(
          value: type,
          child: Row(
            children: [
              Icon(type.icon, color: lavender),
              const SizedBox(width: 12),
              Text(type.label),
            ],
          ),
        ),
      const PopupMenuDivider(),
      const PopupMenuItem(
        enabled: false,
        child: Text('Sort by', style: TextStyle(color: rose)),
      ),
      for (final field in SongSort.values)
        PopupMenuItem(
          value: field,
          child: Row(
            children: [
              Expanded(child: Text(field.label)),
              if (field == (sort ?? SongSort.title))
                Icon(
                  descending ? Icons.arrow_downward : Icons.arrow_upward,
                  color: rose,
                ),
            ],
          ),
        ),
    ],
  );
}
