import 'package:flutter/material.dart';
import '../../config/theme.dart';

/// Stacked books and mortarboard drawn in a 160-unit artboard.
class LearningArt extends CustomPainter {
 const LearningArt();
 @override void paint(Canvas c,Size size){
  c.scale(size.width/160,size.height/160);
  final paint=Paint()..isAntiAlias=true;
  void poly(Color color,List<double> v){
   final path=Path()..moveTo(v[0],v[1]);
   for(int i=2;i<v.length;i+=2){path.lineTo(v[i],v[i+1]);}
   c.drawPath(path..close(),paint..color=color);
  }
  c.drawCircle(const Offset(89,81),68,paint..color=Colors.white12);
  c.drawOval(const Rect.fromLTWH(22,124,124,26),paint..color=const Color(0x370f004c));
  void book(double x,double y,Color cover,Color spine){
   c.save();c.translate(x,y);
   poly(spine,[0,21,51,43,104,20,104,33,51,57,0,34]);
   poly(const Color(0xfffff5ec),[51,44,101,22,101,31,51,53]);
   poly(cover,[0,21,53,0,104,20,51,44]);
   poly(Colors.white38,[6,19,9,18,59,40,56,41]);
   c.restore();
  }
  book(27,86,AppTheme.mint,const Color(0xff078c88));
  book(19,67,const Color(0xffff90c8),const Color(0xffdc3b87));
  book(30,47,const Color(0xffffce68),const Color(0xfff38b25));
  poly(const Color(0xff25205b),[49,43,109,43,109,67,80,80,49,67]);
  poly(const Color(0xff42399c),[80,56,109,42,109,67,80,80]);
  poly(const Color(0xff181344),[18,36,80,12,143,36,143,41,80,66,18,41]);
  poly(const Color(0xffc6c9ff),[18,36,80,10,143,36,80,61]);
  poly(const Color(0xff9993ff),[18,36,80,10,80,61]);
  poly(const Color(0xfffdae38),[78,36,80,33,125,49,125,69,121,69,121,51]);
  c.drawCircle(const Offset(80,35),5,paint..color=Colors.white);
  poly(const Color(0xffffcd60),[121,63,125,63,131,80,116,80]);
  for(final p in [const Offset(20,62),const Offset(134,109),const Offset(115,12)]){
   c.save();c.translate(p.dx,p.dy);poly(Colors.white,[0,-10,2,-2,9,0,2,2,0,10,-2,2,-9,0,-2,-2]);c.restore();
  }
 }
 @override bool shouldRepaint(LearningArt old)=>false;
}
class Art extends StatelessWidget{
 const Art({super.key,this.size=120}); final double size;
 @override Widget build(BuildContext context)=>ExcludeSemantics(child:CustomPaint(size:Size.square(size),painter:const LearningArt()));
}
