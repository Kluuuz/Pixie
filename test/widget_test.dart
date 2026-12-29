import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:prototype/collection.dart';
import 'package:prototype/media_handler.dart';
import 'package:prototype/main.dart' show MyApp;
import 'package:prototype/pages/downloads.dart';
import 'package:prototype/pages/loading.dart';
import 'package:prototype/pages/home.dart';
import 'package:prototype/pages/selection.dart';
import 'package:prototype/pages/type.dart';
import 'package:prototype/player.dart';

class TestAudio extends Fake implements AudioPlayer {
  bool broken = false;
  @override
  bool playing = false;
  Duration? sought;
  Uri? source;
  final states = StreamController<PlayerState>.broadcast();
  @override
  ProcessingState processingState = ProcessingState.ready;
  @override
  PlayerState get playerState => PlayerState(playing, processingState);
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Stream<PlayerException> get errorStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<PositionDiscontinuity> get positionDiscontinuityStream =>
      const Stream.empty();
  @override
  Duration get position => sought ?? Duration.zero;
  @override
  Duration get bufferedPosition => duration;
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Duration duration = const Duration(minutes: 3);
  @override
  Future<Duration?> setAudioSource(
    AudioSource audioSource, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    if (broken) throw StateError('unreadable');
    source = (audioSource as UriAudioSource).uri;
    if (initialPosition != null) sought = initialPosition;
    return duration;
  }

  @override
  Future<void> stop() async {
    playing = false;
    source = null;
  }

  @override
  Future<void> play() async {
    playing = true;
    states.add(playerState);
  }

  @override
  Future<void> pause() async {
    playing = false;
    states.add(playerState);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    sought = position;
    processingState = ProcessingState.ready;
  }

  @override
  Future<void> dispose() async {
    await states.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Use actual glyph widths when testing middle truncation and large text.
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in [displayFont, readingFont, 'MaterialIcons']) {
      final font = FontLoader(family);
      final entry = manifest.firstWhere((e) => e['family'] == family);
      font.addFont(rootBundle.load(entry['fonts'].first['asset'] as String));
      await font.load();
    }
  });
  const songs = [
    {
      'title': 'Sunset',
      'artist': 'Pixie Band',
      'uri': 'content://media/external/audio/media/42',
    },
  ];
  late TestAudio audio;
  String? preferences;
  String? playlists;
  final entries = <String, String>{};
  setUp(() {
    preferences = null;
    playlists = null;
    entries.clear();
  });

  group('Android media session', () {
    late PixieMediaHandler handler;
    late Playback player;
    const tracks = [
      (
        uri: 'content://audio/1',
        title: 'One',
        artist: 'Band',
        kind: 'music',
        album: 'Unknown album',
        albumId: 0,
        folder: 'Unknown folder',
        added: 0,
        duration: 180000,
      ),
      (
        uri: 'content://audio/2',
        title: 'Two',
        artist: 'Band',
        kind: 'music',
        album: 'Unknown album',
        albumId: 0,
        folder: 'Unknown folder',
        added: 0,
        duration: 180000,
      ),
    ];
    setUp(() {
      audio = TestAudio();
      player = Playback(audio)..updateQueue(tracks);
      handler = PixieMediaHandler(player);
    });
    tearDown(() => handler.dispose());

    test(
      'selecting another song while shuffled loads the displayed track',
      () async {
        await player.select(0);
        player.toggleShuffle();
        await player.select(1, queue: tracks);
        expect(player.track, tracks.last);
        expect(audio.source.toString(), tracks.last.uri);
        player.updateQueue(tracks);
        player.toggleShuffle();
        expect(player.track, tracks.last);
        expect(player.hasPrevious, isTrue);
      },
    );

    test(
      'repeat wraps, repeats one on completion and respects manual skips',
      () async {
        await player.select(1);
        player.cycleRepeat();
        await handler.skipToNext();
        expect(player.track, tracks.first);
        player.cycleRepeat();
        audio.states.add(PlayerState(true, ProcessingState.completed));
        await Future<void>.delayed(Duration.zero);
        expect(player.track, tracks.first);
        await handler.skipToNext();
        expect(player.track, tracks.last);
        player.cycleRepeat();
        expect(player.hasNext, isFalse);
      },
    );

    test('a late completion cannot restart playback after a pause', () async {
      await player.select(0);
      await player.pause();
      audio.states.add(PlayerState(true, ProcessingState.completed));
      await Future<void>.delayed(Duration.zero);
      expect(player.track, tracks.first);
      expect(audio.playing, isFalse);
    });

    test(
      'manual queue takes priority and resumes the remaining list',
      () async {
        final third = (
          uri: 'content://audio/3',
          title: 'Three',
          artist: 'Band',
          kind: 'music',
          album: 'Unknown album',
          albumId: 0,
          folder: 'Unknown folder',
          added: 0,
          duration: 180000,
        );
        final library = [...tracks, third];
        await player.select(0, queue: library);
        player.enqueue(third);
        player.enqueue(tracks.first);
        player.updateQueue(library);
        await handler.skipToNext();
        expect(player.track, third);
        expect(player.pendingCount, 1);
        audio.states.add(PlayerState(true, ProcessingState.completed));
        await Future<void>.delayed(Duration.zero);
        expect(player.track, tracks.first);
        player.updateQueue(library);
        await player.next();
        expect(player.track, tracks.last);
        expect(player.hasNext, isFalse);
      },
    );

    test(
      'headset and UI commands operate on the same track and queue',
      () async {
        await player.select(0);
        await Future<void>.delayed(Duration.zero);
        expect(handler.mediaItem.value?.title, 'One');
        expect(handler.mediaItem.value?.duration, audio.duration);
        expect(handler.playbackState.value.playing, isTrue);
        await handler.click();
        expect(audio.playing, isFalse);
        await handler.play();
        await handler.play();
        expect(audio.playing, isTrue);
        await handler.seek(const Duration(seconds: 45));
        expect(audio.sought, const Duration(seconds: 45));
        await handler.click(MediaButton.next);
        expect(player.track, tracks.last);
        expect(handler.mediaItem.value?.title, 'Two');
        expect(
          handler.playbackState.value.controls,
          isNot(contains(MediaControl.skipToNext)),
        );
        await handler.click(MediaButton.previous);
        expect(player.track, tracks.first);
        await handler.onTaskRemoved();
        expect(audio.playing, isTrue);
        await handler.pause();
        await handler.onTaskRemoved();
        expect(handler.mediaItem.value, isNull);
        expect(
          handler.playbackState.value.processingState,
          AudioProcessingState.idle,
        );
      },
    );

    test('pause while changing tracks prevents delayed playback', () async {
      final loading = player.select(1);
      await handler.pause();
      await loading;
      expect(audio.playing, isFalse);
      expect(handler.mediaItem.value?.title, 'Two');
    });

    test('external pause, completion and removal update the session', () async {
      await player.select(1);
      await audio.pause();
      await Future<void>.delayed(Duration.zero);
      expect(handler.playbackState.value.playing, isFalse);
      await handler.play();
      audio.states.add(PlayerState(true, ProcessingState.completed));
      await Future<void>.delayed(Duration.zero);
      expect(audio.playing, isFalse);
      expect(player.track, tracks.last);
      player.updateQueue([]);
      expect(handler.mediaItem.value, isNull);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });
  });
  Future<void> showHome(
    WidgetTester tester,
    Future<dynamic> Function(MethodCall) handler, {
    Size size = const Size(412, 900),
    Stream<bool>? notificationClicks,
    Map<String, String>? savedSession,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    audio = TestAudio();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MusicLibrary.channel,
      (call) async {
        if (call.method == 'artwork' || call.method == 'playerArtwork') {
          return null;
        }
        if (call.method == 'collection') return entries;
        if (call.method == 'playlists') return playlists;
        if (call.method == 'savePlaylists') {
          playlists = call.arguments as String;
          return null;
        }
        if (call.method == 'saveEntry') {
          final args = call.arguments as Map;
          entries[args['uri']] = args['entry'];
          return null;
        }
        if (call.method == 'session') return savedSession;
        if (call.method == 'saveSession') {
          final data = savedSession;
          if (data != null) {
            for (final item in (call.arguments as Map).entries) {
              if (item.value == null) {
                data.remove(item.key);
              } else {
                data[item.key as String] = item.value as String;
              }
            }
          }
          return null;
        }
        if (call.method == 'filters') return preferences;
        if (call.method == 'saveFilters') {
          preferences = call.arguments as String;
          return null;
        }
        return handler(call);
      },
    );
    final player = Playback(
      audio,
      listeningClock: tester.binding.clock.stopwatch(),
    );
    addTearDown(player.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: MyApp.theme,
        home: MyHomePage(
          player: player,
          notificationClicks: notificationClicks,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSongs(WidgetTester tester) async {
    await tester.tap(find.text('All Songs'));
    await tester.pumpAndSettle();
  }

  Future<void> minimize(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Minimize player'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'media notification reveals one current player without restarting playback',
    (tester) async {
      final taps = StreamController<bool>.broadcast();
      addTearDown(taps.close);
      await showHome(
        tester,
        (_) async => songs,
        notificationClicks: taps.stream,
      );
      taps.add(true);
      await tester.pumpAndSettle();
      expect(find.text('Now playing'), findsNothing);
      await openSongs(tester);
      await tester.tap(find.text('Sunset'));
      await tester.pumpAndSettle();
      await minimize(tester);
      final source = audio.source;
      taps.add(false);
      await tester.pumpAndSettle();
      expect(find.text('All Songs'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      taps.add(true);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Now playing'), findsOneWidget);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      expect(find.text('Up next'), findsOneWidget);
      taps.add(true);
      taps.add(true);
      await tester.pumpAndSettle();
      expect(find.text('Up next'), findsNothing);
      expect(find.text('Sunset'), findsOneWidget);
      expect(audio.source, same(source));
      expect(audio.playing, isTrue);
      await minimize(tester);
      expect(find.text('All Songs'), findsOneWidget);
      await audio.pause();
      await tester.pump();
    },
  );

  testWidgets('expanded player shares queue and collapses without restarting', (
    tester,
  ) async {
    await showHome(
      tester,
      (_) async => [
        ...songs,
        {...songs.first, 'title': 'Moon', 'uri': 'content://second'},
      ],
    );
    await openSongs(tester);
    await tester.tap(find.text('Sunset'));
    await tester.pumpAndSettle();
    expect(find.text('Pixie Band'), findsOneWidget);
    await tester.tap(find.byTooltip('Repeat: off'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Repeat: all'), findsOneWidget);
    await tester.tap(find.byTooltip('Shuffle'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Moon'), findsOneWidget);
    await tester.tap(find.byTooltip('Shuffle'));
    await tester.pumpAndSettle();
    final source = audio.source;
    await minimize(tester);
    expect(audio.playing, isTrue);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(audio.source, same(source));
    expect(find.text('Moon'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('All Songs'), findsOneWidget);
    await audio.pause();
    await tester.pump();
  });

  testWidgets('bad saved records do not block startup or hide valid entries', (
    tester,
  ) async {
    preferences = '{bad';
    final uri = songs.first['uri']!;
    entries['broken'] = 'not JSON';
    entries['wrong shape'] = '[2]';
    entries[uri] = '[true,2,11]';
    playlists = jsonEncode({
      'Good': [uri],
      'Bad': 42,
    });
    await showHome(tester, (_) async => songs);
    expect(find.byTooltip('See all favorites'), findsOneWidget);
    expect(find.text('Good'), findsOneWidget);
    expect(find.text('Bad'), findsNothing);
    await openSongs(tester);
    expect(find.text('Sunset'), findsOneWidget);
  });

  testWidgets(
    'rapid scrolling bounds artwork requests and skips evicted covers',
    (tester) async {
      final history = ListeningHistory();
      final gate = Completer<void>();
      final reads = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MusicLibrary.channel,
        (call) async {
          reads.add(call.arguments as String);
          await gate.future;
          return null;
        },
      );
      final requests = List.generate(5000, (i) => history.artwork('song$i'));
      await tester.pump();
      expect(reads.length, 2);
      expect(history.artwork('song4999'), same(requests.last));
      gate.complete();
      await tester.pump();
      await Future.wait(requests);
      expect(reads.length, 82);
      expect(reads.last, 'song4999');
    },
  );

  testWidgets(
    'launch covers audio and initial scan, then stays off during refresh',
    (tester) async {
      final startup = Completer<Playback>();
      final player = Playback(TestAudio());
      addTearDown(player.dispose);
      var scan = Completer<dynamic>();
      final requests = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MusicLibrary.channel,
        (call) async {
          if (call.method == 'collection') return <String, String>{};
          if ([
            'filters',
            'playlists',
            'artwork',
            'session',
            'saveSession',
          ].contains(call.method)) {
            return null;
          }
          requests.add(call.method);
          return scan.future;
        },
      );
      await tester.pumpWidget(MyApp(startup: startup.future));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(LoadingScreen), findsOneWidget);
      startup.complete(player);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(LoadingScreen), findsOneWidget);
      expect(find.text('All Songs'), findsNothing);
      scan.complete(songs);
      await tester.pumpAndSettle();
      expect(find.byType(LoadingScreen), findsNothing);
      await openSongs(tester);
      scan = Completer<dynamic>();
      await tester.tap(find.byTooltip('Refresh library'));
      await tester.pump();
      expect(requests, ['tracks', 'rescan']);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Refresh library'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Sunset'), findsOneWidget);
      expect(find.byType(LoadingScreen), findsNothing);
      scan.complete([
        ...songs,
        {...songs.first, 'uri': 'content://new', 'title': 'Dawn'},
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Found 1 new song'), findsOneWidget);
      expect(find.text('Dawn'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets('failed audio startup exits the loading screen', (tester) async {
    final startup = Completer<Playback>();
    await tester.pumpWidget(MyApp(startup: startup.future));
    startup.completeError(StateError('audio unavailable'));
    await tester.pumpAndSettle();
    expect(find.byType(LoadingScreen), findsNothing);
    expect(find.textContaining('Audio could not start'), findsOneWidget);
  });

  Future<void> action(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip('Song options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> moveFirst(WidgetTester tester) async {
    final handles = find.byType(ReorderableDragStartListener);
    final start = tester.getCenter(handles.first);
    final end = tester.getCenter(handles.at(1));
    final gesture = await tester.startGesture(start);
    await tester.pump();
    for (var step = 1; step <= 10; step++) {
      await gesture.moveTo(Offset.lerp(start, end, step / 10)!);
      await tester.pump(const Duration(milliseconds: 32));
    }
    await tester.pump(const Duration(milliseconds: 350));
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'playlist order survives rename and restart, deletion leaves files intact',
    (tester) async {
      final first = songs.first['uri']!;
      const second = 'content://second';
      playlists = jsonEncode({
        'Road': [first, 'content://filtered', second],
      });
      Future<dynamic> library(MethodCall call) async {
        expect(call.method, 'tracks');
        return [
          ...songs,
          {...songs.first, 'title': 'Moon', 'uri': second},
        ];
      }

      await showHome(tester, library);
      await tester.tap(find.text('Road'));
      await tester.pumpAndSettle();
      await moveFirst(tester);
      expect(jsonDecode(playlists!)['Road'], [
        second,
        'content://filtered',
        first,
      ]);
      await tester.tap(find.byTooltip('Playlist options for Road'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename playlist'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Trip');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Trip'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await showHome(tester, library);
      await tester.tap(find.text('Trip'));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('Moon')).dy,
        lessThan(tester.getCenter(find.text('Sunset')).dy),
      );
      for (final confirm in [false, true]) {
        await tester.tap(find.byTooltip('Playlist options for Trip'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete playlist'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(confirm ? 'Delete playlist' : 'Cancel'));
        await tester.pumpAndSettle();
        expect(jsonDecode(playlists!).containsKey('Trip'), !confirm);
      }
      await openSongs(tester);
      expect(find.text('Moon'), findsOneWidget);
      expect(find.text('Sunset'), findsOneWidget);
    },
  );

  testWidgets(
    'dragging queued songs changes Next without restarting playback',
    (tester) async {
      await showHome(
        tester,
        (_) async => [
          ...songs,
          {...songs.first, 'title': 'Moon', 'uri': 'content://second'},
        ],
      );
      await openSongs(tester);
      await action(tester, 'Add to Queue');
      await tester.tap(find.byTooltip('Song options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to Queue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Moon'));
      await tester.pumpAndSettle();
      final source = audio.source;
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      await moveFirst(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(audio.source, same(source));
      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      expect(audio.source.toString(), songs.first['uri']);
      await audio.pause();
      await tester.pump();
    },
  );

  testWidgets(
    'expanded player shows times, saves favorites and plays queued songs in place',
    (tester) async {
      await showHome(
        tester,
        (_) async => [
          ...songs,
          {...songs.first, 'title': 'Moon', 'uri': 'content://second'},
        ],
        size: const Size(320, 568),
      );
      await openSongs(tester);
      await action(tester, 'Add to Queue');
      await tester.tap(find.text('Sunset'));
      await tester.pumpAndSettle();
      expect(find.text('Now playing'), findsOneWidget);
      expect(find.text('0:00'), findsOneWidget);
      expect(find.text('3:00'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause'));
      await tester.pumpAndSettle();
      expect(audio.playing, isFalse);
      await tester.tap(find.byTooltip('Add to favorites'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove from favorites'), findsOneWidget);
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Moon'));
      await tester.pumpAndSettle();
      expect(audio.source.toString(), 'content://second');
      expect(find.text('Now playing'), findsOneWidget);
      expect(find.byTooltip('Add to favorites'), findsOneWidget);
      await minimize(tester);
      expect(find.text('All Songs'), findsOneWidget);
      expect(find.byTooltip('Remove from favorites'), findsOneWidget);
      await audio.pause();
      await tester.pump();
    },
  );

  testWidgets('mini player and filters fit a small phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await showHome(tester, (_) async => songs, size: const Size(320, 600));
    await openSongs(tester);
    await tester.tap(find.text('Sunset'));
    await tester.pumpAndSettle();
    await minimize(tester);
    expect(find.text('Pixie Band'), findsWidgets);
    final mini = find.byType(Controls);
    final details = find.descendant(
      of: mini,
      matching: find.byType(TrackLabel),
    );
    expect(
      tester.getTopLeft(find.byTooltip('Pause')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(details).dy),
    );
    expect(
      tester.getRect(find.byTooltip('Next')).right,
      lessThanOrEqualTo(320),
    );
    final appName = tester.renderObject<RenderParagraph>(find.text('Pixie'));
    expect(appName.didExceedMaxLines, isFalse);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(audio.playing, isFalse);
    await tester.tap(find.byTooltip('Library filters'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Apply filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('small screen song info loads only on request', (tester) async {
    var reads = 0;
    await showHome(tester, (call) async {
      if (call.method != 'songInfo') return songs;
      expect(call.arguments, songs.first['uri']);
      reads++;
      return {'album': 'Starlight', 'year': null, 'artist': '<unknown>'};
    }, size: const Size(320, 600));
    await openSongs(tester);
    expect(reads, 0);
    await action(tester, 'Song Info');
    expect(reads, 1);
    expect(find.text('Starlight'), findsOneWidget);
    expect(find.text('Unknown'), findsWidgets);
  });

  testWidgets(
    'Home creates an empty playlist left of Recent and it accepts songs after restart',
    (tester) async {
      Future<dynamic> library(MethodCall _) async => songs;
      await showHome(tester, library);
      final create = find.text('Create');
      final recent = tester.getCenter(find.text('Recent'));
      expect(tester.getCenter(create).dx, lessThan(recent.dx));
      expect(tester.getCenter(create).dy, recent.dy);
      await tester.tap(create);
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Create');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  Night drive  ');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Night drive'), findsOneWidget);
      expect(jsonDecode(playlists!), {'Night drive': []});
      await tester.pumpWidget(const SizedBox.shrink());
      await showHome(tester, library);
      await tester.tap(create);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'NIGHT DRIVE');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Playlist already exists'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await openSongs(tester);
      await action(tester, 'Add to Playlist');
      await tester.tap(find.text('Night drive'));
      await tester.pumpAndSettle();
      expect(jsonDecode(playlists!), {
        'Night drive': [songs.first['uri']],
      });
    },
  );

  testWidgets('Remove from Playlist only changes the open playlist', (
    tester,
  ) async {
    final uri = songs.first['uri']!;
    playlists = jsonEncode({
      'Day': [uri],
      'Night': [uri],
    });
    Future<dynamic> library(MethodCall call) async {
      expect(call.method, isNot('deleteSong'));
      return songs;
    }

    await showHome(tester, library);
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Song options'));
    await tester.pumpAndSettle();
    final remove = find.text('Remove from Playlist');
    expect(
      tester.getCenter(remove).dy,
      greaterThan(tester.getCenter(find.text('Add to Playlist')).dy),
    );
    expect(
      tester.getCenter(remove).dy,
      lessThan(tester.getCenter(find.text('Delete')).dy),
    );
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.text('Sunset'), findsNothing);
    expect(jsonDecode(playlists!), {
      'Day': [],
      'Night': [uri],
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await showHome(tester, library);
    await tester.tap(find.text('Night'));
    await tester.pumpAndSettle();
    expect(find.text('Sunset'), findsOneWidget);
    await openSongs(tester);
    expect(find.text('Sunset'), findsOneWidget);
    await tester.tap(find.byTooltip('Song options'));
    await tester.pumpAndSettle();
    expect(remove, findsNothing);
  });

  testWidgets('named playlists persist and accept another song', (
    tester,
  ) async {
    Future<dynamic> library(MethodCall _) async => songs;
    await showHome(tester, library, size: const Size(320, 600));
    await openSongs(tester);
    await action(tester, 'Add to Playlist');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Chill');
    await tester.tap(find.text('Create & add'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await showHome(
      tester,
      (_) async => [
        ...songs,
        {...songs.first, 'title': 'Moon', 'uri': 'content://second'},
      ],
    );
    await openSongs(tester);
    await action(tester, 'Add to Playlist');
    await tester.tap(find.text('Chill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chill'));
    await tester.tap(find.text('Chill'));
    await tester.pumpAndSettle();
    expect(find.text('Sunset'), findsOneWidget);
    expect(find.text('Moon'), findsOneWidget);
  });

  testWidgets(
    'delete requires confirmation and removes queued copies only on success',
    (tester) async {
      var requests = 0;
      await showHome(tester, (call) async {
        if (call.method != 'deleteSong') return songs;
        expect(call.arguments, songs.first['uri']);
        return ++requests == 2;
      });
      await openSongs(tester);
      await action(tester, 'Add to Queue');
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove from queue'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await action(tester, 'Delete');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(requests, 0);
      for (var i = 0; i < 2; i++) {
        await action(tester, 'Delete');
        await tester.tap(find.text('Delete file'));
        await tester.pumpAndSettle();
        expect(requests, i + 1);
      }
      expect(find.text('Sunset'), findsNothing);
      expect(find.text('1'), findsNothing);
    },
  );

  testWidgets(
    'bottom tabs keep the same queue and never rescan on navigation',
    (tester) async {
      var scans = 0;
      await showHome(tester, (_) async {
        scans++;
        return [
          ...songs,
          {...songs.first, 'title': 'Moon', 'uri': 'content://second'},
        ];
      });
      expect(find.text('Your playlists'), findsOneWidget);
      expect(find.text('Moon'), findsNothing);
      expect(find.byTooltip('Refresh library'), findsNothing);
      expect(
        tester.getCenter(find.text('Home')).dx,
        lessThan(tester.getCenter(find.text('All Songs')).dx),
      );
      expect(
        tester.getCenter(find.text('Downloads')).dx,
        greaterThan(tester.getCenter(find.text('All Songs')).dx),
      );
      await openSongs(tester);
      expect(find.text('Your playlists'), findsNothing);
      expect(find.text('Moon'), findsOneWidget);
      await tester.tap(find.text('Sunset'));
      await tester.pumpAndSettle();
      await minimize(tester);
      await tester.tap(find.text('Downloads'));
      await tester.pumpAndSettle();
      expect(find.text('YouTube to MP3'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        'https://example.org/watch?v=abcdefghijk',
      );
      await tester.tap(find.text('Convert to MP3'));
      await tester.pumpAndSettle();
      expect(find.text('Paste a valid YouTube video link.'), findsOneWidget);
      tester.testTextInput.hide();
      expect(find.byTooltip('Search'), findsNothing);
      expect(audio.playing, isTrue);
      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      expect(audio.source.toString(), 'content://second');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Your playlists'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(scans, 1);
      await audio.pause();
      await tester.pump();
    },
  );

  testWidgets('Most played preserves old counts and skips never break ties', (
    tester,
  ) async {
    final uri = songs.first['uri']!;
    entries[uri] = '[true,2,10]';
    entries['content://second'] = '[false,2,20]';
    await showHome(
      tester,
      (_) async => [
        ...songs,
        {...songs.first, 'uri': 'content://second', 'title': 'Moon'},
      ],
    );
    await tester.tap(find.text('Sunset').last);
    await tester.pumpAndSettle();
    expect(jsonDecode(entries[uri]!)[1], 2);
    expect(jsonDecode(entries[uri]!)[3], 10);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(jsonDecode(entries[uri]!)[1], 3);
    expect(jsonDecode(entries[uri]!)[0], true);
    await tester.pump(const Duration(minutes: 1));
    expect(jsonDecode(entries[uri]!)[1], 3);
  });

  testWidgets('only active time counts and completed replays start fresh', (
    tester,
  ) async {
    final engine = TestAudio();
    final player = Playback(
      engine,
      listeningClock: tester.binding.clock.stopwatch(),
    );
    final events = <ListenEvent>[];
    player.listens.listen(events.add);
    final credited = events.where((event) => event.qualified);
    const track = (
      uri: 'content://a',
      title: 'A',
      artist: 'Band',
      duration: 180000,
      kind: 'music',
      album: 'Unknown album',
      albumId: 0,
      folder: 'Unknown folder',
      added: 0,
    );
    player.updateQueue([track]);
    await player.select(0);
    await tester.pump();
    expect(events.single.qualified, isFalse);
    await tester.pump(const Duration(seconds: 10));
    await player.seek(const Duration(seconds: 160));
    await player.pause();
    await tester.pump();
    await tester.pump(const Duration(minutes: 2));
    await player.play();
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    engine.processingState = ProcessingState.buffering;
    engine.states.add(engine.playerState);
    await tester.pump();
    await tester.pump(const Duration(seconds: 40));
    engine.processingState = ProcessingState.ready;
    engine.states.add(engine.playerState);
    await tester.pump();
    await player.seek(Duration.zero);
    await tester.pump(const Duration(seconds: 10));
    expect(credited, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(credited.length, 1);
    await player.pause();
    await player.play();
    await tester.pump(const Duration(minutes: 1));
    expect(credited.length, 1);
    engine.processingState = ProcessingState.completed;
    engine.states.add(engine.playerState);
    await tester.pump();
    await player.play();
    await tester.pump();
    await tester.pump(const Duration(seconds: 29));
    expect(credited.length, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(credited.length, 2);
    player.dispose();
  });

  testWidgets('short songs require half their length on each selection', (
    tester,
  ) async {
    final engine = TestAudio()..duration = const Duration(seconds: 20);
    final player = Playback(
      engine,
      listeningClock: tester.binding.clock.stopwatch(),
    );
    final credits = <Track>[];
    player.listens.where((e) => e.qualified).listen((e) => credits.add(e.song));
    const track = (
      uri: 'content://short',
      title: 'Intro',
      artist: 'Band',
      duration: 20000,
      kind: 'music',
      album: 'Unknown album',
      albumId: 0,
      folder: 'Unknown folder',
      added: 0,
    );
    player.updateQueue([track]);
    for (var i = 0; i < 3; i++) {
      await player.select(0);
      await tester.pump();
      await tester.pump(const Duration(seconds: 9));
      expect(credits, isEmpty);
    }
    await tester.pump(const Duration(seconds: 1));
    expect(credits, [track]);
    await player.select(0);
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(credits, [track, track]);
    await player.stop();
    player.dispose();
  });

  testWidgets('access is requested only on tap and denial offers recovery', (
    tester,
  ) async {
    await showHome(
      tester,
      (call) async => throw PlatformException(
        code: call.arguments == true ? 'denied' : 'permission',
      ),
    );
    expect(find.text('Pixie'), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/branding/pixie.png')),
      findsOneWidget,
    );
    expect(find.text('App settings'), findsNothing);
    await tester.tap(find.text('Allow access'));
    await tester.pumpAndSettle();
    expect(find.text('App settings'), findsOneWidget);
  });

  testWidgets('refresh discovers new music in an empty library', (
    tester,
  ) async {
    var empty = true;
    await showHome(tester, (call) async {
      expect(call.method, empty ? 'tracks' : 'rescan');
      return empty ? [] : songs;
    });
    expect(find.textContaining('No songs'), findsOneWidget);
    empty = false;
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Sunset'), findsWidgets);
  });

  testWidgets('search narrows the queue by artist and keeps it on return', (
    tester,
  ) async {
    await showHome(
      tester,
      (_) async => [
        ...songs,
        {
          ...songs.first,
          'uri': 'content://second',
          'title': 'Moon',
          'artist': 'Luna',
        },
      ],
    );
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'lUnA');
    await tester.pumpAndSettle();
    expect(find.text('Sunset'), findsNothing);
    await tester.tap(find.text('Moon'));
    await tester.pumpAndSettle();
    expect(audio.source.toString(), 'content://second');
    await minimize(tester);
    await tester.tap(find.byTooltip('Back to library'));
    await tester.pumpAndSettle();
    expect(audio.playing, isTrue);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Previous',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    expect(find.text('Recently played'), findsOneWidget);
    expect(find.text('Sunset'), findsNothing);
    expect(find.text('Moon'), findsWidgets);
    await audio.pause();
    await tester.pump();
  });

  testWidgets('favorites persist and can be removed from the playlist', (
    tester,
  ) async {
    await showHome(tester, (_) async => songs);
    await openSongs(tester);
    await tester.tap(find.byTooltip('Add to favorites'));
    await tester.pumpAndSettle();
    expect(audio.playing, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await showHome(tester, (_) async => songs);
    await tester.tap(find.byTooltip('See all favorites'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove from favorites'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tap a heart'), findsOneWidget);
  });

  testWidgets('Home fits two rows of favorites and keeps the full shelf', (
    tester,
  ) async {
    final rows = List.generate(
      5,
      (i) => {
        ...songs.first,
        'title': 'Favorite $i',
        'uri': 'content://test/$i',
      },
    );
    for (var i = 0; i < rows.length; i++) {
      entries['content://test/$i'] = '[true,2,${i + 1}]';
    }
    await showHome(tester, (_) async => rows, size: const Size(320, 600));
    final preview = find.descendant(
      of: find.byType(SelectionHeader),
      matching: find.byType(TrackLabel),
    );
    // Featured song plus two stacked favorites.
    expect(preview, findsNWidgets(3));
    tester.view.physicalSize = const Size(412, 900);
    await tester.pumpAndSettle();
    expect(preview, findsNWidgets(5));
    await tester.tap(find.byTooltip('See all favorites'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove from favorites'), findsNWidgets(5));
  });

  testWidgets('enlarged mixed-script names and accessible transport', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const title =
        'Cafe\u0301 \u6771\u4eac \u0645\u0648\u0633\u064a\u0642\u0649 \u{1f469}\u200d\u{1f680} - Evening mix (Live)';
    await showHome(
      tester,
      (_) async => [
        {
          ...songs.first,
          'title': title,
          'artist': '\u0938\u0902\u0917\u0940\u0924',
          'duration': 200000,
        },
      ],
      size: const Size(320, 600),
    );
    await openSongs(tester);
    final song = find.byWidgetPredicate(
      (w) => w is Text && w.semanticsLabel == title,
    );
    expect(tester.getSemantics(song).getSemanticsData().label, contains(title));
    expect(tester.widget<Text>(song).data, contains('\u2026'));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(song);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Slider));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(Slider)).getSemanticsData().label,
      contains('Playback position'),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await minimize(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    expect(
      tester
          .getSemantics(
            find.descendant(
              of: find.byType(Controls),
              matching: find.byType(TrackLabel),
            ),
          )
          .getSemanticsData()
          .tooltip,
      'Open Now Playing',
    );
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('small phone handles long titles and missing artwork', (
    tester,
  ) async {
    await showHome(
      tester,
      (_) async => [
        {
          ...songs.first,
          'title': '${'A very long track title ' * 6}(Live)',
          'duration': 200000,
        },
      ],
      size: const Size(320, 568),
    );
    await openSongs(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    final title = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          widget.semanticsLabel == '${'A very long track title ' * 6}(Live)',
    );
    final visible = tester.widget<Text>(title).data!;
    expect(visible, startsWith('A'));
    expect(visible, contains('\u2026'));
    expect(visible, endsWith('(Live)'));
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pause'), findsOneWidget);
    await audio.pause();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('plays the content URI, pauses, resumes and seeks', (
    tester,
  ) async {
    await showHome(tester, (_) async => songs);
    await tester.tap(find.text('Sunset').first);
    await tester.pumpAndSettle();
    expect(audio.source.toString(), songs.first['uri']);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(audio.playing, isFalse);
    await tester.tap(find.byTooltip('Play'));
    await tester.pumpAndSettle();
    expect(audio.playing, isTrue);
    await tester.tap(find.byType(Slider));
    await tester.pumpAndSettle();
    expect(audio.sought!.inSeconds, closeTo(90, 1));
    await audio.pause();
    await tester.pump();
  });

  testWidgets('an unreadable track can be retried', (tester) async {
    await showHome(tester, (_) async => songs);
    audio.broken = true;
    await tester.tap(find.text('Sunset').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Cannot play'), findsOneWidget);
    audio.broken = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(audio.playing, isTrue);
    await audio.pause();
    await tester.pump();
  });

  testWidgets('filters persist without rereading MediaStore on apply', (
    tester,
  ) async {
    var scans = 0;
    Future<dynamic> load(MethodCall call) async {
      scans++;
      return [
        ...songs,
        {
          ...songs.first,
          'uri': 'content://short',
          'title': 'Jingle',
          'duration': 11000,
        },
        for (final kind in Filters.categories.keys)
          {
            ...songs.first,
            'uri': 'content://$kind',
            'title': kind,
            'kind': kind,
            'duration': 61000,
          },
      ];
    }

    await showHome(tester, load);
    await openSongs(tester);
    expect(find.text('1 of 6 tracks'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Library filters'));
    await tester.tap(find.byTooltip('Library filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Any'));
    await tester.tap(find.text('Voice recordings'));
    await tester.ensureVisible(find.text('Apply filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(scans, 1);
    expect(find.text('3 of 6 tracks'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await showHome(tester, load);
    await openSongs(tester);
    expect(find.text('Jingle'), findsWidgets);
    expect(find.text('recording'), findsOneWidget);
    expect(find.text('alert'), findsNothing);
  });

  testWidgets(
    'restores a paused session, skips missing files and keeps duplicate requests',
    (tester) async {
      final uri = songs.first['uri']!;
      final saved = {
        'order': jsonEncode(['missing', uri, 'content://second']),
        'index': '1',
        'pending': jsonEncode([uri, 'missing', uri]),
        'position': '16500',
        'repeat': 'all',
        'fixed': 'true',
      };
      final tracks = [
        ...songs,
        {...songs.first, 'uri': 'content://second', 'title': 'Moon'},
      ];
      await showHome(tester, (_) async => tracks, savedSession: saved);
      final player = tester.widget<MyHomePage>(find.byType(MyHomePage)).player;
      expect(audio.playing, isFalse);
      expect(audio.position.inMilliseconds, 16500);
      expect(player.track?.uri, uri);
      expect(player.pendingCount, 2);
      expect(player.repeat, LoopMode.all);
      expect(entries, isEmpty);
      await player.seek(const Duration(seconds: 21));
      player.removePending(0);
      await tester.pump();
      expect(saved['position'], '21000');
      expect(jsonDecode(saved['pending']!), [uri]);
      await tester.pumpWidget(const SizedBox());
      await showHome(tester, (_) async => tracks, savedSession: saved);
      expect(audio.playing, isFalse);
      expect(audio.position.inSeconds, 21);
      final restored = tester
          .widget<MyHomePage>(find.byType(MyHomePage))
          .player;
      expect(restored.pendingCount, 1);
      restored.clearPending();
      await restored.next();
      await tester.pump();
      expect(restored.track?.title, 'Moon');
      await restored.pause();
      await tester.pump();
    },
  );

  testWidgets('missing current song leaves library usable without autoplay', (
    tester,
  ) async {
    await showHome(
      tester,
      (_) async => songs,
      savedSession: {'order': '["gone"]', 'index': '0', 'pending': 'invalid'},
    );
    expect(audio.source, isNull);
    await openSongs(tester);
    expect(find.text('Sunset'), findsOneWidget);
  });

  testWidgets(
    'sort and browse preserve the active queue and grouped searches',
    (tester) async {
      final tracks = [
        {
          ...songs.first,
          'album': 'Sky',
          'folder': 'Music',
          'added': 1,
          'duration': 45000,
        },
        {
          ...songs.first,
          'title': 'Water',
          'uri': 'content://water',
          'artist': 'A',
          'album': 'Sea',
          'folder': 'Download',
          'added': 2,
          'duration': 40000,
        },
      ];
      final saved = <String, String>{};
      await showHome(tester, (_) async => tracks, savedSession: saved);
      await openSongs(tester);
      Future<void> menu(String choice) async {
        await tester.tap(find.byTooltip('Browse and sort'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice));
        await tester.pumpAndSettle();
      }

      for (final field in ['Artist', 'Duration', 'Date added']) {
        await menu(field);
        expect(
          tester.getTopLeft(find.text('Water')).dy,
          lessThan(tester.getTopLeft(find.text('Sunset')).dy),
        );
      }
      expect(saved['sort'], 'added');
      await tester.tap(find.text('Water'));
      await tester.pumpAndSettle();
      await minimize(tester);
      final source = audio.source;
      for (final pair in [
        ('Albums', 'Sky'),
        ('Artists', 'Pixie Band'),
        ('Folders', 'Music'),
      ]) {
        await menu(pair.$1);
        await tester.tap(find.text(pair.$2).last);
        await tester.pumpAndSettle();
        expect(find.text('1 of 2 tracks'), findsOneWidget);
        expect(audio.source, same(source));
        await tester.tap(find.byTooltip('Search'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Water');
        await tester.pumpAndSettle();
        expect(find.text('No matching songs'), findsOneWidget);
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byTooltip('Back to library'));
          await tester.pumpAndSettle();
        }
      }
      final player = tester.widget<MyHomePage>(find.byType(MyHomePage)).player;
      await player.next();
      expect(player.track?.title, 'Sunset');
      await player.pause();
      await tester.pump();
    },
  );

  testWidgets('sleep timer can be canceled and pauses in place', (
    tester,
  ) async {
    await showHome(tester, (_) async => songs);
    final player = tester.widget<MyHomePage>(find.byType(MyHomePage)).player;
    await openSongs(tester);
    await tester.tap(find.text('Sunset'));
    await tester.pumpAndSettle();
    for (final choice in ['5 minutes', 'Cancel timer', '5 minutes']) {
      await tester.tap(find.byTooltip('Sleep timer'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(choice),
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      if (choice == 'Cancel timer') expect(player.sleepUntil, isNull);
    }
    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect(audio.playing, isFalse);
    expect(player.sleepUntil, isNull);
    expect(player.track?.title, 'Sunset');
  });

  testWidgets('covers follow playlist rename and survive restart and removal', (
    tester,
  ) async {
    playlists = '{"Old":["uri"]}';
    await showHome(tester, (_) async => songs);
    final lists = Playlists();
    await lists.restore();
    await lists.setCover('Old', Uint8List.fromList([5, 6, 7]));
    await lists.rename('Old', 'New');
    final fresh = Playlists();
    await fresh.restore();
    expect(fresh.cover('New'), [5, 6, 7]);
    expect(fresh.count('New'), 1);
    await fresh.setCover('New', null);
    expect(jsonDecode(playlists!), {
      'New': ['uri'],
    });
  });

  testWidgets('large collections keep section switches and deep jumps lazy', (
    tester,
  ) async {
    playlists = jsonEncode({for (var i = 0; i < 200; i++) 'Mix $i': []});
    final tracks = List.generate(
      5000,
      (i) => {...songs.first, 'title': 'Track $i', 'uri': 'content://test/$i'},
    );
    await showHome(tester, (_) async => tracks);
    final mountedPlaylists = find.byType(ListTile).evaluate().length;
    expect(mountedPlaylists, inInclusiveRange(1, 20));
    await openSongs(tester);
    final height =
        tester.getTopLeft(find.text('Track 1')).dy -
        tester.getTopLeft(find.text('Track 0')).dy;
    final visible = find
        .byTooltip('Song options')
        .hitTestable()
        .evaluate()
        .length;
    final list = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );
    final scroll = tester.state<ScrollableState>(list).position;
    expect(visible, greaterThanOrEqualTo(12));
    expect(height, inInclusiveRange(48, 56));
    for (final action in ['Song options', 'Add to favorites']) {
      final button = find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == action,
      );
      final size = tester.getSize(button.first);
      expect(size.shortestSide, greaterThanOrEqualTo(48));
    }
    scroll.jumpTo(300 * height);
    await tester.pumpAndSettle();
    expect(find.text('Track 300'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await openSongs(tester);
    expect(tester.state<ScrollableState>(list).position.pixels, 300 * height);
    await tester.tap(find.text('Downloads'));
    await tester.pumpAndSettle();
    final conversion = tester.widget<Downloads>(find.byType(Downloads)).job;
    await openSongs(tester);
    // Exercise the same ChangeNotifier used by progress updates, offline.
    final row = tester.widget<Text>(find.text('Track 300'));
    for (var i = 0; i < 10; i++) {
      conversion.edit('draft $i');
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(tester.widget<Text>(find.text('Track 300')), same(row));
    expect(tester.state<ScrollableState>(list).position.pixels, 300 * height);
    await tester.fling(list, const Offset(0, -500), 6000);
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(list).position.pixels,
      greaterThan(300 * height),
    );
    expect(find.byTooltip('Song options').evaluate().length, lessThan(40));
  });

  testWidgets('large libraries have no cap and repeated URIs appear once', (
    tester,
  ) async {
    final tracks = List.generate(
      5000,
      (i) => {...songs.first, 'uri': 'content://test/$i', 'title': 'Song $i'},
    );
    final saved = <String, String>{};
    await showHome(
      tester,
      (_) async => [...tracks, tracks.first],
      savedSession: saved,
    );
    await openSongs(tester);
    expect(find.text('5000 of 5000 tracks'), findsOneWidget);
    await tester.tap(find.text('Song 0'));
    await tester.pumpAndSettle();
    expect(jsonDecode(saved['order']!), hasLength(5000));
    await minimize(tester);
    final source = audio.source;
    expect(
      find.byTooltip('Song options').evaluate().length,
      inInclusiveRange(1, 50),
    );
    expect(
      find.byTooltip('Add to favorites').evaluate().length,
      inInclusiveRange(1, 50),
    );
    final player = tester.widget<MyHomePage>(find.byType(MyHomePage)).player;
    var playbackUpdates = 0;
    void countUpdate() => playbackUpdates++;
    player.addListener(countUpdate);
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(find.byTooltip('Refresh library'));
      await tester.tap(find.byTooltip('Refresh library'));
      await tester.pumpAndSettle();
      expect(find.text('5000 of 5000 tracks'), findsOneWidget);
    }
    player.removeListener(countUpdate);
    expect(
      playbackUpdates,
      0,
      reason: 'Unchanged scans should leave playback alone',
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1100));
    await tester.pumpAndSettle();
    final songList = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );
    final offset = tester.state<ScrollableState>(songList).position.pixels;
    expect(offset, greaterThan(0));
    expect(audio.playing, isTrue);
    expect(audio.source, same(source));
    await audio.pause();
    await tester.pump();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await openSongs(tester);
    expect(tester.state<ScrollableState>(songList).position.pixels, offset);
  });

  testWidgets('queue follows visible tracks and handles edits and removal', (
    tester,
  ) async {
    final tracks = <Map<String, dynamic>>[
      ...songs,
      {...songs.first, 'uri': 'content://hidden', 'kind': 'alert'},
      {...songs.first, 'uri': 'content://second', 'title': 'Moon'},
    ];
    await showHome(tester, (_) async => tracks);
    await openSongs(tester);
    await tester.tap(find.text('Sunset').first);
    await tester.pumpAndSettle();
    audio.states.add(PlayerState(true, ProcessingState.completed));
    await tester.pumpAndSettle();
    expect(audio.source.toString(), 'content://second');
    await minimize(tester);
    final next = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == 'Next',
    );
    expect(tester.widget<IconButton>(next).onPressed, isNull);
    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(audio.source.toString(), songs.first['uri']);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    tracks.last['title'] = 'Midnight';
    await tester.ensureVisible(find.byTooltip('Refresh library'));
    await tester.tap(find.byTooltip('Refresh library'));
    await tester.pumpAndSettle();
    expect(find.text('Midnight'), findsWidgets);
    expect(audio.playing, isTrue);
    tracks.removeLast();
    await tester.tap(find.byTooltip('Refresh library'));
    await tester.pumpAndSettle();
    expect(audio.playing, isFalse);
    expect(find.byTooltip('Play'), findsNothing);
  });
}
