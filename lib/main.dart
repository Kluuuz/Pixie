import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'media_handler.dart';
import 'pages/home.dart';
import 'pages/loading.dart';
import 'player.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MyApp(startup: initializePlayback()));
}

Future<Playback> initializePlayback() async {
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
  return handler.player;
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.startup});
  final Future<Playback> startup;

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
    home: FutureBuilder<Playback>(
      future: startup,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Audio could not start. Close Pixie and reopen it to try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.6),
                ),
              ),
            ),
          );
        }
        final player = snapshot.data;
        return player == null
            ? const LoadingScreen()
            : MyHomePage(player: player);
      },
    ),
  );
}
