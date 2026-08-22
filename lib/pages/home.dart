import 'package:flutter/material.dart';


//declare the class name. In our case MyHomePage and its a stateless widget
class MyHomePage extends StatelessWidget {
  const MyHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar( //App bar object sa babaw
        title: Text('Pixie',
        ),   //Title ka appbar
        centerTitle:true,    //Gina pa center ang title
        elevation: 0.0,   //Gina kwa ang linya sa dalom appbar
        backgroundColor: Colors.purple,
      ),
      
    );
  }
}