import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'media_handler.dart';
import 'pages/home.dart';
import 'player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final handler = await AudioService.init(
    builder: () => PixieMediaHandler(Playback(AudioPlayer())),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'pixie.playback',
      androidNotificationChannelName: 'Music playback',
      androidNotificationIcon: 'drawable/ic_playback',
      // Release the playback wake lock when the listener pauses.
      androidStopForegroundOnPause: true,
    ),
  );
  // just_audio listens for focus changes and noisy output route changes.
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  runApp(MyApp(player: handler.player));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.player});
  final Playback player;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pixie',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xff181329),
      colorSchemeSeed: const Color(0xffac86ff),
      fontFamily: 'PixelatedElegance',
    ),
    home: MyHomePage(player: player),
  );
}
