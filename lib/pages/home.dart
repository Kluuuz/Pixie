import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';  //use svg package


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

        //search button ni
        leading: Container(  //Container is like a <div> in dart
          margin: EdgeInsets.all(8),
          child: SvgPicture.asset('assets/icons/search.svg',
          width: 25,
          height: 25,),
          decoration: BoxDecoration(
            color: Colors.purpleAccent,
            borderRadius: BorderRadius.circular(15) //butangan border radius
          )
        )
      ),
      
    );
  }
}