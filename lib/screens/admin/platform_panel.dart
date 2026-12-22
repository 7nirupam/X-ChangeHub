import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/growth.dart';

double inferenceCost(Data u)=>((u['inputs']??0)*0.14+((u['free_tokens']??0)+(u['paid_tokens']??0))*0.40)/1000000;

class PlatformPanel extends StatefulWidget{
 final Data snapshot;
 final Future<Data> Function(String,[Data]) request;
 final VoidCallback refresh;
 const PlatformPanel(this.snapshot,this.request,this.refresh,{super.key});
 @override
 State<PlatformPanel> createState()=>_PlatformPanelState();
}
class _PlatformPanelState extends State<PlatformPanel>{
 bool busy=false;
 Future<void> change(String title,String detail,String action,Data args,{bool cap=false})async{
  if(busy)return;
  final form=GlobalKey<FormState>();
  final approved=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
   scrollable:true,title:Text(title),content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
    Text(detail),
    if(cap)TextFormField(initialValue:args['limit'].toString(),keyboardType:TextInputType.number,
      decoration:const InputDecoration(labelText:'Generated tokens per day'),
      validator:(text){final n=int.tryParse(text??'');return n==null||n<0||n>1000000000?'Enter 0 to 1,000,000,000':null;},
      onSaved:(value)=>args['limit']=int.parse(value!))
    ])),actions:[
    TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
    FilledButton(onPressed:(){if(form.currentState!.validate()){form.currentState!.save();Navigator.pop(c,true);}},child:const Text('Confirm'))
   ]));
  if(approved!=true||!mounted||busy)return;
  setState(()=>busy=true);
  try{
   final result=await widget.request(action,args);
   if(!mounted)return;
   ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(result['conflict']==true?'Changed by another admin. Check the latest state.':'Saved to activity history.')));
   widget.refresh();
  }catch(_){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not confirm. Refresh before retrying.')));
  }finally{if(mounted)setState(()=>busy=false);}
 }
 String date(String iso)=>DateFormat('d MMM HH:mm').format(DateTime.parse(iso).toLocal());
 @override
 Widget build(BuildContext context){
 final d=widget.snapshot;
 final Data policy=d['policy'],u=d['usage'],calls=d['calls'];
 final events=List<Data>.from(d['incidents']);
 final open=events.where((e)=>e['resolved']==null).length;
 final cap=policy['daily_limit'] as int;
 final used=(u['charged']??0) as int;
 final week=List<Data>.from(d['week']);
 final style=Theme.of(context).textTheme.titleMedium;
 return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  if(busy)const LinearProgressIndicator(),
  Card(child:ExpansionTile(initiallyExpanded:open>0,title:Text('Incidents · $open open'),
    children:[if(events.isEmpty)const ListTile(title:Text('No incidents recorded')),
      for(final e in events)ListTile(title:Text(e['service']),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text("${e['resolved']!=null?'Resolved':e['acknowledged']!=null?'Acknowledged':'Open'} · Last signal ${date(e['last_seen'])}"),
        if(e['resolved']==null)Wrap(children:[for(final a in [if(e['acknowledged']==null)'acknowledge','resolve'])
         TextButton(onPressed:busy?null:()=>change(a=='resolve'?'Resolve incident?':'Acknowledge incident?',e['service'],a,{'target':e['id']}),child:Text(a=='resolve'?'Resolve':'Acknowledge'))])
      ]))
    ])),
  Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('AI usage · Today in India',style:style),
    Text("${u['free_tokens']??0} free · ${u['paid_tokens']??0} premium output tokens"),
    Text("${u['inputs']??0} input tokens · ${u['resets']??0} admin resets"),
    Text('Estimated USD \$${inferenceCost(u).toStringAsFixed(5)} today'),
    Text('7 days · USD \$${week.fold<double>(0,(v,row)=>v+inferenceCost(row)).toStringAsFixed(5)}'),
    const Text('Standard rates before caching. Excludes missing provider usage.'),
    const Divider(),
    Text(cap==0?'No platform output cap':'$used of $cap tokens used or reserved'),
    if(cap>0)LinearProgressIndicator(value:(used/cap).clamp(0,1)),
    TextButton(onPressed:busy?null:()=>change('Set platform cap','Limits generated tokens across both plans. Resets at midnight IST. Zero removes this cap. Input costs still apply.','policy',{'target':'dailyLimit','revision':policy['revision'],'limit':cap},cap:true),child:const Text('Edit daily cap'))
  ]))),
  if(calls['attempts']!=null)Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Text('Call quality · Opt-in reports',style:style),
   Text("${calls['joined']} of ${calls['attempts']} joined · ${calls['rejoins']} rejoins"),
   Text("Mean join ${calls['joinMs']??'—'} ms · ${calls['seconds']} s reported"),
   Text("Mean worst-direction loss ${calls['loss']??'—'}% · Network delay ${calls['delay']??'—'} ms"),
   const Text('Device estimates. Reports may be incomplete.')
  ]))),
  Card(child:ExpansionTile(title:const Text('Emergency controls'),subtitle:Text(policy['ai']&&policy['checkout']?'Services enabled':'Some services paused'),children:[
    for(final entry in {'ai':'AI generation','checkout':'New checkouts'}.entries)
    SwitchListTile(title:Text(entry.value),value:policy[entry.key],onChanged:busy?null:(v)=>change("${v?'Enable':'Pause'} ${entry.value}?",'Applies to all members. Existing requests and payment confirmations can finish.','policy',{'revision':policy['revision'],'target':entry.key,'enabled':v}))
  ]))
 ]);
 }
}
