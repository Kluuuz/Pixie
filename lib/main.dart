import 'package:flutter/material.dart';

import 'pages/home.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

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
    home: const MyHomePage(),
  );
}
