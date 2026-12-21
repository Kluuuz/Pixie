import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:prototype/pages/home.dart';
import 'package:prototype/player.dart';

class TestAudio extends Fake implements AudioPlayer {
  bool broken = false;
  @override
  bool playing = false;
  Duration? sought;
  Uri? source;
  final states = StreamController<PlayerState>.broadcast();
  @override
  ProcessingState get processingState => ProcessingState.ready;
  @override
  PlayerState get playerState => PlayerState(playing, processingState);
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Stream<PlayerException> get errorStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Duration get duration => const Duration(minutes: 3);
  @override
  Future<Duration?> setAudioSource(
    AudioSource audioSource, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    if (broken) throw StateError('unreadable');
    source = (audioSource as UriAudioSource).uri;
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
  }

  @override
  Future<void> dispose() async {
    await states.close();
  }
}

void main() {
  const songs = [
    {
      'title': 'Sunset',
      'artist': 'Pixie Band',
      'uri': 'content://media/external/audio/media/42',
    },
  ];
  late TestAudio audio;
  String? preferences;
  setUp(() => preferences = null);
  Future<void> showHome(
    WidgetTester tester,
    Future<dynamic> Function(MethodCall) handler,
  ) async {
    audio = TestAudio();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MusicLibrary.channel,
      (call) async {
        if (call.method == 'filters') return preferences;
        if (call.method == 'saveFilters') {
          preferences = call.arguments as String;
          return null;
        }
        return handler(call);
      },
    );
    await tester.pumpWidget(MaterialApp(home: MyHomePage(audio: audio)));
    await tester.pumpAndSettle();
  }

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
    expect(find.text('App settings'), findsNothing);
    await tester.tap(find.text('Allow access'));
    await tester.pumpAndSettle();
    expect(find.text('App settings'), findsOneWidget);
  });

  testWidgets('refresh discovers new music in an empty library', (
    tester,
  ) async {
    var empty = true;
    await showHome(tester, (_) async => empty ? [] : songs);
    expect(find.textContaining('No songs'), findsOneWidget);
    empty = false;
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Sunset'), findsOneWidget);
  });

  testWidgets('plays the content URI, pauses, resumes and seeks', (
    tester,
  ) async {
    await showHome(tester, (_) async => songs);
    await tester.tap(find.text('Sunset'));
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
  });

  testWidgets('an unreadable track can be retried', (tester) async {
    await showHome(tester, (_) async => songs);
    audio.broken = true;
    await tester.tap(find.text('Sunset'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cannot play'), findsOneWidget);
    audio.broken = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(audio.playing, isTrue);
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
    expect(find.text('1 of 6 tracks'), findsOneWidget);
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
    expect(find.text('Jingle'), findsOneWidget);
    expect(find.text('recording'), findsOneWidget);
    expect(find.text('alert'), findsNothing);
  });

  testWidgets('large libraries have no cap and repeated URIs appear once', (
    tester,
  ) async {
    final tracks = List.generate(
      5000,
      (i) => {...songs.first, 'uri': 'content://test/$i', 'title': 'Song $i'},
    );
    await showHome(tester, (_) async => [...tracks, tracks.first]);
    expect(find.text('5000 of 5000 tracks'), findsOneWidget);
    expect(find.byType(ListTile).evaluate().length, lessThan(50));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Refresh library'));
      await tester.pumpAndSettle();
      expect(find.text('5000 of 5000 tracks'), findsOneWidget);
    }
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
    await tester.tap(find.text('Sunset'));
    await tester.pumpAndSettle();
    audio.states.add(PlayerState(true, ProcessingState.completed));
    await tester.pumpAndSettle();
    expect(audio.source.toString(), 'content://second');
    final next = find.widgetWithIcon(IconButton, Icons.skip_next);
    expect(tester.widget<IconButton>(next).onPressed, isNull);
    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(audio.source.toString(), songs.first['uri']);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    tracks.last['title'] = 'Midnight';
    await tester.tap(find.byTooltip('Refresh library'));
    await tester.pumpAndSettle();
    expect(find.text('Midnight'), findsNWidgets(2));
    expect(audio.playing, isTrue);
    tracks.removeLast();
    await tester.tap(find.byTooltip('Refresh library'));
    await tester.pumpAndSettle();
    expect(audio.playing, isFalse);
    expect(find.byTooltip('Play'), findsNothing);
  });
}
