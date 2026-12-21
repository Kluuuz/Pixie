import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../player.dart';

const mint = Color(0xff86ffcd);

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, this.audio});
  final AudioPlayer? audio;

  @override
  State<MyHomePage> createState() => _HomeState();
}

class _HomeState extends State<MyHomePage> {
  final library = MusicLibrary();
  late final player = Playback(widget.audio ?? AudioPlayer());
  late final AppLifecycleListener lifecycle;
  List<Track> songs = [];
  String? problem;
  bool busy = false;
  bool returning = false;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onResume: () {
        if (returning) {
          returning = false;
          load();
        }
      },
    );
    load();
  }

  Future<void> load({bool request = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      songs = await library.load(request: request);
      problem = null;
    } on PlatformException catch (e) {
      problem = e.code;
    } on MissingPluginException {
      problem = 'platform';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    lifecycle.dispose();
    player.dispose();
    super.dispose();
  }

  Widget libraryView() {
    if (busy) return const Center(child: CircularProgressIndicator());
    if (problem != null || songs.isEmpty) {
      final access = problem == 'permission' || problem == 'denied';
      final message = switch (problem) {
        'permission' => 'Allow audio access to find music on this device.',
        'denied' =>
          'Audio access is off. Try again or enable it in app settings.',
        'platform' => 'Open Pixie on Android to play local music.',
        null => 'No songs found. Add a song to your Music folder and refresh.',
        _ => 'Could not read your music. Try scanning again.',
      };
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.library_music, size: 52, color: mint),
              const SizedBox(height: 20),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(height: 1.6),
              ),
              const SizedBox(height: 18),
              if (problem != 'platform')
                FilledButton(
                  onPressed: () => load(request: access),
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
    return ListView.builder(
      itemCount: songs.length,
      itemBuilder: (context, index) {
        final song = songs[index];
        final selected = song == player.track;
        return ListTile(
          selected: selected,
          selectedColor: mint,
          selectedTileColor: const Color(0xff382955),
          leading: Icon(selected ? Icons.graphic_eq : Icons.music_note),
          title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            song.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'sans-serif'),
          ),
          onTap: player.loading ? null : () => player.select(song),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: const Color(0xff603ab1),
      leading: const Icon(Icons.audiotrack, color: mint),
      title: const Text('Pixie'),
      actions: [
        if (songs.isNotEmpty && problem == null)
          IconButton(
            tooltip: 'Refresh library',
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
          ),
      ],
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: player,
        builder: (context, _) => Column(
          children: [
            Expanded(child: libraryView()),
            if (player.track != null)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .45,
                ),
                child: SingleChildScrollView(child: Controls(player)),
              ),
          ],
        ),
      ),
    ),
  );
}

class Controls extends StatelessWidget {
  const Controls(this.player, {super.key});
  final Playback player;

  @override
  Widget build(BuildContext context) {
    final audio = player.audio;
    return ColoredBox(
      color: const Color(0xff33244f),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    player.track!.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: mint),
                  ),
                ),
                if (player.loading)
                  const CircularProgressIndicator()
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
                          state.processingState != ProcessingState.completed;
                      return IconButton.filled(
                        tooltip: playing ? 'Pause' : 'Play',
                        onPressed: player.toggle,
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                      );
                    },
                  ),
              ],
            ),
            if (player.failed)
              const Text('Cannot play this file. Retry or choose another song.')
            else if (!player.loading)
              StreamBuilder<Duration?>(
                stream: audio.durationStream,
                initialData: audio.duration,
                builder: (context, snapshot) {
                  final length = snapshot.data ?? Duration.zero;
                  return Progress(player, length);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class Progress extends StatefulWidget {
  const Progress(this.player, this.length, {super.key});
  final Playback player;
  final Duration length;
  @override
  State<Progress> createState() => _ProgressState();
}

class _ProgressState extends State<Progress> {
  double? dragging;
  String stamp(int ms) =>
      '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => StreamBuilder<Duration>(
    stream: widget.player.audio.positionStream,
    builder: (context, snapshot) {
      final end = widget.length.inMilliseconds;
      final value =
          dragging ??
          (snapshot.data?.inMilliseconds ?? 0).clamp(0, end).toDouble();
      return Row(
        children: [
          Text(stamp(value.round())),
          Expanded(
            child: Slider(
              activeColor: mint,
              value: value,
              max: end.toDouble(),
              onChanged: end == 0 ? null : (v) => setState(() => dragging = v),
              onChangeEnd: (v) {
                widget.player.seek(Duration(milliseconds: v.round()));
                setState(() => dragging = null);
              },
            ),
          ),
          Text(stamp(end)),
        ],
      );
    },
  );
}
