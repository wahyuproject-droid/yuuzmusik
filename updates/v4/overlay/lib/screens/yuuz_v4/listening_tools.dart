import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:streambeats/blocs/lyrics/lyrics_cubit.dart';
import 'package:streambeats/blocs/media_player/streambeats_player_cubit.dart';
import 'package:streambeats/utils/load_image.dart';

String yuuzCurrentLine(LyricsState state,String id,Duration position) {
  if(state.track.id!=id)return '';
  final adjusted=position+Duration(milliseconds:state.lyrics.offset??0);
  for(final line in (state.lyrics.parsedLyrics?.lyrics??[]).reversed){
    if(line.start<=adjusted)return line.text;
  }
  return '';
}

class YuuzAndroidSurface {
  static const channel=MethodChannel('yuuzmusik/surfaces');
  static Future<T?> call<T>(String name,[Object? args])async{
    if(!Platform.isAndroid)return null;
    try{return await channel.invokeMethod<T>(name,args);}catch(_){return null;}
  }
  static Future<void> publish(String title,String artist,String line,bool playing)async{
    await call<void>('publish',{'title':title,'artist':artist,'line':line,'playing':playing});
  }
}

class YuuzSurfaceSettings extends StatefulWidget {
  const YuuzSurfaceSettings({super.key});
  @override State<YuuzSurfaceSettings> createState()=>_YuuzSurfaceSettingsState();
}
class _YuuzSurfaceSettingsState extends State<YuuzSurfaceSettings> {
  bool enabled=false,busy=true;
  @override void initState(){super.initState();_load();}
  Future<void> _load()async{
    final v=await YuuzAndroidSurface.call<bool>('lyricsEnabled')??false;
    if(mounted)setState((){enabled=v;busy=false;});
  }
  Future<void> _toggle(bool v)async{
    setState(()=>busy=true);
    final result=await YuuzAndroidSurface.call<bool>('setLyricsEnabled',v);
    if(!mounted)return;
    setState((){enabled=result??false;busy=false;});
    if(v&&!enabled)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Izinkan notifikasi Android lalu aktifkan kembali.')));
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Widget & Layar Kunci')),
    body:ListView(padding:const EdgeInsets.all(20),children:[
      const Icon(Icons.widgets_outlined,size:52,color:Color(0xFFB6FF00)),
      const SizedBox(height:16),
      SwitchListTile(title:const Text('Lirik layar kunci'),subtitle:const Text('Tampilkan baris lirik aktif pada notifikasi. Isi dapat terlihat oleh orang lain saat HP terkunci.'),
        value:enabled,onChanged:busy||!Platform.isAndroid?null:_toggle),
      const Padding(padding:EdgeInsets.all(12),child:Text('Android harus mengizinkan notifikasi pada layar kunci. Beberapa perangkat menyembunyikan atau membatasi pembaruan lirik.')),
      const Divider(),
      const ListTile(leading:Icon(Icons.home_outlined),title:Text('Widget layar utama'),subtitle:Text('Sampul ringkas berupa ikon, judul, artis, lirik dan kontrol musik.')),
      FilledButton.icon(onPressed:!Platform.isAndroid?null:()async{
        final ok=await YuuzAndroidSurface.call<bool>('pinWidget');
        if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(ok==true?'Konfirmasi widget di launcher.':'Tekan lama layar utama → Widget → YuuZMusik.')));
      },icon:const Icon(Icons.add),label:const Text('Tambahkan widget')),
      const Text('Jika launcher tidak mendukung pin langsung, tambahkan widget secara manual. Data live tersedia selama pemutar aktif.'),
    ]));
}

class YuuzAlarmView extends StatefulWidget {
  const YuuzAlarmView({super.key});
  @override State<YuuzAlarmView> createState()=>_YuuzAlarmViewState();
}
class _YuuzAlarmViewState extends State<YuuzAlarmView> {
  TimeOfDay time=const TimeOfDay(hour:7,minute:0);
  bool vibrate=true;
  String? tone;
  bool busy=false;
  Future<void> pick()async{
    final uri=await YuuzAndroidSurface.call<String>('pickAlarmAudio');
    if(mounted&&uri!=null)setState(()=>tone=uri);
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Alarm Musik')),
    body:ListView(padding:const EdgeInsets.all(22),children:[
      const Icon(Icons.alarm_rounded,size:54,color:Color(0xFFB6FF00)),
      const SizedBox(height:22),
      Center(child:Text(time.format(context),style:const TextStyle(fontSize:56,fontWeight:FontWeight.w200))),
      Center(child:TextButton(onPressed:()async{final v=await showTimePicker(context:context,initialTime:time);if(v!=null&&mounted)setState(()=>time=v);},child:const Text('Ubah waktu'))),
      ListTile(leading:const Icon(Icons.library_music_outlined),title:Text(tone==null?'Nada alarm bawaan':'Audio lokal dipilih'),subtitle:const Text('Pilih file audio milikmu'),onTap:busy||!Platform.isAndroid?null:pick),
      if(tone!=null)TextButton(onPressed:()=>setState(()=>tone=null),child:const Text('Gunakan nada bawaan')),
      SwitchListTile(title:const Text('Getar'),value:vibrate,onChanged:(v)=>setState(()=>vibrate=v)),
      FilledButton.icon(onPressed:busy||!Platform.isAndroid?null:()async{
        setState(()=>busy=true);
        final ok=await YuuzAndroidSurface.call<bool>('setAlarm',{'hour':time.hour,'minute':time.minute,'vibrate':vibrate,'tone':tone});
        if(!mounted)return;
        setState(()=>busy=false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(ok==true?'Konfirmasi waktu dan suara di aplikasi Jam.':'Aplikasi Jam tidak mendukung pengaturan ini.')));
      },icon:const Icon(Icons.check),label:const Text('Atur alarm di aplikasi Jam')),
      const SizedBox(height:12),
      const Text('Alarm ditangani aplikasi Jam Android agar tetap bekerja saat YuuZMusik ditutup. Dukungan file audio bergantung pada aplikasi Jam; pilih ulang suara di sana jika diperlukan. Lagu streaming tidak dijadikan alarm.'),
    ]));
}

class YuuzAmbientView extends StatefulWidget {
  const YuuzAmbientView({super.key});
  @override State<YuuzAmbientView> createState()=>_YuuzAmbientViewState();
}
class _YuuzAmbientViewState extends State<YuuzAmbientView> {
  Timer? timer;
  bool dim=true;
  @override void initState(){super.initState();timer=Timer.periodic(const Duration(milliseconds:500),(_){if(mounted)setState((){});});}
  @override void dispose(){timer?.cancel();super.dispose();}
  @override Widget build(BuildContext context){
    final player=context.read<StreamBeatsPlayerCubit>().streambeatsPlayer;
    final track=player.currentTrackInfo;
    final playing=player.engine.playing;
    final line=yuuzCurrentLine(context.watch<LyricsCubit>().state,track.id,player.engine.position);
    final now=DateTime.now();
    final clock=now.hour.toString().padLeft(2,'0')+':'+now.minute.toString().padLeft(2,'0');
    final total=player.engine.duration.inMilliseconds;
    final progress=total>0?(player.engine.position.inMilliseconds/total).clamp(0.0,1.0).toDouble():0.0;
    return Scaffold(backgroundColor:const Color(0xFF030503),body:SafeArea(child:Stack(children:[
      if(!dim&&track.id!='Null')Positioned.fill(child:Opacity(opacity:.22,child:LoadImageCached(imageUrl:track.thumbnail.urlLow??track.thumbnail.url,fallbackUrl:track.thumbnail.url,fit:BoxFit.cover))),
      ListView(padding:const EdgeInsets.all(22),children:[
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
          IconButton(tooltip:'Tutup',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close,color:Colors.white70)),
          const Text('A M B I E N T',style:TextStyle(color:Colors.white54,fontSize:12)),
          IconButton(tooltip:'Ubah latar',onPressed:()=>setState(()=>dim=!dim),icon:Icon(dim?Icons.dark_mode:Icons.wallpaper,color:Colors.white70)),
        ]),
        const SizedBox(height:22),
        Center(child:Text(clock,style:const TextStyle(color:Colors.white70,fontSize:64,fontWeight:FontWeight.w200))),
        const SizedBox(height:20),
        if(track.id!='Null')Center(child:ClipRRect(borderRadius:BorderRadius.circular(22),child:SizedBox(width:150,height:150,child:LoadImageCached(imageUrl:track.thumbnail.urlLow??track.thumbnail.url,fallbackUrl:track.thumbnail.url,fit:BoxFit.cover)))),
        const SizedBox(height:22),
        Text(track.id=='Null'?'Belum ada lagu':track.title,textAlign:TextAlign.center,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w700)),
        Text(track.artists.map((a)=>a.name).join(', '),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white54)),
        const SizedBox(height:26),
        AnimatedSwitcher(duration:const Duration(milliseconds:280),child:Text(line.isEmpty?'Lirik belum tersedia':line,key:ValueKey(line),textAlign:TextAlign.center,style:const TextStyle(color:Color(0xFFB6FF00),fontSize:23,fontWeight:FontWeight.w600))),
        const SizedBox(height:26),
        LinearProgressIndicator(value:progress,color:Colors.white70,backgroundColor:Colors.white12,minHeight:3),
        Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
          IconButton(onPressed:()=>player.skipToPrevious(),icon:const Icon(Icons.skip_previous_rounded,color:Colors.white)),
          IconButton(onPressed:()async{if(playing){await player.pause();}else{await player.play();}if(mounted)setState((){});},icon:Icon(playing?Icons.pause_rounded:Icons.play_arrow_rounded,color:Colors.white,size:40)),
          IconButton(onPressed:()=>player.skipToNext(),icon:const Icon(Icons.skip_next_rounded,color:Colors.white)),
        ]),
      ]),
    ])));
  }
}
