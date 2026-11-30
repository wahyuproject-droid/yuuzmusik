import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:streambeats/blocs/lyrics/lyrics_cubit.dart';
import 'package:streambeats/blocs/media_player/streambeats_player_cubit.dart';
import 'package:streambeats/screens/yuuz_v4/listening_tools.dart';

final _preset = ValueNotifier<int>(0);
final _size = ValueNotifier<double>(1);
const _names = ['Classic','Glass','Neon','Minimal','Capsule','Compact'];
const _colors = [0xFF000000,0xFF101714,0xFF101C0D,0xFF111111,0xFF10151D,0xFF1A121D];

class YuuzIslandSettings extends StatefulWidget {
  const YuuzIslandSettings({super.key});
  @override State<YuuzIslandSettings> createState()=>_YuuzIslandSettingsState();
}
class _YuuzIslandSettingsState extends State<YuuzIslandSettings> with WidgetsBindingObserver {
  bool _outside=false,_busy=false;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);_refresh();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed)_refresh();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  Future<void> _refresh()async{
    final v=await YuuzAndroidSurface.call<bool>('islandEnabled')??false;
    if(mounted)setState(()=>_outside=v);
  }
  Future<void> _toggleOutside(bool v)async{
    setState(()=>_busy=true);
    final enabled=await YuuzAndroidSurface.call<bool>('setIslandEnabled',v)??false;
    if(!mounted)return;
    setState((){_outside=enabled;_busy=false;});
    if(v&&!enabled)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Izinkan tampil di atas aplikasi lain, lalu aktifkan kembali.')));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Dynamic Island')),
    body:ListView(padding:const EdgeInsets.all(20),children:[
      SwitchListTile(title:const Text('Dynamic Island di luar aplikasi'),
        subtitle:const Text('Tetap di tengah atas saat membuka Home atau aplikasi lain. Tidak bisa digeser.'),
        value:_outside,onChanged:_busy?null:_toggleOutside),
      const Text('Izin overlay Android diperlukan. Kapsul tidak membaca aplikasi lain dan disembunyikan saat layar terkunci.'),
      const SizedBox(height:16),const Text('Gaya pulau'),
      ValueListenableBuilder<int>(valueListenable:_preset,builder:(_,v,__)=>Wrap(spacing:8,children:[
        for(var i=0;i<_names.length;i++) ChoiceChip(label:Text(_names[i]),selected:v==i,onSelected:(_)=>_preset.value=i)])),
      const SizedBox(height:16),const Text('Lebar pulau'),
      ValueListenableBuilder<double>(valueListenable:_size,builder:(_,v,__)=>Slider(value:v,min:.8,max:1.2,onChanged:(n)=>_size.value=n)),
      const Text('Ketuk untuk membuka atau menutup lirik. Dynamic Island hanya muncul di luar aplikasi. Ukuran dan gaya berlaku selama sesi ini.'),
    ]));
}

class YuuzIslandHost extends StatefulWidget {
  final Widget child;
  const YuuzIslandHost({super.key,required this.child});
  @override State<YuuzIslandHost> createState()=>_YuuzIslandHostState();
}
class _YuuzIslandHostState extends State<YuuzIslandHost> with WidgetsBindingObserver {
  Timer? _timer;
  bool _active=true;
  String _requestedTrack = '';
  String _lastSurface = '';
  int _surfaceTick = 0;
  bool _islandSending = false;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }
  void _start(){
    _timer?.cancel();
    _timer=Timer.periodic(const Duration(milliseconds: 500),(_){
      if(!mounted)return;
      final player=context.read<StreamBeatsPlayerCubit>().streambeatsPlayer;
      final track=player.currentTrackInfo;
      final id=track.id;
      final playing=player.engine.playing;
      final cubit=context.read<LyricsCubit>();
      if (id.isNotEmpty && id!='Null' && id!=_requestedTrack) {
        _requestedTrack=id;
        if (cubit.state.track.id!=id || cubit.state is LyricsError) {
          unawaited(cubit.getLyrics(track).catchError((_) {}));
        }
      }
      if (++_surfaceTick % 2 == 0) {
        final line = yuuzCurrentLine(cubit.state, id, player.engine.position);
        final title = id=='Null' ? '' : track.title;
        final artist = track.artists.map((a)=>a.name).join(', ');
        final key = [title,artist,line,playing].join('|');
        if (key != _lastSurface) {
          _lastSurface=key;
          unawaited(YuuzAndroidSurface.publish(title,artist,line,playing));
        }
      }
      if (!_active && !_islandSending) {
        _islandSending=true;
        final position=player.engine.position;
        final duration=player.engine.duration.inMilliseconds;
        final progress=duration>0?(position.inMilliseconds/duration*1000).round().clamp(0,1000):0;
        unawaited(YuuzAndroidSurface.call<void>('updateIsland',{
          'title': id.isEmpty||id=='Null'?'':track.title,
          'artist':track.artists.map((a)=>a.name).join(', '),
          'line':yuuzCurrentLine(cubit.state,id,position),
          'playing':playing,'progress':progress,
          'cover':track.thumbnail.urlLow??track.thumbnail.url,
          'color':_colors[_preset.value],'size':_size.value,
        }).whenComplete(()=>_islandSending=false));
      }
    });
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    _active=state!=AppLifecycleState.paused&&state!=AppLifecycleState.hidden;
    if(_active)unawaited(YuuzAndroidSurface.call<void>('hideIsland'));
    _start();
  }
  @override void dispose(){
    _timer?.cancel();unawaited(YuuzAndroidSurface.call<void>('hideIsland'));WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override Widget build(BuildContext context) => widget.child;
}
