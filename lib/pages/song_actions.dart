import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../collection.dart';
import '../player.dart';
import 'pixel_art.dart';
import 'selection.dart';

enum SongAction {
  queue('Add to Queue', Icons.queue_music),
  playlist('Add to Playlist', Icons.playlist_add),
  remove('Remove from Playlist', Icons.playlist_remove),
  delete('Delete', Icons.delete_outline),
  info('Song Info', Icons.info_outline);

  const SongAction(this.label, this.icon);
  final String label;
  final IconData icon;
}

class SongMenu extends StatelessWidget {
  const SongMenu(
    this.song,
    this.history, {
    required this.inPlaylist,
    super.key,
  });
  final bool inPlaylist;
  final Track song;
  final ListeningHistory history;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: TrackLabel(history, song),
          ),
          const Divider(color: Color(0xff69418c)),
          for (final action in SongAction.values)
            if (action != SongAction.remove || inPlaylist)
              ListTile(
                leading: Icon(
                  action.icon,
                  color: action == SongAction.delete ? rose : lavender,
                ),
                title: Text(
                  action.label,
                  style: TextStyle(
                    color: action == SongAction.delete ? rose : Colors.white,
                  ),
                ),
                onTap: () => Navigator.pop(context, action),
              ),
        ],
      ),
    ),
  );
}

class PlaylistPicker extends StatefulWidget {
  const PlaylistPicker(this.lists, {this.song, super.key});
  final Playlists lists;
  final Track? song;
  @override
  State<PlaylistPicker> createState() => _PlaylistPickerState();
}

class _PlaylistPickerState extends State<PlaylistPicker> {
  String name = '';
  String? error;

  void create() {
    if (name.isEmpty ||
        widget.lists.names.any((n) => n.toLowerCase() == name.toLowerCase())) {
      setState(
        () => error = name.isEmpty ? 'Enter a name' : 'Playlist already exists',
      );
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: plum,
    title: Text(widget.song == null ? 'Create playlist' : 'Add to Playlist'),
    scrollable: true,
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            autofocus: widget.song == null,
            maxLength: 48,
            decoration: InputDecoration(
              labelText: 'New playlist name',
              errorText: error,
            ),
            onChanged: (value) {
              name = value.trim();
              if (error != null) setState(() => error = null);
            },
            onSubmitted: (_) => create(),
          ),
          if (widget.song case final song?)
            for (final list in widget.lists.names)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(list, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: widget.lists.contains(list, song)
                    ? const Icon(Icons.check, color: rose)
                    : const Icon(Icons.add, color: lavender),
                enabled: !widget.lists.contains(list, song),
                onTap: () => Navigator.pop(context, list),
              ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: create,
        child: Text(widget.song == null ? 'Create' : 'Create & add'),
      ),
    ],
  );
}

Future<bool> confirmDelete(BuildContext context, Track song) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: plum,
        title: const Text('Delete from device?'),
        content: SingleChildScrollView(
          child: Text(
            '“${song.title}” by ${song.artist} will be permanently deleted from this device and removed from your playlists.',
            style: const TextStyle(height: 1.55),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: rose,
              foregroundColor: plum,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete file'),
          ),
        ],
      ),
    ) ??
    false;

class SongInfo extends StatelessWidget {
  const SongInfo(this.song, this.metadata, {super.key});
  final Track song;
  final Future<Map<String, String?>> metadata;

  static Future<Map<String, String?>> load(Track song) async {
    try {
      return await MusicLibrary.channel.invokeMapMethod<String, String?>(
            'songInfo',
            song.uri,
          ) ??
          {};
    } on PlatformException {
      return {};
    }
  }

  String _known(String? value) {
    final text = value?.trim() ?? '';
    return {
          '',
          '<unknown>',
          'unknown artist',
          'unknown album',
          'untitled',
          'unknown',
        }.contains(text.toLowerCase())
        ? 'Unknown'
        : text;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: plum,
    title: const Text('Song Info'),
    scrollable: true,
    content: FutureBuilder(
      future: metadata,
      builder: (context, snapshot) {
        final data = snapshot.data ?? {};
        final ms = int.tryParse(data['duration'] ?? '') ?? song.duration;
        final bytes = int.tryParse(data['_size'] ?? '') ?? 0;
        final year = int.tryParse(data['year'] ?? '') ?? 0;
        final fields = {
          'Title': _known(
            data.containsKey('title') ? data['title'] : song.title,
          ),
          'Artist': _known(data['artist'] ?? song.artist),
          'Album': _known(data['album']),
          'Year': year > 0 ? '$year' : 'Unknown',
          'Duration': ms > 0
              ? '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, "0")}'
              : 'Unknown',
          'File name': _known(data['_display_name']),
          'Format': _known(data['mime_type']),
          'File size': bytes > 0
              ? '${(bytes / 1048576).toStringAsFixed(2)} MB'
              : 'Unknown',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(),
            for (final entry in fields.entries) ...[
              Text(
                entry.key,
                style: const TextStyle(color: lavender, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                entry.value,
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
              const SizedBox(height: 14),
            ],
          ],
        );
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class UpNext extends StatelessWidget {
  const UpNext(this.player, this.history, {super.key});
  final Playback player;
  final ListeningHistory history;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListenableBuilder(
      listenable: player,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('Up next'),
            trailing: player.pendingCount == 0
                ? null
                : TextButton(
                    onPressed: player.clearPending,
                    child: const Text('Clear'),
                  ),
          ),
          if (player.pendingCount == 0)
            const Padding(
              padding: EdgeInsets.all(22),
              child: Text(
                'Use Add to Queue to choose what plays next.',
                style: TextStyle(height: 1.5),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: player.pendingCount,
                itemBuilder: (context, i) {
                  final song = player.pendingAt(i);
                  return ListTile(
                    title: TrackLabel(history, song, size: 42),
                    onTap: player.loading
                        ? null
                        : () {
                            player.playPending(i);
                            Navigator.pop(context, true);
                          },
                    trailing: IconButton(
                      tooltip: 'Remove from queue',
                      onPressed: () => player.removePending(i),
                      icon: const Icon(Icons.close),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
    ),
  );
}
