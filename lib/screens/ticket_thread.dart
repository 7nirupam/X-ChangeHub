import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/growth.dart';

class TicketThread extends StatefulWidget {
  const TicketThread({super.key, required this.fetch});
  final Future<dynamic> Function(int) fetch;
  @override
  State<TicketThread> createState() => _TicketThreadState();
}

class _TicketThreadState extends State<TicketThread> {
  int offset=0;
  late Future<dynamic> result=widget.fetch(0);
  void load(int next)=>setState((){
    offset=next;
    result=widget.fetch(next);
  });

  @override
  Widget build(BuildContext context)=>FutureBuilder<dynamic>(
    future:result,
    builder:(context,snapshot){
      if(snapshot.hasError) return TextButton(onPressed:()=>load(offset),child:const Text('Retry conversation'));
      if(snapshot.connectionState!=ConnectionState.done) return const LinearProgressIndicator();
      final rows=List<Data>.from(snapshot.data['messages']??[]);
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(rows.length>25) TextButton(onPressed:()=>load(offset+25),child:const Text('Older messages')),
        for(final row in rows.take(25).toList().reversed)...[
          const Divider(),
          Text('${row["staff"] ? "Support team":"Member"} · ${DateFormat.yMMMd().add_jm().format(DateTime.parse(row["sent"]).toLocal())}',style:Theme.of(context).textTheme.labelMedium),
          SelectableText(row['body']),
        ],
        if(offset>0) TextButton(onPressed:()=>load(offset-25),child:const Text('Newer messages')),
      ]);
    },
  );
}
