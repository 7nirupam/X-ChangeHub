import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/growth.dart';

class Operations extends StatefulWidget {
  final Future<Data> Function(String,[Data]) request;
  const Operations(this.request,{super.key});
  @override
  State<Operations> createState()=>_OperationsState();
}

class _OperationsState extends State<Operations>{
  int window=15;
  late Future<Data> result;
  Future<Data> read()=>widget.request('operations',{'minutes':window});
  @override
  void initState(){super.initState();result=read();}
  void reload(int minutes)=>setState((){window=minutes;result=read();});
  String time(String value)=>DateFormat('d MMM, HH:mm').format(DateTime.parse(value).toLocal());
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Operations'),actions:[
      IconButton(tooltip:'Refresh metrics',onPressed:()=>reload(window),icon:const Icon(Icons.refresh))]),
    body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:740),
      child:ListView(padding:const EdgeInsets.all(16),children:[
        SegmentedButton<int>(segments:const [ButtonSegment(value:15,label:Text('15 minutes')),ButtonSegment(value:1440,label:Text('24 hours'))],selected:{window},onSelectionChanged:(v)=>reload(v.first)),
        const SizedBox(height:18),
        FutureBuilder<Data>(future:result,builder:(c,s){
          if(s.connectionState!=ConnectionState.done)return const LinearProgressIndicator();
          if(s.hasError||!s.hasData)return OutlinedButton(onPressed:()=>reload(window),child:const Text('Metrics unavailable · Retry'));
          final d=s.data!;
          final rows=List<Data>.from(d['services']);
          final total=rows.fold<int>(0,(n,r)=>n+(r['requests'] as int));
          final failures=rows.fold<int>(0,(n,r)=>n+(r['errors'] as int));
          return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:const Color(0xff242054),borderRadius:BorderRadius.circular(22)),
             child:DefaultTextStyle(style:const TextStyle(color:Colors.white),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('SUPABASE    /    ${time(d["at"])}'),
              const SizedBox(height:16),
              Text(total==0?'No traffic recorded':'$total requests',style:const TextStyle(fontWeight:FontWeight.w700,fontSize:27)),
              if(total>0)Text('$failures server errors · ${(100*failures/total).toStringAsFixed(1)}%'),
              const Divider(height:28,color:Colors.white30),
              Text('Database · ${(d["bytes"]/1048576).toStringAsFixed(1)} MiB'),
              Text('${d["connections"]} database connections now'),
             ]))),
            const SizedBox(height:16),
            if(failures>0)Text('Review services with 5xx responses',style:TextStyle(color:Theme.of(c).colorScheme.error,fontWeight:FontWeight.bold)),
            for(final r in rows)Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[Expanded(child:Text(r['service'],style:Theme.of(c).textTheme.titleMedium)),if(r['errors']>0)Icon(Icons.warning_amber_rounded,color:Theme.of(c).colorScheme.error)]),
              Text('${r["requests"]} requests · ${r["errors"]} server errors'),
              Text('${r["limited"]} rate limited · ${r["rejected"]} other 4xx'),
              Text('${r["average"]} ms average · ${r["peak"]} ms peak'),
              if(r['service']=='AI generation')Text('Reported tokens · ${r["inputs"]} in / ${r["outputs"]} out'),
              Text('Last seen · ${time(r["latest"])}',style:Theme.of(c).textTheme.bodySmall)
            ]))),
            const Text('Only services with recorded traffic appear. Missing data can mean inactivity or a reporting failure. Video access measures server requests, not call quality.'),
          ]);
        })
      ]))));
}
