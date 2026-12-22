import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import 'media_handler.dart';
import 'pages/home.dart';
import 'pages/loading.dart';
import 'pages/pixel_art.dart';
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
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xffac86ff),
        brightness: Brightness.dark,
        primary: lavender,
        onPrimary: plum,
        secondary: rose,
        surface: plum,
        onSurface: Colors.white,
      ),
      fontFamily: 'PixelatedElegance',
      dialogTheme: const DialogThemeData(
        backgroundColor: plum,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: 'PixelatedElegance',
          fontSize: 20,
          color: Colors.white,
          height: 1.35,
        ),
        shape: BeveledRectangleBorder(
          side: BorderSide(color: Color(0xffa873f7), width: 1.5),
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: plum,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: lavender,
        shape: BeveledRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: plum,
        surfaceTintColor: Colors.transparent,
        shape: BeveledRectangleBorder(
          side: BorderSide(color: lavender),
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: lavender,
          foregroundColor: plum,
          minimumSize: const Size(64, 48),
          shape: BeveledRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xff210636),
        actionTextColor: rose,
        contentTextStyle: TextStyle(
          fontFamily: 'PixelatedElegance',
          fontSize: 13,
          height: 1.45,
          color: Colors.white,
        ),
        behavior: SnackBarBehavior.floating,
        shape: BeveledRectangleBorder(
          side: BorderSide(color: Color(0xffb595ef)),
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
      ),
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
