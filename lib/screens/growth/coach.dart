import 'package:flutter/material.dart';
import '../../services/growth.dart';

const _ink=Color(0xff171b31),_blue=Color(0xff2249ce),_red=Color(0xffee573c),_gold=Color(0xffffce46),_paper=Color(0xfffff9eb);
const _steps=['Find your gaps','Guided practice','Portfolio project','Mock interview','Job applications'];
const _bold=TextStyle(fontSize:18,fontWeight:FontWeight.w800);
const _space=SizedBox(height:14);

class _Stairs extends CustomPainter {
 final int level;
 const _Stairs(this.level);
 @override
 void paint(Canvas c, Size s){
 c.scale(s.width/120,s.height/110);
 final paint=Paint();
 void face(Color color,List<Offset> pts){
 final p=Path()..addPolygon(pts,true);
 c.drawPath(p,paint..style=PaintingStyle.fill..color=color);
 c.drawPath(p,paint..color=_ink..style=PaintingStyle.stroke..strokeWidth=1.6..strokeJoin=StrokeJoin.round);
 }
 c.drawCircle(const Offset(30,24),19,paint..color=_red);
 for(int i=4;i>=0;i--){
 final a=Offset(22+i*18,72-i*13);
 final b=a+const Offset(18,-9),d=a+const Offset(-18,-9),e=a+const Offset(0,-18);
 final v=Offset(0,24+i*5);
 face(_blue,[a,b,b+v,a+v]);
 face(i<level?_gold:_paper,[a,d,d+v,a+v]);
 face(i<=level?_gold:_paper,[a,b,e,d]);
 }
 }
 @override
 bool shouldRepaint(_Stairs old)=>level!=old.level;
}
Widget _hero(String tag,String title,String detail,int step)=>Container(
 decoration:BoxDecoration(color:_paper,border:Border.all(width:2,color:_ink),borderRadius:BorderRadius.circular(18)),
 padding:const EdgeInsets.all(16),
 child:DefaultTextStyle(style:const TextStyle(color:_ink,fontSize:14,height:1.35),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text(tag,style:const TextStyle(color:_blue,fontWeight:FontWeight.w900,letterSpacing:1.2,fontSize:12)),
 Row(children:[Expanded(child:Text(title,style:const TextStyle(fontSize:25,fontWeight:FontWeight.w900,height:1.1))),CustomPaint(size:const Size(94,86),painter:_Stairs(step))]),
 Text(detail),
 ])));
class DailyCard extends StatelessWidget{
 final Growth h;
 const DailyCard(this.h,{super.key});
 @override
 Widget build(BuildContext c){
 final Data d=h.data['daily'];
 final won=(d['done'] as List).contains('quiz');
 return Padding(padding:const EdgeInsets.only(bottom:16),child:InkWell(
 onTap:()async{await Navigator.push(c,MaterialPageRoute(builder:(_)=>DailyQuiz(h)));if(c.mounted)await h.load();},
 child:_hero('DAILY PRACTICE   /   ${d['points']} PTS',"${d['streak']} day streak",won?'Quiz complete · See your progress →':'Today’s quiz · Earn 5 points →',(d['streak'] as int).clamp(0,5)-1)));
 }
}
class DailyQuiz extends StatefulWidget{
 final Growth h;
 const DailyQuiz(this.h,{super.key});
 @override
 State<DailyQuiz> createState()=>_DailyQuizState();
}
class _DailyQuizState extends State<DailyQuiz>{
 late Data d=widget.h.data['daily'];
 bool busy=false;
 String? error;
 Future<void> answer(int choice)async{
 if(busy)return;
 setState((){busy=true;error=null;});
 try{
 final Data r=await widget.h.request('dailyQuiz',{'choice':choice,'date':d['date']});
 if(mounted)setState(()=>d=r);
 }catch(_){if(mounted)setState(()=>error='Refresh the Learning hub and try again.');}
 finally{if(mounted)setState(()=>busy=false);}
 }
 @override
 Widget build(BuildContext c){
 final done=d['done'] as List;
 final won=done.contains('quiz');
 return Scaffold(appBar:AppBar(title:const Text('Daily practice')),body:ListView(padding:const EdgeInsets.all(18),children:[
 _hero('LAST 7 DAYS   /   BEST ${d["best"]}',"${d['points']} points","+ ${d['today']} today · Resets at midnight IST",(d['streak'] as int).clamp(0,5)-1),
 _space,Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
 for(final hit in d['week'])Icon(hit?Icons.check_circle:Icons.circle_outlined,color:hit?_gold:null,semanticLabel:hit?'Active':'Missed'),
 ]),_space,Text(d['question'],style:_bold),_space,
 for(int i=0;i<4;i++)OutlinedButton(onPressed:won||busy?null:()=>answer(i),child:Text(d['choices'][i])),
 if(busy)const LinearProgressIndicator(),
 if(error!=null)Text(error!),
 if(d['why']!=null)Text('${won?"Solved!":"Try again."} ${d["why"]}'),
 _space,const Text('Ways to earn',style:_bold),
 for(final e in const {'visit':'Visit the hub · 1','quiz':'Solve today’s quiz · 5','exchange':'Connect with a peer · 15','lesson':'Pass a mentor review · 10'}.entries)
 ListTile(contentPadding:EdgeInsets.zero,leading:Icon(done.contains(e.key)?Icons.check_circle:Icons.circle_outlined),title:Text(e.value)),
 const Text('Each activity counts once per day. Every new skill challenge you solve adds 25 points. Learning points are separate from profile XP.'),
 ]));
 }
}

class CareerCoach extends StatefulWidget{
 final Growth h;
 const CareerCoach(this.h,{super.key});
 @override
 State<CareerCoach> createState()=>_CoachState();
}
class _CoachState extends State<CareerCoach>{
 Data? state;
 bool busy=false,consent=false,chat=false;
 String? error;
 final answers=<int,int>{};
 final draft=TextEditingController(),work=TextEditingController();
 final scroll=ScrollController();
 @override
 void initState(){super.initState();run('view');}
 @override
 void dispose(){draft.dispose();work.dispose();scroll.dispose();super.dispose();}
 Future<void> run(String kind)async{
 if(busy)return;
 final writing=kind=='chat'||kind=='review';
 final controller=chat?draft:work;
 if(writing&&controller.text.trim().isEmpty)return;
 setState((){busy=true;error=null;});
 try{
 final Data r=await widget.h.request('mentor',{'kind':kind,'consent':consent,if(writing)'text':controller.text.trim(),if(kind=='grade')...{'revision':state!['revision'],'answers':[for(int i=0;i<3;i++)answers[i]]}});
 if(!mounted)return;
 setState((){
 state=r;
 if(writing)controller.clear();
 if(kind=='grade'||kind=='lesson')answers.clear();
 });
 if(kind=='review')await widget.h.load();
 if(mounted&&scroll.hasClients)scroll.jumpTo(0);
 }catch(e){
 if(mounted)setState(()=>error=e is HubError?e.message:'Could not reach the mentor. Try again.');
 }finally{if(mounted)setState(()=>busy=false);}
 }
 Widget input(TextEditingController controller,String hint,String label,String kind)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
 TextField(controller:controller,enabled:!busy,minLines:2,maxLines:6,maxLength:1800,decoration:InputDecoration(labelText:hint,border:const OutlineInputBorder())),
 FilledButton(onPressed:canAsk?()=>run(kind):null,child:Text(label)),
 ]);
 bool get canAsk=>consent&&!busy&&state?['ready']==true&&state!['remaining']>0;
 Widget bubble(String text,bool mine)=>Container(
 margin:EdgeInsets.only(bottom:12,left:mine?30:0,right:mine?0:30),
 padding:const EdgeInsets.all(16),
 decoration:BoxDecoration(color:mine?_blue:_paper,borderRadius:BorderRadius.only(topLeft:Radius.circular(mine?18:0),topRight:Radius.circular(mine?0:18),bottomLeft:const Radius.circular(18),bottomRight:const Radius.circular(18))),
 child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Row(children:[Icon(mine?Icons.square:Icons.circle,color:mine?_gold:_red,size:14),const SizedBox(width:8),Text(mine?'You':'AI mentor',style:TextStyle(fontWeight:FontWeight.w800,color:mine?Colors.white:_ink))]),const SizedBox(height:8),
 SelectableText(text,style:TextStyle(height:1.45,color:mine?Colors.white:_ink))]));

 @override
 Widget build(BuildContext c){
 final s=state;
 final int stage=s?['stage']??0;
 final Data? lesson=s?['lesson'];
 final progress=List<Data>.from(s?['progress']??[]);
 final history=List<Data>.from(s?['history']??[]);
 final Data? profile=widget.h.path?['profile'];
 final finished=stage>=5;
 final tabs=['My path','Mentor chat'];
 return Scaffold(appBar:AppBar(title:const Text('Career studio'),actions:[IconButton(onPressed:busy?null:()=>run('view'),icon:const Icon(Icons.refresh))]),
 body:SafeArea(child:ListView(controller:scroll,padding:const EdgeInsets.all(18),children:[
 _hero('CAREER STUDIO   /   ${finished?5:stage+1} OF 5',finished?'Ready to apply':_steps[stage],profile?['goal']??'Set your career goal',stage),
 _space,
 if(s?['needsPlan']==true)const Text('Create your roadmap first.'),
 if(s!=null&&s['stage']!=null)...[
 Wrap(spacing:10,children:[for(int i=0;i<2;i++)ChoiceChip(label:Text(tabs[i]),selected:i==(chat?1:0),onSelected:busy?null:(_)=>setState(()=>chat=i==1))]),
 if(s['ready']!=true)...[
 _space,const Text('AI mentoring is offline. Use the practice guide below or continue your roadmap.'),
 ]else ...[
 if(!consent)CheckboxListTile(contentPadding:EdgeInsets.zero,value:consent,onChanged:(v)=>setState(()=>consent=v==true),title:const Text('Use Gemini for this session'),subtitle:const Text('Share your learning profile, plan, assessments, submitted work and recent mentor messages. Leave out private details. Recent work and chats are saved. AI feedback can be wrong.')),
 Text('${s["remaining"]} AI requests left today · resets at midnight IST'),
 ],
 _space,
 if(chat)...[
 if(history.isEmpty)bubble('Ask for an example, help with a weak skill or a practice interview. Your plan guides the conversation.',false),
 if(s['ready']==true)input(draft,'Ask your mentor','Send','chat'),
 for(final pair in history.reversed)...[bubble(pair['ask'],true),bubble(pair['answer'],false)],
 ]else ...[
 if(progress.isNotEmpty)...[
 Text(progress.last['review']['pass']?'Review passed':'Try one revision',style:_bold),
 SelectableText(progress.last['review']['feedback']),_space,
 Text('Next step · ${progress.last["review"]["next"]}'),_space,
 ],
 if(lesson==null)...[
 if(!finished&&s['ready']==true)FilledButton.icon(onPressed:canAsk?()=>run('lesson'):null,icon:const Icon(Icons.auto_awesome),label:const Text('Create my lesson')),
 if(finished)const Text('Keep practising interviews in Mentor chat. Track applications and follow up with employers. Hiring decisions stay with the employer.'),
 for(int i=0;i<_steps.length;i++)Card(child:ExpansionTile(
 initiallyExpanded:i==stage,
 leading:Icon(i<stage?Icons.check_circle:Icons.circle_outlined,color:i<stage?Colors.green:null),title:Text(_steps[i]),
 children:[Padding(padding:const EdgeInsets.all(16),child:Text([
 'Compare two job descriptions for ${profile?["goal"]}. Mark each skill as independent, guided or new. Choose the biggest gap.',
 'Use your preferred format, ${profile?["rank"]?[0]}, to study one gap. Reproduce the example without notes and explain where you got stuck.',
 'Build a small project for a real problem. Document your choices, a measurable result and a way to reproduce it. Invite a peer to review it.',
 'Record a short answer about a project setback. Cover the situation, your action, the result and one lesson. Practise a technical follow-up with a peer.',
 'Choose a suitable vacancy. Match each requirement to evidence, tailor your CV and submit directly. Save the application date and schedule a follow-up.',
 ][i])),
 for(final entry in progress.where((p)=>p['stage']==i))ListTile(title:Text(entry['work']),subtitle:Text(entry['review']['feedback'])),
 ])),
 ]else ...[
 Text(lesson['title'],style:_bold),_space,SelectableText(lesson['lesson']),_space,
 const Text('Knowledge check',style:_bold),
 const Text('Score at least 2 out of 3 to unlock the assignment.'),
 if(lesson['score']!=null)Text('Last score · ${lesson["score"]}/3'),
 for(int i=0;i<3;i++)...[
 _space,Text('${i+1}. ${lesson["quiz"][i]["question"]}',style:const TextStyle(fontWeight:FontWeight.bold)),
 if(lesson['passed']!=true)for(int j=0;j<4;j++)OutlinedButton.icon(
 icon:Icon(answers[i]==j?Icons.radio_button_checked:Icons.radio_button_unchecked),
 onPressed:busy?null:()=>setState(()=>answers[i]=j),label:Text(lesson['quiz'][i]['choices'][j])),
 if(lesson['feedback']!=null)Text('${lesson["feedback"][i]["correct"]?"Correct":"Review"} · ${lesson["feedback"][i]["why"]}'),
 ],
 _space,
 if(lesson['passed']!=true)FilledButton(onPressed:busy||answers.length!=3?null:()=>run('grade'),child:const Text('Check answers'))
 else ...[
 const Text('Your assignment',style:_bold),SelectableText(lesson['challenge']),_space,
 Text('Review criteria · ${lesson["rubric"]}'),_space,
 input(work,'Describe what you did','Submit for review','review'),
 ],
 ],
 ],
 ],
 if(busy)const LinearProgressIndicator(),
 if(error!=null)...[Text(error!),TextButton(onPressed:()=>run('view'),child:const Text('Reload progress'))],
 ])));
 }
}
