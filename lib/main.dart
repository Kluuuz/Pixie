import 'package:flutter/material.dart';
import 'package:prototype/pages/home.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'PixelatedElegance'),
      home: const MyHomePage()  //home: is like a landing page pero class ang gina tawag
    );
  }
}

