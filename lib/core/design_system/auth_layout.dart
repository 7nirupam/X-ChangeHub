import 'package:flutter/material.dart';
import 'hub.dart';
import 'illustration.dart';
import '../../config/theme.dart';
import '../../utils/responsive.dart';

class AuthLayout extends StatelessWidget {
 const AuthLayout({super.key,required this.child});
 final Widget child;
 @override
 Widget build(BuildContext context)=>LayoutBuilder(builder:(context,box){
 final wide=box.maxWidth>=ResponsiveBreakpoints.laptopMin;
 final pad=box.maxWidth<=ResponsiveBreakpoints.smallMobileMax?16.0:24.0;
 final form=Center(child:SingleChildScrollView(padding:EdgeInsets.all(pad),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Column(children:[
 const Brand(),const SizedBox(height:20),
 if(!wide && box.maxHeight>580)...[const Art(size:104),const SizedBox(height:16)],
 child]))));
 if(!wide)return form;
 return Row(children:[Expanded(child:Container(margin:const EdgeInsets.all(24),decoration:BoxDecoration(gradient:AppTheme.primaryGradient,borderRadius:BorderRadius.circular(32)),child:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(28),child:Column(children:[
 const Art(size:240),const SizedBox(height:28),Text('Teach a skill.\nLearn one in return.',textAlign:TextAlign.center,style:Theme.of(context).textTheme.displaySmall?.copyWith(color:Colors.white,fontWeight:FontWeight.bold))]))))),Expanded(child:form)]);
 });
}
