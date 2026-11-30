import 'package:flutter/material.dart';
import 'package:streambeats/services/yuuz_recap_recorder.dart';

class YuuzRecapView extends StatefulWidget {
  const YuuzRecapView({super.key});
  @override State<YuuzRecapView> createState() => _YuuzRecapViewState();
}
class _YuuzRecapViewState extends State<YuuzRecapView> {
  late Future<List<Map<String,dynamic>>> data = YuuzRecapRecorder.instance.read();
  int range = 7;
  static const lime = Color(0xFFB6FF00);
  @override Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0D110D),
    appBar: AppBar(title: const Text('Recap & Streak'), actions: [
      IconButton(onPressed: () => setState(() {data = YuuzRecapRecorder.instance.read();}), icon: const Icon(Icons.refresh)),
    ]),
    body: FutureBuilder<List<Map<String,dynamic>>>(future: data, builder: (context,snapshot) {
      if (snapshot.hasError) return const Center(child: Text('Tidak dapat membaca statistik.'));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final rows = snapshot.data!;
      final now = DateTime.now();
      final cutoff = YuuzRecapRecorder.dateKey(DateTime(now.year,now.month,now.day-range+1));
      final days = <String,int>{}, songs = <String,int>{}, artists = <String,int>{};
      var total = 0;
      for (final r in rows) {
        final day = r['day'] as String;
        final ms = r['ms'] as int;
        days.update(day,(v)=>v+ms,ifAbsent:()=>ms);
        if (day.compareTo(cutoff)<0) continue;
        total += ms;
        final song = (r['title'] as String?) ?? 'Lagu';
        songs.update(song,(v)=>v+ms,ifAbsent:()=>ms);
        for (final a in (r['artists'] as List? ?? [])) {
          if (a is String && a.isNotEmpty) artists.update(a,(v)=>v+ms,ifAbsent:()=>ms);
        }
      }
      int streak=0;
      var d=DateTime(now.year,now.month,now.day);
      if ((days[YuuzRecapRecorder.dateKey(d)]??0)<60000) d=DateTime(d.year,d.month,d.day-1);
      while ((days[YuuzRecapRecorder.dateKey(d)]??0)>=60000) {
        streak++; d=DateTime(d.year,d.month,d.day-1);
      }
      final tops=songs.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));
      final people=artists.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));
      return ListView(padding: const EdgeInsets.all(20), children:[
        const Text('YOUR LISTENING STORY',style: TextStyle(color:lime,letterSpacing:2,fontWeight:FontWeight.bold)),
        const SizedBox(height:16),
        Wrap(spacing:8,children:[for(final n in [7,30,365]) ChoiceChip(label:Text(n.toString()+' hari'), selected:range==n,onSelected:(_)=>setState(()=>range=n))]),
        const SizedBox(height:12),
        _card('Menit mendengarkan',(total/60000).floor().toString(),Icons.headphones),
        _card('Streak harian',streak.toString()+' hari',Icons.local_fire_department),
        const Text('Streak dihitung jika mendengarkan minimal satu menit per hari. Data durasi dicatat mulai versi ini.',style:TextStyle(color:Colors.white60,fontSize:12)),
        const SizedBox(height:22),
        _card('Lagu teratas',tops.isEmpty?'Belum ada data':tops.first.key,Icons.music_note),
        _card('Artis teratas',people.isEmpty?'Belum ada data':people.first.key,Icons.person),
        const SizedBox(height:18),
        const Text('Top 5 lagu',style:TextStyle(fontWeight:FontWeight.bold,fontSize:20)),
        for(final entry in tops.take(5)) ListTile(title:Text(entry.key),trailing:Text((entry.value/60000).toStringAsFixed(1)+' mnt')),
      ]);
    }),
  );
  Widget _card(String label,String value,IconData icon)=> Container(
    margin:const EdgeInsets.only(bottom:12),padding:const EdgeInsets.all(22),
    decoration:BoxDecoration(color:const Color(0xFF192019),borderRadius:BorderRadius.circular(24),border:Border.all(color:Colors.white12)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Icon(icon,color:lime),const SizedBox(height:12),Text(label,style:const TextStyle(color:Colors.white70)),
      Text(value,style:const TextStyle(fontSize:32,color:Colors.white,fontWeight:FontWeight.w800)),
    ]),
  );
}
