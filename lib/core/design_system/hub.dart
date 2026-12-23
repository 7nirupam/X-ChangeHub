import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../utils/responsive.dart';

abstract final class HubLayout {
 static const tablet=ResponsiveBreakpoints.tabletMin,desktop=ResponsiveBreakpoints.laptopMin;
 static Duration duration(BuildContext c)=>MediaQuery.disableAnimationsOf(c)?Duration.zero:const Duration(milliseconds:210);
 static EdgeInsets gutter(BuildContext c)=>Responsive.pagePadding(c);
}
class Panel extends StatelessWidget {
 const Panel({super.key,required this.child,this.onTap,this.padding=16});
 final Widget child;final VoidCallback? onTap;final double padding;
 @override Widget build(BuildContext c)=>Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:onTap,child:Padding(padding:EdgeInsets.all(padding),child:child)));
}
class HubAvatar extends StatelessWidget{
 const HubAvatar(this.name,{super.key,this.url,this.radius=24});
 final String name;final String? url;final double radius;
 @override Widget build(BuildContext c)=>CircleAvatar(radius:radius,backgroundColor:Theme.of(c).colorScheme.primaryContainer,foregroundImage:url?.startsWith('http')==true?NetworkImage(url!):null,onForegroundImageError:url?.startsWith('http')==true?(_,_){}:null,child:Text(name.trim().isEmpty?'?':name.trim().characters.first.toUpperCase(),style:TextStyle(fontSize:radius*.8,fontWeight:FontWeight.w800)));
}
class Pill extends StatelessWidget{
 const Pill(this.label,{super.key,this.color=AppTheme.primaryColor,this.icon});
 final String label;final Color color;final IconData? icon;
 @override Widget build(BuildContext c){
 final dark=Theme.of(c).brightness==Brightness.dark;
 final fg=Color.lerp(color,dark?Colors.white:Colors.black,dark ? .54:.38)!;
 return DecoratedBox(decoration:BoxDecoration(color:color.withValues(alpha:dark ? .17:.11),borderRadius:BorderRadius.circular(14)),child:Padding(padding:const EdgeInsets.symmetric(horizontal:11,vertical:6),child:Row(mainAxisSize:MainAxisSize.min,children:[if(icon!=null)...[Icon(icon,size:15,color:fg),const SizedBox(width:5)],Flexible(child:Text(label,style:Theme.of(c).textTheme.labelMedium?.copyWith(color:fg,fontWeight:FontWeight.w700)))])));
 }
}
class HubState extends StatelessWidget{
 const HubState(this.title,{super.key,this.icon=Icons.search_rounded,this.detail,this.retry});
 final String title;final String? detail;final IconData icon;final VoidCallback? retry;
 @override Widget build(BuildContext c)=>Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:Semantics(liveRegion:true,child:Column(mainAxisSize:MainAxisSize.min,children:[
 CircleAvatar(radius:32,backgroundColor:Theme.of(c).colorScheme.primaryContainer,child:Icon(icon,size:30)),const SizedBox(height:14),
 Text(title,textAlign:TextAlign.center,style:Theme.of(c).textTheme.titleMedium),
 if(detail!=null)Padding(padding:const EdgeInsets.only(top:6),child:Text(detail!,style:Theme.of(c).textTheme.bodySmall,textAlign:TextAlign.center)),
 if(retry!=null)TextButton(onPressed:retry,child:const Text('Try again'))]))));
}
class HubGrid extends StatelessWidget{
 const HubGrid({super.key,required this.children,this.min=300});
 final List<Widget> children;final double min;
 @override Widget build(BuildContext c)=>LayoutBuilder(builder:(c,b){
 final gap=b.maxWidth<ResponsiveBreakpoints.smallMobileMax?12.0:14.0;
 final n=((b.maxWidth+gap)/(min+gap)).floor().clamp(1,3);
 final tileWidth=(b.maxWidth-gap*(n-1))/n;
 return Wrap(spacing:gap,runSpacing:gap,children:[for(final w in children)SizedBox(width:tileWidth>0?tileWidth:b.maxWidth,child:w)]);
 });
}
class Brand extends StatelessWidget{
 const Brand({super.key});
 @override Widget build(BuildContext c)=>Row(mainAxisSize:MainAxisSize.min,children:[
 Container(width:36,height:36,decoration:BoxDecoration(borderRadius:BorderRadius.circular(12),gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(0xffaea4ff),AppTheme.primaryColor,Color(0xff4226c4)])),child:const Icon(Icons.swap_horiz_rounded,size:28,color:Colors.white)),
 const SizedBox(width:9),Flexible(child:Text('XchangeHub',maxLines:1,overflow:TextOverflow.ellipsis,style:Theme.of(c).textTheme.titleLarge))
 ]);
}
class Medal extends StatelessWidget{
 const Medal(this.place,{super.key});
 final int place;
 @override Widget build(BuildContext c)=>Semantics(label:'Rank $place',child:Container(width:44,height:44,alignment:Alignment.center,decoration:BoxDecoration(shape:BoxShape.circle,gradient:RadialGradient(center:const Alignment(-.35,-.45),radius:.84,colors:[Colors.white,[AppTheme.orange,const Color(0xffb6c4e8),const Color(0xffefa178)][place-1]])),child:Text('$place',style:const TextStyle(color:AppTheme.textPrimaryColor,fontWeight:FontWeight.w900,fontSize:18))));
}
class HubBody extends StatelessWidget {
 const HubBody({super.key,required this.child,this.maxWidth=960});
 final Widget child;
 final double maxWidth;
 @override
 Widget build(BuildContext context)=>SafeArea(top:false,child:Align(alignment:Alignment.topCenter,child:ConstrainedBox(constraints:BoxConstraints(maxWidth:maxWidth),child:child)));
}
