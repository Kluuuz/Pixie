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
  Future<void> showHome(
    WidgetTester tester,
    Future<dynamic> Function(MethodCall) handler,
  ) async {
    audio = TestAudio();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MusicLibrary.channel,
      handler,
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
}
