import 'dart:async';

import 'package:audio_service/audio_service.dart' show AudioService;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../collection.dart';
import '../player.dart';
import 'filters.dart';
import 'downloads.dart';
import 'loading.dart';
import 'library_tools.dart';
import 'navigation.dart';
import 'now_playing.dart';
import 'pixel_art.dart';
import 'type.dart';
import 'selection.dart';
import 'song_actions.dart';

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.player, this.notificationClicks});
  final Playback player;
  final Stream<bool>? notificationClicks;

  @override
  State<MyHomePage> createState() => _HomeState();
}

class _HomeState extends State<MyHomePage> {
  final library = MusicLibrary();
  Conversion? conversion;
  Playback get player => widget.player;
  late final AppLifecycleListener lifecycle;
  List<Track> songs = [];
  List<Track> all = [];
  Filters filters = const Filters();
  final history = ListeningHistory();
  final search = TextEditingController();
  late final StreamSubscription<ListenEvent> listens;
  late final StreamSubscription<bool> notificationClicks;
  static const _playerRoute = '/now-playing';
  Map<String, Track> byUri = {};
  List<Track> favorites = [];
  List<Track> popular = [];
  List<Track> results = [];
  final playlists = Playlists();
  String? playlist;
  Shelf? shelf;
  PixieTab tab = PixieTab.home;
  SongSort? sort;
  bool descending = false;
  SongGroup? group;
  List<Track> ordered = [];
  Map<String, String>? session;
  bool searching = false;
  bool get browsing =>
      group != null || searching || shelf != null || playlist != null;
  bool initialized = false;
  bool firstLoad = true;
  bool dirty = false;
  String? problem;
  bool busy = false;
  bool returning = false;
  final selectedUri = ValueNotifier<String?>(null);

  void syncSelection() => selectedUri.value = player.track?.uri;

  @override
  void initState() {
    super.initState();
    syncSelection();
    player.addListener(syncSelection);
    notificationClicks =
        (widget.notificationClicks ?? AudioService.notificationClicked).listen((
          clicked,
        ) {
          if (!clicked || !mounted || player.track == null) return;
          // A tap can arrive while Android is bringing the activity back.
          // Resolve the current track and route after the next frame.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || player.track == null) return;
            var expanded = false;
            Navigator.of(context).popUntil((route) {
              expanded = route.settings.name == _playerRoute;
              return expanded || route.isFirst;
            });
            if (!expanded) expandPlayer();
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        });
    listens = player.listens.listen(
      (event) => remember(
        event.song,
        event.qualified ? HistoryAction.qualified : HistoryAction.started,
      ),
    );
    MusicLibrary.channel.setMethodCallHandler((call) async {
      if (call.method != 'changed' || problem != null) return;
      dirty = true;
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await load();
      }
    });
    lifecycle = AppLifecycleListener(
      onPause: player.checkpoint,
      onResume: () {
        if (returning || dirty) {
          returning = false;
          load();
        }
      },
    );
    load();
  }

  Future<void> load({bool request = false, bool rescan = false}) async {
    if (busy) return;
    dirty = false;
    setState(() => busy = true);
    try {
      if (!initialized) {
        filters = await library.preferences();
        await history.restore();
        await playlists.restore();
        session = await MusicLibrary.channel.invokeMapMethod<String, String>(
          'session',
        );
        sort = SongSort.values
            .where((s) => s.name == session?['sort'])
            .firstOrNull;
        descending = session?['descending'] == 'true';
        initialized = true;
      }
      if (!mounted) return;
      final rows = await library.load(request: request, rescan: rescan);
      if (!mounted) return;
      history.clearArtwork();
      final previous = byUri;
      // Track records compare all metadata, and listEquals also checks order.
      // Artwork can change independently, so still invalidate it above.
      final changed = firstLoad || problem != null || !listEquals(all, rows);
      if (changed) {
        all = rows;
        applyFilters();
      }
      if (session != null && songs.isNotEmpty) {
        player.restoreSession(session!, byUri);
        session = null;
      }
      problem = null;
      if (rescan) {
        final added = changed
            ? songs.where((song) => !previous.containsKey(song.uri)).length
            : 0;
        message(
          added == 0
              ? 'No new songs found'
              : 'Found $added new ${added == 1 ? "song" : "songs"}',
        );
      }
    } on PlatformException catch (e) {
      problem = e.code;
    } on MissingPluginException {
      problem = 'platform';
    } finally {
      if (mounted) {
        setState(() {
          firstLoad = false;
          busy = false;
        });
        if (dirty &&
            problem == null &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          load();
        }
      }
    }
  }

  void applyFilters() {
    songs = all.where(filters.allows).toList(growable: false);
    ordered = sortedSongs(songs, sort, descending);
    byUri = {for (final song in songs) song.uri: song};
    refreshShelves();
    player.updateQueue(songs, library: byUri);
  }

  void refreshShelves() {
    favorites = history.shelf(Shelf.favorites, byUri);
    popular = history.shelf(Shelf.popular, byUri);
    updateResults();
  }

  Future<void> viewGroup(GroupBy type) async {
    final selected = await pickGroup(context, type, songs);
    if (mounted && selected != null) browse(selectedGroup: selected);
  }

  void sortSongs(SongSort field, bool reverse) {
    setState(() {
      sort = field;
      descending = reverse;
      ordered = sortedSongs(songs, sort, descending);
      updateResults();
    });
    unawaited(
      saveSession({'sort': field.name, 'descending': reverse.toString()}),
    );
  }

  void updateResults() {
    final current = shelf;
    final source = switch (current) {
      null when group != null =>
        ordered.where((song) => group!.type.group(song) == group).toList(),
      null =>
        playlist != null
            ? playlists.tracks(playlist!, byUri)
            : tab == PixieTab.songs
            ? ordered
            : songs,
      Shelf.popular => popular,
      Shelf.favorites => favorites,
      Shelf.recent => history.shelf(Shelf.recent, byUri),
    };
    final query = search.text.trim().toLowerCase();
    results = query.isEmpty
        ? source
        : source
              .where(
                (s) =>
                    s.title.toLowerCase().contains(query) ||
                    s.artist.toLowerCase().contains(query),
              )
              .toList();
  }

  void browse({
    Shelf? section,
    SongGroup? selectedGroup,
    String? named,
    bool find = false,
    PixieTab? destination,
  }) {
    setState(() {
      if (destination != null) tab = destination;
      search.clear();
      searching = find;
      shelf = section;
      group = selectedGroup;
      playlist = named;
      updateResults();
    });
  }

  Future<void> remember(Track song, HistoryAction action) async {
    try {
      await history.record(song, action);
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save library changes.')),
        );
      }
    }
    if (!mounted) return;
    // Starting a track updates recency, while qualifying changes play counts.
    // Avoid sorting unrelated shelves or repeating a full library search.
    final favoritesChanged =
        action == HistoryAction.favorite ||
        (action == HistoryAction.started && history.liked(song));
    final popularChanged = action == HistoryAction.qualified;
    final resultsChanged = switch (shelf) {
      Shelf.recent => action == HistoryAction.started,
      Shelf.favorites => favoritesChanged,
      Shelf.popular => popularChanged,
      null => false,
    };
    if (!favoritesChanged && !popularChanged && !resultsChanged) return;
    setState(() {
      if (favoritesChanged) favorites = history.shelf(Shelf.favorites, byUri);
      if (popularChanged) popular = history.shelf(Shelf.popular, byUri);
      if (resultsChanged) updateResults();
    });
  }

  void playFrom(List<Track> list, int index) {
    if (player.loading) return;
    player.select(index, queue: list, fixedOrder: !identical(list, songs));
    expandPlayer();
  }

  void expandPlayer() {
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: _playerRoute),
        pageBuilder: (_, _, _) => NowPlaying(
          player,
          history: history,
          onFavorite: (song) => remember(song, HistoryAction.favorite),
          openQueue: () => openQueue(expanded: true),
        ),
        transitionDuration: const Duration(milliseconds: 260),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(animation.drive(CurveTween(curve: Curves.easeOutCubic))),
          child: child,
        ),
      ),
    );
  }

  Future<void> openQueue({bool expanded = false}) async {
    final selected = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      backgroundColor: plum,
      showDragHandle: true,
      builder: (_) => UpNext(player, history),
    );
    if (!expanded && mounted && selected == true && player.track != null) {
      expandPlayer();
    }
  }

  void message(String text, {bool queue = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: queue
              ? SnackBarAction(label: 'View', onPressed: openQueue)
              : null,
        ),
      );
  }

  Future<void> createPlaylist() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => PlaylistPicker(playlists),
    );
    if (!mounted || name == null) return;
    try {
      await playlists.create(name);
      if (!mounted) return;
      setState(updateResults);
      message('Created $name');
    } on PlatformException {
      if (mounted) message('Could not save playlist. Try again.');
    }
  }

  PlaylistOptions playlistMenu(String name) => PlaylistOptions(name, (
    action,
  ) async {
    try {
      if (action == PlaylistAction.cover) {
        final pick = await showModalBottomSheet<bool>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.image_outlined, color: lavender),
                  title: const Text('Choose image'),
                  onTap: () => Navigator.pop(context, true),
                ),
                if (playlists.cover(name) != null)
                  ListTile(
                    leading: const Icon(Icons.close, color: rose),
                    title: const Text('Remove cover'),
                    onTap: () => Navigator.pop(context, false),
                  ),
              ],
            ),
          ),
        );
        if (!mounted || pick == null) return;
        final bytes = pick
            ? await MusicLibrary.channel.invokeMethod<Uint8List>('pickCover')
            : null;
        if (!mounted || (pick && bytes == null)) return;
        await playlists.setCover(name, bytes);
        if (mounted) setState(() {});
      } else if (action == PlaylistAction.rename) {
        final next = await showDialog<String>(
          context: context,
          builder: (_) => PlaylistPicker(playlists, rename: name),
        );
        if (!mounted || next == null || next == name) return;
        await playlists.rename(name, next);
        if (!mounted) return;
        setState(() {
          if (playlist == name) playlist = next;
          updateResults();
        });
        message('Renamed to $next');
      } else {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete playlist?'),
            scrollable: true,
            content: Text(
              'Remove “$name” from your playlists? All songs will stay on this device.',
              style: const TextStyle(height: 1.25),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: rose,
                  foregroundColor: plum,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete playlist'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        await playlists.delete(name);
        if (!mounted) return;
        browse(destination: PixieTab.home);
        message('Playlist deleted');
      }
    } on PlatformException {
      if (mounted) message('Could not save playlist changes.');
    }
  });

  Future<void> reorderPlaylist(int from, int to) async {
    final name = playlist;
    if (name == null ||
        searching ||
        from == to ||
        from >= results.length ||
        to >= results.length) {
      return;
    }
    final saving = playlists.reorder(name, results, from, to);
    setState(updateResults);
    try {
      await saving;
    } on PlatformException {
      if (!mounted) return;
      setState(updateResults);
      message('Could not save song order.');
    }
  }

  Future<void> actionsFor(Track song) async {
    final selectedPlaylist = playlist;
    final action = await showModalBottomSheet<SongAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: plum,
      showDragHandle: true,
      builder: (_) =>
          SongMenu(song, history, inPlaylist: selectedPlaylist != null),
    );
    if (!mounted || action == null) return;
    if (!byUri.containsKey(song.uri)) {
      return message('Song no longer available.');
    }
    try {
      switch (action) {
        case SongAction.queue:
          player.enqueue(song);
          message('Added to queue', queue: true);
        case SongAction.playlist:
          final name = await showDialog<String>(
            context: context,
            builder: (_) => PlaylistPicker(playlists, song: song),
          );
          if (!mounted || name == null) return;
          if (!byUri.containsKey(song.uri)) {
            return message('Song no longer available.');
          }
          await playlists.add(name, song);
          if (!mounted) return;
          setState(updateResults);
          message('Added to $name');
        case SongAction.remove:
          if (selectedPlaylist == null) return;
          await playlists.remove(selectedPlaylist, song);
          if (!mounted) return;
          setState(updateResults);
          message('Removed from $selectedPlaylist');
        case SongAction.delete:
          if (!await confirmDelete(context, song) || !mounted) return;
          final deleted = await MusicLibrary.channel.invokeMethod<bool>(
            'deleteSong',
            song.uri,
          );
          if (!mounted || deleted != true) return;
          history.forget(song.uri);
          final saved = playlists.forget(song.uri);
          setState(() {
            all = all.where((s) => s.uri != song.uri).toList();
            applyFilters();
            if (busy) dirty = true;
          });
          await saved;
          if (mounted) message('Deleted from device');
        case SongAction.info:
          final metadata = SongInfo.load(song);
          await showDialog<void>(
            context: context,
            builder: (_) => SongInfo(song, metadata),
          );
      }
    } on PlatformException {
      if (mounted) {
        message(
          action == SongAction.delete && byUri.containsKey(song.uri)
              ? 'Could not delete this file. Check Android permissions.'
              : 'Could not save playlist changes.',
        );
      }
    }
  }

  Future<void> editFilters() async {
    final value = await showModalBottomSheet<Filters>(
      context: context,
      backgroundColor: plum,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FilterSheet(filters),
    );
    if (value == null || !mounted) return;
    try {
      await library.save(value);
      if (!mounted) return;
      setState(() {
        filters = value;
        applyFilters();
      });
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save filters. Try again.')),
        );
      }
    }
  }

  @override
  void dispose() {
    player.removeListener(syncSelection);
    selectedUri.dispose();
    MusicLibrary.channel.setMethodCallHandler(null);
    history.clearArtwork();
    listens.cancel();
    notificationClicks.cancel();
    search.dispose();
    conversion?.dispose();
    lifecycle.dispose();
    super.dispose();
  }

  Widget playlistCover(String name) {
    final bytes = playlists.cover(name);
    const fallback = PixelIcon('note', color: rose);
    if (bytes == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.memory(
        bytes,
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }

  Widget libraryView() {
    if (tab == PixieTab.downloads) {
      return Downloads(conversion ??= Conversion());
    }
    if (busy && songs.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (problem != null || songs.isEmpty) {
      final access = problem == 'permission' || problem == 'denied';
      final message = switch (problem) {
        'permission' => 'Allow audio access to find music on this device.',
        'denied' =>
          'Audio access is off. Try again or enable it in app settings.',
        'platform' => 'Open Pixie on Android to play local music.',
        null when all.isNotEmpty => 'No songs match your filters.',
        null => 'No songs found. Add a song to your Music folder and refresh.',
        _ => 'Could not read your music. Try scanning again.',
      };
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const PixelIcon('note', size: 48, color: lavender, shadow: true),
              const SizedBox(height: 20),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(height: 1.3),
              ),
              const SizedBox(height: 18),
              if (problem == null && all.isNotEmpty)
                FilledButton(
                  onPressed: editFilters,
                  child: const Text('Edit filters'),
                )
              else if (problem != 'platform')
                FilledButton(
                  onPressed: () => load(request: access, rescan: !access),
                  child: Text(access ? 'Allow access' : 'Refresh'),
                ),
              if (problem == 'denied')
                TextButton(
                  onPressed: () async {
                    returning = true;
                    try {
                      await library.settings();
                    } on PlatformException {
                      returning = false;
                      if (mounted) setState(() => problem = 'denied');
                    }
                  },
                  child: const Text('App settings'),
                ),
            ],
          ),
        ),
      );
    }
    if (tab == PixieTab.home && !browsing) {
      final names = playlists.names.toList(growable: false);
      return ListView.builder(
        key: const PageStorageKey(PixieTab.home),
        padding: const EdgeInsets.only(bottom: 18),
        itemCount: names.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return SelectionHeader(
              onCreate: createPlaylist,
              history: history,
              featured: popular.firstOrNull ?? songs.first,
              hasHistory: popular.isNotEmpty,
              favorites: favorites,
              onOpen: (section) => browse(section: section),
              onPlay: (song) => playFrom(songs, songs.indexOf(song)),
              onFavorite: (song) =>
                  playFrom(favorites, favorites.indexOf(song)),
            );
          }
          final name = names[index - 1];
          return ListTile(
            leading: playlistCover(name),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              playlists.count(name) == 1
                  ? '1 song'
                  : '${playlists.count(name)} songs',
              style: const TextStyle(fontSize: 17, color: lavender),
            ),
            trailing: playlistMenu(name),
            onTap: () => browse(named: name),
          );
        },
      );
    }
    final sortable = playlist != null && !searching && results.length > 1;
    final scaler = MediaQuery.textScalerOf(context);
    // Skip directly to distant rows at standard sizes. Let enlarged text
    // determine its own height rather than clipping it to a fixed extent.
    final fixedHeight =
        scaler.scale(trackTitle.fontSize!) <= 23 &&
        scaler.scale(trackArtist.fontSize!) <= 20;
    final showDuration =
        !sortable &&
        MediaQuery.sizeOf(context).width >= 360 &&
        scaler.scale(17) <= 20;
    const rowHeight = 54.0;
    Widget buildRow(BuildContext context, int index) {
      final song = results[index];
      final liked = history.liked(song);
      final selected = song.uri == player.track?.uri;
      return Material(
        key: ValueKey(song.uri),
        color: selected ? const Color(0x5528094d) : Colors.transparent,
        child: InkWell(
          onTap: () => playFrom(results, index),
          child: Padding(
            padding: EdgeInsets.fromLTRB(sortable ? 2 : 14, 1, 4, 1),
            child: Row(
              children: [
                if (sortable) SongDragHandle(index),
                Expanded(
                  child: TrackLabel(
                    history,
                    song,
                    size: 40,
                    selected: selected,
                    preserveTitleEnd: true,
                  ),
                ),
                if (showDuration && song.duration > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      stamp(song.duration),
                      style: const TextStyle(fontSize: 17, color: lavender),
                    ),
                  ),
                IconButton(
                  tooltip: liked ? 'Remove from favorites' : 'Add to favorites',
                  onPressed: () => remember(song, HistoryAction.favorite),
                  icon: PixelIcon(
                    liked ? 'heart' : 'empty',
                    size: 18,
                    color: liked ? rose : lavender,
                  ),
                ),
                IconButton(
                  tooltip: 'Song options',
                  onPressed: () => actionsFor(song),
                  icon: Image.asset(
                    'assets/icons/song_more.png',
                    width: 20,
                    height: 20,
                    filterQuality: FilterQuality.none,
                    excludeFromSemantics: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return CustomScrollView(
      key: PageStorageKey((
        tab,
        searching,
        shelf,
        playlist,
        group,
        sort,
        descending,
      )),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!browsing) const SectionTitle('All songs', 'bars'),
                      const SizedBox(height: 4),
                      Text(
                        playlist != null
                            ? (results.length == 1
                                  ? '1 song'
                                  : '${results.length} songs')
                            : all.length == 1
                            ? (results.isEmpty ? '0 tracks' : '1 track')
                            : '${results.length} of ${all.length} tracks',
                        style: const TextStyle(fontSize: 17, color: lavender),
                      ),
                      if (sortable)
                        const Text(
                          'Drag to reorder',
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.2,
                            color: lavender,
                          ),
                        ),
                    ],
                  ),
                ),
                if (playlist != null && !searching) playlistMenu(playlist!),
                IconButton(
                  tooltip: 'Library filters',
                  onPressed: editFilters,
                  icon: const Icon(Icons.tune),
                ),
                IconButton(
                  tooltip: 'Refresh library',
                  onPressed: busy ? null : () => load(rescan: true),
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: lavender,
                          ),
                        )
                      : const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
        ),
        if (results.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  searching
                      ? 'No matching songs'
                      : group != null
                      ? 'No matching songs'
                      : playlist != null
                      ? 'No songs here yet. In All Songs, open a song’s menu and choose Add to Playlist.'
                      : shelf == Shelf.favorites
                      ? 'Tap a heart to save a song here.'
                      : 'Play a song to start this playlist.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.3),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 14),
          sliver: sortable
              ? SliverReorderableList(
                  itemBuilder: buildRow,
                  itemCount: results.length,
                  onReorderItem: reorderPlaylist,
                  itemExtent: fixedHeight ? rowHeight : null,
                )
              : fixedHeight
              ? SliverFixedExtentList.builder(
                  itemExtent: rowHeight,
                  itemCount: results.length,
                  itemBuilder: buildRow,
                )
              : SliverList.builder(
                  itemCount: results.length,
                  itemBuilder: buildRow,
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      firstLoad ? const LoadingScreen() : libraryScaffold();

  Widget libraryScaffold() => PopScope(
    canPop: !browsing && tab == PixieTab.home,
    onPopInvokedWithResult: (popped, _) {
      if (popped) return;
      if (browsing) {
        browse(
          section: searching ? shelf : null,
          named: searching ? playlist : null,
          selectedGroup: searching ? group : null,
        );
      } else {
        browse(destination: PixieTab.home);
      }
    },
    child: DecoratedBox(
      decoration: const BoxDecoration(gradient: sky),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            bottomNavigationBar: PixieNavigation(
              current: tab,
              onSelect: (destination) => browse(destination: destination),
            ),
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              toolbarHeight: 72,
              titleSpacing: 6,
              leadingWidth: 66,
              leading: browsing
                  ? IconButton(
                      tooltip: 'Back to library',
                      onPressed: () => browse(
                        section: searching ? shelf : null,
                        named: searching ? playlist : null,
                        selectedGroup: searching ? group : null,
                      ),
                      icon: const Icon(Icons.arrow_back),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 0, 14),
                      child: Image.asset(
                        'assets/branding/pixie.png',
                        filterQuality: FilterQuality.none,
                        excludeFromSemantics: true,
                      ),
                    ),
              title: searching
                  ? TextField(
                      controller: search,
                      autofocus: true,
                      style: trackTitle,
                      onChanged: (_) => setState(updateResults),
                      decoration: const InputDecoration(
                        hintText: 'Song or artist',
                        hintStyle: TextStyle(color: lavender),
                        border: InputBorder.none,
                      ),
                    )
                  : browsing
                  ? Text(
                      playlist ?? group?.name ?? shelf?.label ?? 'Pixie',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: heading,
                    )
                  : const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Pixie', style: heading),
                    ),
              actions: [
                if (!searching &&
                    tab == PixieTab.songs &&
                    songs.isNotEmpty &&
                    problem == null)
                  LibraryMenu(sort, descending, sortSongs, viewGroup),
                if (!searching && tab != PixieTab.downloads && songs.isNotEmpty)
                  ListenableBuilder(
                    listenable: player,
                    builder: (context, _) => IconButton(
                      tooltip: 'Queue',
                      onPressed: openQueue,
                      icon: Badge.count(
                        count: player.pendingCount,
                        isLabelVisible: player.pendingCount > 0,
                        backgroundColor: rose,
                        textColor: plum,
                        child: const Icon(Icons.queue_music, color: lavender),
                      ),
                    ),
                  ),
                if (searching)
                  IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      search.clear();
                      setState(updateResults);
                    },
                  )
                else if (tab != PixieTab.downloads &&
                    songs.isNotEmpty &&
                    problem == null)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: IconButton.filled(
                      tooltip: 'Search',
                      style: IconButton.styleFrom(backgroundColor: lavender),
                      onPressed: () => browse(
                        section: shelf,
                        named: playlist,
                        selectedGroup: group,
                        find: true,
                      ),
                      icon: const PixelIcon(
                        'search',
                        color: Color(0xff401aaf),
                        size: 20,
                      ),
                    ),
                  ),
              ],
            ),
            body: SafeArea(
              bottom: false,
              child: ListenableBuilder(
                listenable: player,
                // Queue edits, timer changes and loading state only affect
                // the controls. Rebuild rows when the highlighted URI changes.
                child: NotificationListener<ScrollNotification>(
                  onNotification: (event) {
                    conversion?.onScroll(event);
                    return false;
                  },
                  child: ValueListenableBuilder<String?>(
                    valueListenable: selectedUri,
                    builder: (context, _, _) => libraryView(),
                  ),
                ),
                builder: (context, library) => LayoutBuilder(
                  builder: (context, box) => Column(
                    children: [
                      Expanded(child: library!),
                      if (player.track != null &&
                          !((searching || tab == PixieTab.downloads) &&
                              MediaQuery.viewInsetsOf(context).bottom > 0))
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: box.maxHeight * .45,
                          ),
                          child: SingleChildScrollView(
                            child: Controls(player, history, expandPlayer),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class Controls extends StatelessWidget {
  const Controls(this.player, this.history, this.expand, {super.key});
  final Playback player;
  final ListeningHistory history;
  final VoidCallback expand;

  @override
  Widget build(BuildContext context) {
    final audio = player.audio;
    final song = player.track!;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 355;
    // Reserve space for artwork, the expand icon and three 48dp buttons.
    final labelWidth = width - 20 - (compact ? 36 : 44) - 10 - 20 - 3 * 48;
    final stackControls =
        labelWidth <
        MediaQuery.textScalerOf(context).scale(trackTitle.fontSize!) * 5.5;
    return Material(
      color: const Color(0xff26084a),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xffa16af6), width: 2)),
          gradient: LinearGradient(
            colors: [Color(0xff451278), Color(0xff26084a)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 8, 1),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flex(
                direction: stackControls ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    flex: stackControls ? 0 : 1,
                    child: Semantics(
                      button: true,
                      tooltip: 'Open Now Playing',
                      child: InkWell(
                        onTap: expand,
                        child: Row(
                          children: [
                            Expanded(
                              child: TrackLabel(
                                history,
                                song,
                                size: compact ? 36 : 44,
                              ),
                            ),
                            const Icon(
                              Icons.keyboard_arrow_up,
                              color: lavender,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    mainAxisSize: stackControls
                        ? MainAxisSize.max
                        : MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Previous',
                        padding: EdgeInsets.zero,
                        onPressed: player.hasPrevious && !player.loading
                            ? player.previous
                            : null,
                        icon: Transform.flip(
                          flipX: true,
                          child: PixelIcon(
                            'next',
                            size: 21,
                            color: player.hasPrevious
                                ? lavender
                                : const Color(0xff967aae),
                          ),
                        ),
                      ),
                      if (player.loading)
                        const SizedBox.square(
                          dimension: 48,
                          child: Center(
                            child: SizedBox.square(
                              dimension: 24,
                              child: CircularProgressIndicator(
                                color: rose,
                                strokeWidth: 3,
                              ),
                            ),
                          ),
                        )
                      else if (player.failed)
                        TextButton(
                          onPressed: player.toggle,
                          child: const Text('Retry'),
                        )
                      else
                        StreamBuilder<PlayerState>(
                          stream: audio.playerStateStream,
                          initialData: audio.playerState,
                          builder: (context, snapshot) {
                            final state = snapshot.requireData;
                            final playing =
                                state.playing &&
                                state.processingState !=
                                    ProcessingState.completed;
                            return IconButton(
                              tooltip: playing ? 'Pause' : 'Play',
                              onPressed: player.toggle,
                              padding: EdgeInsets.zero,
                              icon: PixelIcon(
                                playing ? 'pause' : 'play',
                                color: rose,
                                size: 36,
                              ),
                            );
                          },
                        ),
                      IconButton(
                        tooltip: 'Next',
                        padding: EdgeInsets.zero,
                        onPressed: player.hasNext && !player.loading
                            ? player.next
                            : null,
                        icon: PixelIcon(
                          'next',
                          size: 21,
                          color: player.hasNext
                              ? lavender
                              : const Color(0xff967aae),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (player.failed)
                const Text(
                  'Cannot play this file. Retry or choose another song.',
                )
              else if (!player.loading)
                StreamBuilder<Duration?>(
                  stream: audio.durationStream,
                  initialData: audio.duration,
                  builder: (context, snapshot) => Progress(
                    player,
                    snapshot.data ?? Duration(milliseconds: song.duration),
                    key: ValueKey(song.uri),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
