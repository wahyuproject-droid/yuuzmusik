import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:streambeats/blocs/lyrics/lyrics_cubit.dart';
import 'package:streambeats/blocs/media_player/streambeats_player_cubit.dart';
import 'package:streambeats/utils/load_image.dart';
import 'package:streambeats/screens/yuuz_v4/listening_tools.dart';

final _enabled = ValueNotifier<bool>(true);
final _preset = ValueNotifier<int>(0);
final _size = ValueNotifier<double>(1);
const _names = ['Classic','Glass','Neon','Minimal','Capsule','Compact'];
const _colors = [0xFF050505,0xFF19231D,0xFF10240C,0xFF151515,0xFF17212D,0xFF251A2C];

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
      ValueListenableBuilder<bool>(valueListenable:_enabled,builder:(_,v,__)=>SwitchListTile(
        title:const Text('Dynamic Island'),subtitle:const Text('Tampilkan kapsul di dalam YuuZMusik.'),
        value:v,onChanged:(n)=>_enabled.value=n)),
      SwitchListTile(title:const Text('Dynamic Island di luar aplikasi'),
        subtitle:const Text('Tetap di tengah atas saat membuka Home atau aplikasi lain. Tidak bisa digeser.'),
        value:_outside,onChanged:_busy?null:_toggleOutside),
      const Text('Izin overlay Android diperlukan. Kapsul tidak membaca aplikasi lain dan disembunyikan saat layar terkunci.'),
      const SizedBox(height:16),const Text('Gaya pulau'),
      ValueListenableBuilder<int>(valueListenable:_preset,builder:(_,v,__)=>Wrap(spacing:8,children:[
        for(var i=0;i<_names.length;i++) ChoiceChip(label:Text(_names[i]),selected:v==i,onSelected:(_)=>_preset.value=i)])),
      const SizedBox(height:16),const Text('Lebar pulau'),
      ValueListenableBuilder<double>(valueListenable:_size,builder:(_,v,__)=>Slider(value:v,min:.8,max:1.2,onChanged:(n)=>_size.value=n)),
      const Text('Ketuk untuk membuka lirik dan kontrol musik. Pengaturan berlaku selama sesi ini.'),
    ]));
}

class YuuzIslandHost extends StatefulWidget {
  final Widget child;
  const YuuzIslandHost({super.key,required this.child});
  @override State<YuuzIslandHost> createState()=>_YuuzIslandHostState();
}
class _YuuzIslandHostState extends State<YuuzIslandHost> with WidgetsBindingObserver {
  Timer? _timer;
  bool _expanded=false,_active=true,_lastPlaying=false;
  String _lastTrack='';
  int _pulse=0;
  String _requestedTrack = '';
  String _lastSurface = '';
  int _surfaceTick = 0;
  bool _islandSending = false;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enabled.addListener(_changed);_preset.addListener(_changed);_size.addListener(_changed);
    _start();
  }
  void _start(){
    _timer?.cancel();
    _timer=Timer.periodic(Duration(milliseconds: _active && _enabled.value ? 200 : 1000),(_){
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
      if (++_surfaceTick % (_active && _enabled.value ? 5 : 1) == 0) {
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
      if(_active && _enabled.value && (playing||playing!=_lastPlaying||id!=_lastTrack||_expanded)){
        setState((){_lastTrack=id;_lastPlaying=playing;_pulse++;});
      }
    });
  }
  void _changed(){if(!mounted)return;setState((){if(!_enabled.value)_expanded=false;});_start();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    _active=state!=AppLifecycleState.paused&&state!=AppLifecycleState.hidden;
    if(_active)unawaited(YuuzAndroidSurface.call<void>('hideIsland'));
    _start();if(mounted)setState((){});
  }
  @override void dispose(){
    _timer?.cancel();unawaited(YuuzAndroidSurface.call<void>('hideIsland'));WidgetsBinding.instance.removeObserver(this);
    _enabled.removeListener(_changed);_preset.removeListener(_changed);_size.removeListener(_changed);
    super.dispose();
  }
  Widget _cover(String? primary,String fallback,double size)=>ClipRRect(
    borderRadius:BorderRadius.circular(9),child:SizedBox(width:size,height:size,child:LoadImageCached(
      imageUrl:primary??fallback,fallbackUrl:fallback,fit:BoxFit.cover)));
  Widget _wave(bool playing)=>Row(mainAxisSize:MainAxisSize.min,children:[
    for(var i=0;i<5;i++)AnimatedContainer(duration:const Duration(milliseconds:180),curve:Curves.easeOut,
      margin:const EdgeInsets.symmetric(horizontal:1.5),width:3,
      height:playing?7+11*math.sin(_pulse*.8+i*1.6).abs():5,
      decoration:BoxDecoration(color:Colors.white70,borderRadius:BorderRadius.circular(3))),
  ]);
  @override Widget build(BuildContext context){
    final player=context.read<StreamBeatsPlayerCubit>().streambeatsPlayer;
    final track=player.currentTrackInfo;
    final playing=player.engine.playing;
    final position=player.engine.position;
    final total=player.engine.duration.inMilliseconds;
    final progress=total>0?(position.inMilliseconds/total).clamp(0.0,1.0).toDouble():0.0;
    final lyrics=context.watch<LyricsCubit>().state;
    final adjusted=position+Duration(milliseconds:lyrics.lyrics.offset??0);
    String lineText='';
    Widget? lineWidget;
    if(lyrics.track.id==track.id){
      for(final line in (lyrics.lyrics.parsedLyrics?.lyrics??[]).reversed){
        if(line.start<=adjusted){
          lineText=line.text;
          if(line.words.isNotEmpty)lineWidget=Text.rich(TextSpan(children:[
            for(final word in line.words)TextSpan(text:word.text,style:TextStyle(color:adjusted>=word.start?Colors.white:Colors.white38)),
          ]),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700));
          break;
        }
      }
    }
    return LayoutBuilder(builder:(context,c){
      final visible=_enabled.value&&track.id.isNotEmpty&&track.id!='Null'&&c.maxHeight>300;
      final expanded=_expanded&&c.maxHeight>450;
      final width=math.min(math.max(0.0,c.maxWidth-20),(expanded?370.0:194.0)*_size.value);
      return Column(children:[
        if(visible)Material(color:Theme.of(context).scaffoldBackgroundColor,child:Padding(
          padding:EdgeInsets.only(top:MediaQuery.paddingOf(context).top+6,bottom:5),
          child:Center(child:AnimatedContainer(
            duration:const Duration(milliseconds:360),curve:Curves.easeOutCubic,width:width,
            clipBehavior:Clip.antiAlias,decoration:BoxDecoration(color:Color(_colors[_preset.value]),
              borderRadius:BorderRadius.circular(30),border:Border.all(color:Colors.white12)),
            child:AnimatedSize(duration:const Duration(milliseconds:340),curve:Curves.easeOutCubic,alignment:Alignment.topCenter,
              child:expanded?Padding(padding:const EdgeInsets.fromLTRB(15,12,15,8),child:Column(
                mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
                  InkWell(onTap:()=>setState(()=>_expanded=false),child:Row(children:[
                    _cover(track.thumbnail.urlLow,track.thumbnail.url,46),const SizedBox(width:10),
                    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Text(track.title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w800)),
                      Text(track.artists.map((a)=>a.name).join(', '),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white60,fontSize:12)),
                    ])),_wave(playing),
                  ])),
                  const SizedBox(height:12),
                  lineWidget??Text(lineText.isNotEmpty?lineText:lyrics is LyricsLoading?'Mencari lirik…':'Lirik sinkron belum tersedia',
                    maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:lineText.isEmpty?Colors.white54:Colors.white,fontSize:15,fontWeight:FontWeight.w700)),
                  const SizedBox(height:5),
                  ClipRRect(borderRadius:BorderRadius.circular(5),child:LinearProgressIndicator(value:progress,minHeight:3,color:Colors.white,backgroundColor:Colors.white24)),
                  Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
                    IconButton(tooltip:'Sebelumnya',onPressed:()=>player.skipToPrevious(),icon:const Icon(Icons.skip_previous_rounded,color:Colors.white)),
                    IconButton(tooltip:playing?'Jeda':'Putar',onPressed:()async{if(playing){await player.pause();}else{await player.play();}if(mounted)setState((){});},
                      icon:Icon(playing?Icons.pause_rounded:Icons.play_arrow_rounded,size:29,color:Colors.white)),
                    IconButton(tooltip:'Berikutnya',onPressed:()=>player.skipToNext(),icon:const Icon(Icons.skip_next_rounded,color:Colors.white)),
                    IconButton(tooltip:'Tutup',onPressed:()=>setState(()=>_expanded=false),icon:const Icon(Icons.close_rounded,color:Colors.white70,size:20)),
                  ]),
                ])):InkWell(
                  onTap:()=>setState(()=>_expanded=true),
                  child:Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:5),child:Row(children:[
                    _cover(track.thumbnail.urlLow,track.thumbnail.url,30),const SizedBox(width:8),
                    Expanded(child:Text(track.title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w600))),
                    const SizedBox(width:7),_wave(playing),
                  ]))),
            ),
          )),
        )),
        Expanded(child:MediaQuery.removePadding(context:context,removeTop:visible,child:widget.child)),
      ]);
    });
  }
}
