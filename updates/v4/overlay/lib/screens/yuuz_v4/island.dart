import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:streambeats/blocs/lyrics/lyrics_cubit.dart';
import 'package:streambeats/blocs/media_player/streambeats_player_cubit.dart';

const _channel=MethodChannel('yuuzmusik/island');
final _enabled=ValueNotifier(false);
final _preset=ValueNotifier(0);
final _size=ValueNotifier(1.0);
const _colors=[0xFF111111,0xFF263128,0xFF193B13,0xFF303030,0xFF161D29,0xFF30223A];
const _names=['Classic','Glass','Neon','Minimal','Capsule','Compact'];

class YuuzIslandSettings extends StatefulWidget {
  const YuuzIslandSettings({super.key});
  @override State<YuuzIslandSettings> createState()=>_YuuzIslandSettingsState();
}
class _YuuzIslandSettingsState extends State<YuuzIslandSettings> {
  String message='';
  Future<void> toggle(bool value) async {
    if(!Platform.isAndroid)return;
    try {
      if(value && await _channel.invokeMethod<bool>('allowed')!=true) {
        await _channel.invokeMethod('permission');
        if(mounted)setState(()=>message='Izinkan tampil di atas aplikasi lain, lalu aktifkan sakelar kembali.');
        return;
      }
      _enabled.value=value;
      if(!value)await _channel.invokeMethod('hide');
      if(mounted)setState(()=>message=value?'Aktif saat YuuZMusik berada di latar dan ada lagu.':'Dinonaktifkan.');
    } catch (_) {if(mounted)setState(()=>message='Overlay tidak didukung perangkat ini.');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Dynamic Island')),body:ListView(padding:const EdgeInsets.all(20),children:[
    ValueListenableBuilder<bool>(valueListenable:_enabled,builder:(_,v,__)=>SwitchListTile(title:const Text('Tampil di atas aplikasi lain'),subtitle:const Text('Opsional, Android 8+. Tidak membaca isi aplikasi lain.'),value:v,onChanged:Platform.isAndroid?toggle:null)),
    if(message.isNotEmpty)Text(message),
    const SizedBox(height:20),
    ValueListenableBuilder<int>(valueListenable:_preset,builder:(_,v,__)=>Wrap(spacing:8,children:[for(var i=0;i<_names.length;i++)ChoiceChip(label:Text(_names[i]),selected:v==i,onSelected:(_)=>_preset.value=i)])),
    ValueListenableBuilder<double>(valueListenable:_size,builder:(_,v,__)=>Slider(value:v,min:.8,max:1.2,onChanged:(n)=>_size.value=n)),
    const Text('Ketuk pulau untuk membuka kontrol. Geser bagian judul untuk memindahkan posisi. Pengaturan aktif untuk sesi ini.'),
  ]));
}

class YuuzIslandHost extends StatefulWidget {
  final Widget child;
  const YuuzIslandHost({super.key,required this.child});
  @override State<YuuzIslandHost> createState()=>_YuuzIslandHostState();
}
class _YuuzIslandHostState extends State<YuuzIslandHost> with WidgetsBindingObserver {
  Timer? timer;
  bool background=false;
  bool sending=false;
  @override void initState(){
    super.initState();
    if(!Platform.isAndroid)return;
    WidgetsBinding.instance.addObserver(this);
    _enabled.addListener(sync);
    _channel.setMethodCallHandler((call) async {
      if(!mounted)return;
      final player=context.read<StreamBeatsPlayerCubit>().streambeatsPlayer;
      switch(call.method){
        case 'toggle': if(player.engine.playing){await player.pause();}else{await player.play();}break;
        case 'next': await player.skipToNext();break;
        case 'previous': await player.skipToPrevious();break;
        case 'dismiss': _enabled.value=false;break;
      }
    });
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    background=state==AppLifecycleState.paused||state==AppLifecycleState.hidden;
    timer?.cancel();
    if(background)timer=Timer.periodic(const Duration(milliseconds:650),(_)=>sync());
    sync();
  }
  Future<void> sync() async {
    if(!Platform.isAndroid||!mounted||sending)return;
    sending=true;
    try {
      if(!background||!_enabled.value){await _channel.invokeMethod('hide');return;}
      final player=context.read<StreamBeatsPlayerCubit>().streambeatsPlayer;
      final track=player.currentTrackInfo;
      final total=player.engine.duration.inMilliseconds;
      if(track.id.isEmpty||track.id=='Null'||total<=0){await _channel.invokeMethod('hide');return;}
      final lyrics=context.read<LyricsCubit>().state;
      final pos=player.engine.position;
      var line='';
      if(lyrics.track.id==track.id){
        final adjusted=pos+Duration(milliseconds:lyrics.lyrics.offset??0);
        for(final l in lyrics.lyrics.parsedLyrics?.lyrics??[]){
          if(l.start>adjusted)break;
          line=l.text;
        }
      }
      await _channel.invokeMethod('update',{'title':track.title,'artist':track.artists.map((a)=>a.name).join(', '),'lyric':line,'playing':player.engine.playing,'progress':(pos.inMilliseconds/total*1000).round().clamp(0,1000),'color':_colors[_preset.value],'size':_size.value});
    }catch(_){/* Overlay failure must not interrupt audio. */}
    finally{sending=false;}
  }
  @override void dispose(){
    timer?.cancel();
    if(Platform.isAndroid){
      WidgetsBinding.instance.removeObserver(this);_enabled.removeListener(sync);
      _channel.setMethodCallHandler(null);unawaited(_channel.invokeMethod('hide').catchError((_)=>null));
    }
    super.dispose();
  }
  @override Widget build(BuildContext context)=>widget.child;
}
