import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:streambeats/blocs/lyrics/lyrics_cubit.dart';
import 'package:streambeats/blocs/media_player/streambeats_player_cubit.dart';
import 'package:streambeats/screens/yuuz_v4/listening_tools.dart';

final _preset = ValueNotifier<int>(2);
final _size = ValueNotifier<double>(1);
const _names = ['iPhone','Kaca','Berwarna','Minimalis','Cair','Compact'];
const _colors = [0xFF000000,0xFF35465A,0xFF9847B8,0xFF111111,0xFF157A80,0xFF36233E];
const _ends = [0xFF090909,0xFF101923,0xFF1763AD,0xFF252525,0xFF254B9E,0xFF16111D];

Future<void> _loadStyle() async {
  final v=await YuuzAndroidSurface.call<int>('islandPreset');
  final size=await YuuzAndroidSurface.call<double>('islandSize');
  if(v!=null&&v>=0&&v<_names.length)_preset.value=v;
  if(size!=null)_size.value=size.clamp(.8,1.2).toDouble();
}
void _saveStyle(){
  unawaited(YuuzAndroidSurface.call<void>('saveIslandStyle',{'preset':_preset.value,'size':_size.value}));
}

class YuuzIslandSettings extends StatefulWidget {
  const YuuzIslandSettings({super.key});
  @override State<YuuzIslandSettings> createState()=>_YuuzIslandSettingsState();
}
class _YuuzIslandSettingsState extends State<YuuzIslandSettings> with WidgetsBindingObserver {
  bool _outside=false,_busy=false,_expanded=false;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);_refresh();unawaited(_loadStyle());}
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
  Widget _preview(int p,bool large){
    return AnimatedContainer(duration:const Duration(milliseconds:280),curve:Curves.easeOutCubic,
      width:large?320:176,padding:EdgeInsets.all(large?14:7),
      decoration:BoxDecoration(
        gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color(_colors[p]),Color(_ends[p])]),
        borderRadius:BorderRadius.circular(large?30:25),border:Border.all(color:Colors.white30),
        boxShadow:[BoxShadow(color:Color(_colors[p]).withOpacity(.35),blurRadius:22,spreadRadius:1)]),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        Row(children:[
          Container(width:large?44:25,height:large?44:25,
            decoration:const BoxDecoration(shape:BoxShape.circle,gradient:LinearGradient(colors:[Color(0xFFBA75FF),Color(0xFF31B7EC)])),
            child:Icon(Icons.music_note_rounded,size:large?24:15,color:Colors.white)),
          const SizedBox(width:8),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Judul lagu',maxLines:1,style:TextStyle(color:Colors.white,fontWeight:FontWeight.w700,fontSize:large?15:12)),
            if(large)const Text('Artis',style:TextStyle(color:Colors.white70,fontSize:12)),
          ])),
          const Icon(Icons.graphic_eq_rounded,color:Colors.white,size:18),
        ]),
        if(large)...[
          const SizedBox(height:9),
          const Align(alignment:Alignment.centerLeft,child:Text('Cuplikan lirik yang sedang diputar',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Colors.white70,fontSize:12))),
          const SizedBox(height:10),
          const Row(children:[Text('0:42',style:TextStyle(color:Colors.white70,fontSize:10)),SizedBox(width:8),
            Expanded(child:LinearProgressIndicator(value:.23,color:Colors.white,backgroundColor:Colors.white24,minHeight:3)),SizedBox(width:8),
            Text('-2:38',style:TextStyle(color:Colors.white70,fontSize:10))]),
          const SizedBox(height:12),
          const Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
            Icon(Icons.skip_previous_rounded,color:Colors.white,size:29),
            Icon(Icons.pause_rounded,color:Colors.white,size:32),
            Icon(Icons.skip_next_rounded,color:Colors.white,size:29),
          ]),
        ],
      ]));
  }
  Widget _section(String name,Widget child)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Padding(padding:const EdgeInsets.only(left:5,bottom:8),child:Text(name,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:15))),
    Card(margin:EdgeInsets.zero,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(22)),
      child:Padding(padding:const EdgeInsets.all(14),child:child)),
    const SizedBox(height:22),
  ]);
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Dynamic Island')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      _section('Dynamic Island',Column(children:[
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Tampilkan Dynamic Island',style:TextStyle(fontWeight:FontWeight.w700)),
          subtitle:const Text('Di tengah atas layar ketika YuuZMusik ditinggalkan.'),value:_outside,onChanged:_busy?null:_toggleOutside),
        const Divider(),
        const ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.layers_outlined),
          title:Text('Izin tampil di atas aplikasi'),
          subtitle:Text('Aktifkan melalui pengaturan Android. Tidak memerlukan aksesibilitas. Disembunyikan saat layar terkunci.')),
      ])),
      _section('Preset',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Tampilan kustom',style:TextStyle(fontWeight:FontWeight.w700,fontSize:17)),
        const SizedBox(height:5),const Text('Pilih gaya kapsul dengan sekali ketuk.'),
        const SizedBox(height:12),
        ValueListenableBuilder<int>(valueListenable:_preset,builder:(_,v,__)=>Wrap(spacing:7,runSpacing:4,children:[
          for(var i=0;i<_names.length;i++)ChoiceChip(label:Text(_names[i]),selected:v==i,onSelected:(_){_preset.value=i;_saveStyle();})])),
        const SizedBox(height:10),const Text('Lebar pulau'),
        ValueListenableBuilder<double>(valueListenable:_size,builder:(_,v,__)=>Slider(value:v,min:.8,max:1.2,onChanged:(n)=>_size.value=n,onChangeEnd:(_)=>_saveStyle())),
      ])),
      _section('Pratinjau',ValueListenableBuilder<int>(valueListenable:_preset,builder:(_,p,__)=>Column(children:[
        const Text('Ketuk kapsul untuk melihat kartu yang diperluas. Data di bawah adalah contoh.'),
        const SizedBox(height:16),
        Container(width:double.infinity,padding:const EdgeInsets.symmetric(horizontal:10,vertical:14),
          decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xFF29364C),Color(0xFF111827)]),
            borderRadius:BorderRadius.circular(24),border:Border.all(color:Colors.white24)),
          child:Column(children:[
            InkWell(borderRadius:BorderRadius.circular(30),onTap:()=>setState(()=>_expanded=!_expanded),
              child:AnimatedSize(duration:const Duration(milliseconds:300),curve:Curves.easeOutCubic,child:_preview(p,_expanded))),
            const SizedBox(height:18),const Text('Di layar',style:TextStyle(color:Colors.white70)),
          ])),
        const SizedBox(height:18),
        const Align(alignment:Alignment.centerLeft,child:Text('Kartu diperluas',style:TextStyle(fontWeight:FontWeight.w700))),
        const SizedBox(height:10),
        Container(width:double.infinity,padding:const EdgeInsets.all(12),
          decoration:BoxDecoration(color:const Color(0xFF192437),borderRadius:BorderRadius.circular(24)),
          child:Center(child:_preview(p,true))),
      ]))),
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
    unawaited(_loadStyle());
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
          'color':_colors[_preset.value],'endColor':_ends[_preset.value],'size':_size.value,
          'elapsedMs':position.inMilliseconds,'durationMs':duration,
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
