import 'dart:convert';

import 'package:flutter/services.dart';

import 'player.dart';

enum Shelf {
  favorites('Favorites'),
  recent('Recently played'),
  popular('Most played');

  const Shelf(this.label);
  final String label;
}

enum HistoryAction { favorite, started, qualified }

class Playlists {
  final _lists = <String, Set<String>>{};
  Iterable<String> get names => _lists.keys;
  bool contains(String name, Track song) =>
      _lists[name]?.contains(song.uri) ?? false;
  List<Track> tracks(String name, Map<String, Track> library) => [
    for (final uri in _lists[name] ?? const <String>{}) ?library[uri],
  ];

  Future<void> restore() async {
    final raw = await MusicLibrary.channel.invokeMethod<String>('playlists');
    if (raw == null) return;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    for (final item in data.entries) {
      _lists[item.key] = Set<String>.from(item.value);
    }
  }

  Future<void> _save() => MusicLibrary.channel.invokeMethod<void>(
    'savePlaylists',
    jsonEncode({
      for (final item in _lists.entries) item.key: item.value.toList(),
    }),
  );

  Future<void> create(String name) async {
    if (_lists.containsKey(name)) return;
    _lists[name] = <String>{};
    try {
      await _save();
    } catch (_) {
      _lists.remove(name);
      rethrow;
    }
  }

  Future<void> add(String name, Track song) async {
    final existed = _lists.containsKey(name);
    final items = _lists.putIfAbsent(name, () => <String>{});
    if (!items.add(song.uri)) return;
    try {
      await _save();
    } catch (_) {
      items.remove(song.uri);
      if (!existed) _lists.remove(name);
      rethrow;
    }
  }

  Future<void> remove(String name, Track song) async {
    final original = _lists[name];
    if (original == null || !original.contains(song.uri)) return;
    _lists[name] = {...original}..remove(song.uri);
    try {
      await _save();
    } catch (_) {
      _lists[name] = original;
      rethrow;
    }
  }

  Future<void> forget(String uri) async {
    var changed = false;
    for (final list in _lists.values) {
      if (list.remove(uri)) changed = true;
    }
    if (changed) await _save();
  }
}

class ListeningHistory {
  final _entries =
      <String, ({bool favorite, int plays, int last, int qualifiedAt})>{};
  final _covers = <String, Future<Uint8List?>>{};

  Future<void> restore() async {
    final data = await MusicLibrary.channel.invokeMapMethod<String, String>(
      'collection',
    );
    for (final item in (data ?? <String, String>{}).entries) {
      final entry = jsonDecode(item.value);
      _entries[item.key] = (
        favorite: entry[0] as bool,
        plays: entry[1] as int,
        last: entry[2] as int,
        // Earlier versions kept just one timestamp for both lists.
        qualifiedAt: (entry.length > 3 ? entry[3] : entry[2]) as int,
      );
    }
  }

  bool liked(Track track) => _entries[track.uri]?.favorite ?? false;
  void forget(String uri) {
    _entries.remove(uri);
    _covers.remove(uri);
  }

  Future<void> record(Track song, HistoryAction action) async {
    final old =
        _entries[song.uri] ??
        (favorite: false, plays: 0, last: 0, qualifiedAt: 0);
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = (
      favorite: action == HistoryAction.favorite ? !old.favorite : old.favorite,
      plays: old.plays + (action == HistoryAction.qualified ? 1 : 0),
      last: action == HistoryAction.started ? now : old.last,
      qualifiedAt: action == HistoryAction.qualified ? now : old.qualifiedAt,
    );
    _entries[song.uri] = entry;
    await MusicLibrary.channel.invokeMethod<void>('saveEntry', {
      'uri': song.uri,
      'entry': jsonEncode([
        entry.favorite,
        entry.plays,
        entry.last,
        entry.qualifiedAt,
      ]),
    });
  }

  List<Track> shelf(Shelf shelf, Map<String, Track> library) {
    final list = <Track>[];
    for (final item in _entries.entries) {
      final song = library[item.key];
      if (song == null) continue;
      if (switch (shelf) {
        Shelf.favorites => item.value.favorite,
        Shelf.recent => item.value.last > 0,
        Shelf.popular => item.value.plays > 0,
      }) {
        list.add(song);
      }
    }
    list.sort((a, b) {
      final x = _entries[a.uri]!;
      final y = _entries[b.uri]!;
      if (shelf == Shelf.popular) {
        if (x.plays != y.plays) return y.plays.compareTo(x.plays);
        return y.qualifiedAt.compareTo(x.qualifiedAt);
      }
      return y.last.compareTo(x.last);
    });
    return list;
  }

  // Store small, encoded thumbnails and misses. Only mounted rows ask for one.
  Future<Uint8List?> artwork(String uri) {
    final cached = _covers.remove(uri);
    if (_covers.length >= 80) _covers.remove(_covers.keys.first);
    return _covers[uri] =
        cached ?? MusicLibrary.channel.invokeMethod<Uint8List>('artwork', uri);
  }

  void clearArtwork() => _covers.clear();
}
