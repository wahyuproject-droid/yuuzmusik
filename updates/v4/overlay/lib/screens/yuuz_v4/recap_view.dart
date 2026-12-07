import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:streambeats/services/yuuz_recap_recorder.dart';
import 'package:streambeats/blocs/history/cubit/history_cubit.dart';
import 'package:streambeats/utils/load_image.dart';

class _Song {
  _Song(this.title,this.artist,this.cover);
  final String title,artist;
  String cover;
  int ms=0;
  final sessions=<String,int>{};
  int get listens=>sessions.values.where((ms)=>ms>=30000).length;
}
class YuuzRecapView extends StatefulWidget {
  const YuuzRecapView({super.key});
  @override State<YuuzRecapView> createState()=>_YuuzRecapViewState();
}
class _YuuzRecapViewState extends State<YuuzRecapView> {
  late Future<List<Map<String,dynamic>>> data=YuuzRecapRecorder.instance.read();
  @override Widget build(BuildContext context)=>FutureBuilder<List<Map<String,dynamic>>>(
    future:data,builder:(context,snapshot){
      if(snapshot.hasError)return Scaffold(appBar:AppBar(title:const Text('Recap')),body:Center(child:TextButton(
        onPressed:()=>setState(()=>data=YuuzRecapRecorder.instance.read()),child:const Text('Gagal membaca statistik. Coba lagi.'))));
      if(!snapshot.hasData)return const Scaffold(body:Center(child:CircularProgressIndicator()));
      final covers=<String,String>{};
      for(final t in context.watch<HistoryCubit>().state.tracks){covers[t.id]=t.thumbnail.urlLow??t.thumbnail.url;}
      return _RecapStory(rows:snapshot.data!,covers:covers);
    });
}
class _RecapStory extends StatefulWidget {
  const _RecapStory({required this.rows,required this.covers});
  final List<Map<String,dynamic>> rows;
  final Map<String,String> covers;
  @override State<_RecapStory> createState()=>_RecapStoryState();
}
class _RecapStoryState extends State<_RecapStory> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController timer;
  final pager=PageController();
  int page=0,range=0;
  bool paused=false;
  static const count=6;
  static const colors=[Color(0xFF183C25),Color(0xFF254B43),Color(0xFF895968),Color(0xFF3C426D),Color(0xFF9C326F),Color(0xFF294733)];
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer=AnimationController(vsync:this,duration:const Duration(seconds:9))
      ..addStatusListener((s){if(s==AnimationStatus.completed&&mounted&&page<count-1)_go(page+1);});
    timer.forward();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state!=AppLifecycleState.resumed){timer.stop();}
    else if(!paused&&timer.value<1){timer.forward();}
  }
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);timer.dispose();pager.dispose();super.dispose();}
  void _go(int i){
    if(i<0||i>=count||i==page||!pager.hasClients)return;
    timer.stop();
    pager.animateToPage(i,duration:const Duration(milliseconds:320),curve:Curves.easeOutCubic);
  }
  void _change(int i){setState(()=>page=i);timer.reset();if(!paused)timer.forward();}
  void _toggle(){setState(()=>paused=!paused);if(paused)timer.stop();else if(timer.value<1)timer.forward();}
  Future<void> _period()async{
    timer.stop();
    final v=await showModalBottomSheet<int>(context:context,builder:(ctx)=>SafeArea(child:Column(
      mainAxisSize:MainAxisSize.min,children:[
        for(final item in [(0,'Tahun ini'),(7,'7 hari terakhir'),(30,'30 hari terakhir')])
          ListTile(title:Text(item.$2),trailing:range==item.$1?const Icon(Icons.check):null,onTap:()=>Navigator.pop(ctx,item.$1))
      ],
    )));
    if(!mounted)return;
    if(v!=null){setState(()=>range=v);if(pager.hasClients)pager.jumpToPage(0);timer.reset();}
    if(!paused&&timer.value<1)timer.forward();
  }
  Widget _art(String cover,double size)=>ClipRRect(borderRadius:BorderRadius.circular(size<60?8:24),
    child:SizedBox(width:size,height:size,child:cover.isEmpty?Container(color:Colors.white12,
      child:Icon(Icons.album_outlined,color:Colors.white54,size:size*.42)):LoadImageCached(imageUrl:cover,fallbackUrl:cover,fit:BoxFit.cover)));
  Widget _heading(String s)=>Text(s,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white70,fontSize:17,fontWeight:FontWeight.w500));
  Widget _big(String s,{double size=42})=>Text(s,textAlign:TextAlign.center,style:TextStyle(
    fontSize:size,color:Colors.white,fontWeight:FontWeight.w800,height:1.12,letterSpacing:-.8));
  Widget _chip(String s)=>Container(padding:const EdgeInsets.symmetric(horizontal:17,vertical:9),
    decoration:BoxDecoration(color:Colors.white10,border:Border.all(color:Colors.white30),borderRadius:BorderRadius.circular(50)),
    child:Text(s,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontSize:13)));
  @override Widget build(BuildContext context){
    final now=DateTime.now();
    final cutoff=YuuzRecapRecorder.dateKey(range==0?DateTime(now.year):DateTime(now.year,now.month,now.day-range+1));
    final end=YuuzRecapRecorder.dateKey(now);
    final songs=<String,_Song>{},artists=<String,int>{},artistArt=<String,String>{},days=<String,int>{};
    int total=0;
    for(final r in widget.rows){
      final day=r['day'],ms=r['ms'];
      if(day is! String||ms is! int||ms<=0||day.compareTo(end)>0)continue;
      days.update(day,(v)=>v+ms,ifAbsent:()=>ms);
      if(day.compareTo(cutoff)<0)continue;
      total+=ms;
      final id=(r['id'] as String?)??(r['title'] as String?)??'unknown';
      final names=(r['artists'] as List? ?? []).whereType<String>().where((v)=>v.isNotEmpty).toList();
      final cover=(r['cover'] as String?)??widget.covers[id]??'';
      final song=songs.putIfAbsent(id,()=>_Song((r['title'] as String?)??'Lagu',names.join(', '),cover));
      if(song.cover.isEmpty&&cover.isNotEmpty)song.cover=cover;
      song.ms+=ms;
      final session=r['session'];
      if(session is String)song.sessions.update(session,(v)=>v+ms,ifAbsent:()=>ms);
      for(final name in names){artists.update(name,(v)=>v+ms,ifAbsent:()=>ms);if(cover.isNotEmpty)artistArt.putIfAbsent(name,()=>cover);}
    }
    final top=songs.values.toList()..sort((a,b)=>b.ms.compareTo(a.ms));
    final people=artists.entries.toList()..sort((a,b)=>b.value.compareTo(a.value));
    int streak=0;
    var day=DateTime(now.year,now.month,now.day);
    if((days[YuuzRecapRecorder.dateKey(day)]??0)<60000)day=DateTime(day.year,day.month,day.day-1);
    while((days[YuuzRecapRecorder.dateKey(day)]??0)>=60000){streak++;day=DateTime(day.year,day.month,day.day-1);}
    final first=top.isEmpty?null:top.first;
    final person=people.isEmpty?null:people.first;
    final period=range==0?now.year.toString():range.toString()+' hari';
    final minutes=(total/60000).floor();
    return Scaffold(backgroundColor:const Color(0xFF080908),body:SafeArea(child:Stack(children:[
      Positioned.fill(child:PageView.builder(controller:pager,itemCount:count,onPageChanged:_change,itemBuilder:(context,i){
        final cover=i==2?(first?.cover??''):i==3?(artistArt[person?.key]??''):'';
        return Container(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomCenter,
          colors:i==4?const [Color(0xFFB84A91),Color(0xFF84245F),Color(0xFF271128)]:[colors[i],Color.lerp(colors[i],Colors.black,.55)!,const Color(0xFF090909)])),
          child:LayoutBuilder(builder:(context,c){
            final size=math.min(240.0,math.min(c.maxWidth*.65,c.maxHeight*.32));
            return GestureDetector(behavior:HitTestBehavior.opaque,
              onTapUp:(d)=>_go(d.localPosition.dx<c.maxWidth*.35?page-1:page+1),
              onLongPressStart:(_){timer.stop();},
              onLongPressEnd:(_){if(!paused&&timer.value<1)timer.forward();},
              onLongPressCancel:(){if(!paused&&timer.value<1)timer.forward();},
              child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(24,92,24,48),
                child:ConstrainedBox(constraints:BoxConstraints(minHeight:math.max(0.0,c.maxHeight-140)),
                  child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.center,children:[
                    if(i==0)...[
                      const Icon(Icons.headphones_rounded,color:Colors.white,size:76),const SizedBox(height:32),
                      _heading('YOUR MUSIC, YOUR YEAR'),const SizedBox(height:14),_big('Recap kamu '+period,size:46),
                      const SizedBox(height:18),_heading('Perjalanan musikmu bersama YuuZMusik'),
                      if(total==0)...[const SizedBox(height:24),_chip('Belum ada data mendengarkan')],
                    ],
                    if(i==1)...[
                      const Icon(Icons.graphic_eq_rounded,color:Colors.white70,size:65),const SizedBox(height:30),
                      _heading('Waktu mendengarkan'),const SizedBox(height:16),
                      _big(minutes.toString(),size:80),_heading('menit'),const SizedBox(height:24),_chip(top.length.toString()+' lagu berbeda'),
                    ],
                    if(i==2)...[
                      _heading('Lagu teratas'),const SizedBox(height:22),_art(cover,size),const SizedBox(height:25),
                      _big(first?.title??'Belum ada lagu',size:28),const SizedBox(height:8),_heading(first?.artist??''),
                      const SizedBox(height:18),_chip(first==null?'Dengarkan musik untuk memulai':first.listens>0?
                        first.listens.toString()+' sesi dengar ≥30 detik':(first.ms/60000).toStringAsFixed(1)+' menit didengarkan'),
                    ],
                    if(i==3)...[
                      _heading('Artis teratas'),const SizedBox(height:22),_art(cover,size),const SizedBox(height:25),
                      _big(person?.key??'Belum ada artis',size:34),const SizedBox(height:18),
                      _chip(((person?.value??0)/60000).toStringAsFixed(1)+' menit'),
                    ],
                    if(i==4)...[
                      const Align(alignment:Alignment.centerLeft,child:Text('5 lagu teratas',style:TextStyle(color:Colors.white,fontSize:30,fontWeight:FontWeight.w800,letterSpacing:-.5))),
                      const SizedBox(height:24),
                      if(top.isEmpty)_chip('Belum ada data'),
                      for(var j=0;j<math.min(5,top.length);j++)Padding(padding:const EdgeInsets.symmetric(vertical:9),
                        child:Row(children:[
                          SizedBox(width:30,child:Text((j+1).toString(),style:const TextStyle(color:Colors.white,fontSize:21,fontWeight:FontWeight.w800))),
                          _art(top[j].cover,54),const SizedBox(width:13),
                          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                            Text(top[j].title,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700,fontSize:16)),
                            Text(top[j].artist,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:13,fontWeight:FontWeight.w500)),
                          ])),
                        ])),
                      const SizedBox(height:18),
                      if(top.isNotEmpty)const Align(alignment:Alignment.centerLeft,child:Text('Diurutkan berdasarkan durasi mendengarkan',style:TextStyle(color:Colors.white70,fontSize:12))),
                    ],
                    if(i==5)...[
                      const Icon(Icons.local_fire_department_outlined,color:Colors.white,size:64),const SizedBox(height:20),
                      _heading('Streak saat ini'),const SizedBox(height:12),_big(streak.toString()+' hari',size:58),
                      const SizedBox(height:20),_chip('Minimal 1 menit mendengarkan per hari'),
                      const SizedBox(height:24),_heading('Perjalanan musikmu berlanjut!'),
                      const SizedBox(height:24),OutlinedButton(onPressed:()=>_go(0),style:OutlinedButton.styleFrom(foregroundColor:Colors.white),
                        child:const Text('Putar ulang')),
                    ],
                  ])),
              ));
          }));
      })),
      Positioned(top:0,left:0,right:0,child:Padding(padding:const EdgeInsets.fromLTRB(14,14,14,0),child:Column(children:[
        AnimatedBuilder(animation:timer,builder:(context,_)=>Row(children:[
          for(var i=0;i<count;i++)Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),child:ClipRRect(
            borderRadius:BorderRadius.circular(9),child:LinearProgressIndicator(value:i<page?1.0:i==page?timer.value:0.0,
              color:Colors.white,backgroundColor:Colors.white24,minHeight:3)))),
        ])),
        const SizedBox(height:8),
        Row(children:[
          const Icon(Icons.headphones_rounded,color:Colors.white,size:20),const SizedBox(width:6),
          Expanded(child:Text('Recap kamu '+period,maxLines:1,overflow:TextOverflow.ellipsis,
            style:const TextStyle(color:Colors.white,fontSize:15,fontWeight:FontWeight.w700))),
          IconButton(tooltip:'Periode',onPressed:_period,icon:const Icon(Icons.calendar_month_outlined,color:Colors.white,size:20)),
          IconButton(tooltip:paused?'Lanjut':'Jeda',onPressed:_toggle,icon:Icon(paused?Icons.play_arrow_rounded:Icons.pause_rounded,color:Colors.white,size:20)),
          IconButton(tooltip:'Tutup',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close,color:Colors.white)),
        ]),
      ]))),
      const Positioned(bottom:12,left:12,right:12,child:Text('YUUZ MUSIK · Statistik sejak fitur recap aktif',
        textAlign:TextAlign.center,style:TextStyle(color:Colors.white54,fontSize:10,letterSpacing:.5))),
    ])));
  }
}
