import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'player.dart';

Object? _readJson(String raw) {
  try {
    return jsonDecode(raw);
  } on FormatException {
    return null;
  }
}

enum Shelf {
  favorites('Favorites'),
  recent('Recently played'),
  popular('Most played');

  const Shelf(this.label);
  final String label;
}

enum HistoryAction { favorite, started, qualified }

class Playlists {
  final _images = <String, String>{};
  final _decoded = <String, Uint8List>{};
  Uint8List? cover(String name) {
    final encoded = _images[name];
    if (encoded == null) return null;
    try {
      return _decoded.putIfAbsent(name, () => base64Decode(encoded));
    } on FormatException {
      return null;
    }
  }

  Future<void> setCover(String name, Uint8List? bytes) async {
    if (!_lists.containsKey(name)) return;
    final previous = _images.remove(name);
    _decoded.remove(name);
    if (bytes != null) _images[name] = base64Encode(bytes);
    try {
      await _save();
    } catch (_) {
      _decoded.remove(name);
      if (previous == null) {
        _images.remove(name);
      } else {
        _images[name] = previous;
      }
      rethrow;
    }
  }

  var _lists = <String, Set<String>>{};
  Iterable<String> get names => _lists.keys;
  int count(String name) => _lists[name]?.length ?? 0;
  bool contains(String name, Track song) =>
      _lists[name]?.contains(song.uri) ?? false;
  List<Track> tracks(String name, Map<String, Track> library) => [
    for (final uri in _lists[name] ?? const <String>{}) ?library[uri],
  ];

  Future<void> restore() async {
    final raw = await MusicLibrary.channel.invokeMethod<String>('playlists');
    if (raw == null) return;
    final data = _readJson(raw);
    if (data is! Map<String, dynamic>) return;
    for (final item in data.entries) {
      if (item.value case {'cover': String image, 'tracks': List uris}) {
        _images[item.key] = image;
        _lists[item.key] = uris.whereType<String>().toSet();
      } else if (item.value case List uris) {
        _lists[item.key] = uris.whereType<String>().toSet();
      }
    }
  }

  Future<void> _save() => MusicLibrary.channel.invokeMethod<void>(
    'savePlaylists',
    jsonEncode({
      for (final item in _lists.entries)
        item.key: _images.containsKey(item.key)
            ? {'cover': _images[item.key], 'tracks': item.value.toList()}
            : item.value.toList(),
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

  Future<void> _replace(Map<String, Set<String>> next) async {
    final original = _lists;
    _lists = next;
    try {
      await _save();
    } catch (_) {
      _lists = original;
      rethrow;
    }
  }

  Future<void> rename(String name, String replacement) async {
    if (name == replacement || !_lists.containsKey(name)) return;
    if (_lists.containsKey(replacement)) {
      throw ArgumentError('Playlist already exists');
    }
    final image = _images[name];
    if (image != null) _images[replacement] = image;
    try {
      await _replace({
        for (final item in _lists.entries)
          (item.key == name ? replacement : item.key): item.value,
      });
      _images.remove(name);
      _decoded.remove(name);
    } catch (_) {
      _images.remove(replacement);
      _decoded.remove(replacement);
      rethrow;
    }
  }

  Future<void> delete(String name) async {
    await _replace({..._lists}..remove(name));
    _images.remove(name);
    _decoded.remove(name);
  }

  Future<void> reorder(
    String name,
    List<Track> visible,
    int from,
    int to,
  ) async {
    final original = _lists[name];
    if (original == null || from == to) return;
    final order = visible.map((song) => song.uri).toList();
    final shown = order.toSet();
    if (!original.containsAll(shown)) return;
    order.insert(to, order.removeAt(from));
    // Keep hidden or temporarily unavailable tracks in their saved slots.
    var index = 0;
    final reordered = <String>{
      for (final uri in original) shown.contains(uri) ? order[index++] : uri,
    };
    await _replace({..._lists, name: reordered});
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
  final _waiting = <String, Completer<Uint8List?>>{};
  int _inFlight = 0;

  Future<void> restore() async {
    final data = await MusicLibrary.channel.invokeMapMethod<String, String>(
      'collection',
    );
    for (final item in (data ?? <String, String>{}).entries) {
      final entry = _readJson(item.value);
      if (entry case [bool favorite, int plays, int last, ...]) {
        _entries[item.key] = (
          favorite: favorite,
          plays: plays,
          last: last,
          qualifiedAt: entry.length > 3 && entry[3] is int
              ? entry[3] as int
              : last,
        );
      }
    }
  }

  bool liked(Track track) => _entries[track.uri]?.favorite ?? false;
  void forget(String uri) {
    _entries.remove(uri);
    _covers.remove(uri);
    _waiting.remove(uri)?.complete(null);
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
    if (cached != null) return _covers[uri] = cached;
    if (_covers.length >= 80) {
      final oldest = _covers.keys.first;
      _covers.remove(oldest);
      _waiting.remove(oldest)?.complete(null);
    }
    final request = Completer<Uint8List?>();
    _covers[uri] = request.future;
    _waiting[uri] = request;
    _pumpArtwork();
    return request.future;
  }

  // Android reads one thumbnail at a time. Keep one more ready and discard
  // evicted requests before they can build up in the native executor.
  void _pumpArtwork() {
    if (_inFlight >= 2 || _waiting.isEmpty) return;
    final uri = _waiting.keys.first;
    final request = _waiting.remove(uri)!;
    _inFlight++;
    unawaited(_loadArtwork(uri, request));
  }

  Future<void> _loadArtwork(String uri, Completer<Uint8List?> request) async {
    try {
      request.complete(
        await MusicLibrary.channel.invokeMethod<Uint8List>('artwork', uri),
      );
    } on PlatformException {
      request.complete(null);
    } on MissingPluginException {
      request.complete(null);
    } finally {
      _inFlight--;
      _pumpArtwork();
    }
  }

  void clearArtwork() {
    _covers.clear();
    for (final request in _waiting.values) {
      request.complete(null);
    }
    _waiting.clear();
  }
}
