import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image/image.dart' as img;
import 'package:streambeats/blocs/history/cubit/history_cubit.dart';
import 'package:streambeats/blocs/media_player/streambeats_player_cubit.dart';
import 'package:streambeats/core/models/exported.dart';
import 'package:streambeats/utils/load_image.dart';

Uint8List _encodeMotion(List<Uint8List> frames){
  final encoder=img.GifEncoder(repeat:0,numColors:128,samplingFactor:20);
  for(final png in frames){
    final frame=img.decodePng(png);
    if(frame==null)throw StateError('Invalid frame');
    encoder.addFrame(frame,duration:25);
  }
  return encoder.finish()??(throw StateError('GIF gagal dibuat'));
}
class YuuzPosterView extends StatefulWidget {
  const YuuzPosterView({super.key});
  @override State<YuuzPosterView> createState()=>_YuuzPosterViewState();
}
class _YuuzPosterViewState extends State<YuuzPosterView> with SingleTickerProviderStateMixin {
  final boundary=GlobalKey();
  final scroll=ScrollController();
  final selected=<Track>[];
  final offsets=<String,Offset>{};
  final rng=math.Random();
  late final AnimationController motion=AnimationController(vsync:this,duration:const Duration(seconds:4));
  File? photo;
  bool busy=false,hd=true,previewMotion=false;
  int tab=1,layout=0,palette=0,cardStyle=0,seconds=8;
  double darkness=.27,blur=0,glow=.45,ratio=9/16,progress=0;
  static const palettes=[
    [Color(0xFF314332),Color(0xFF080B09)],
    [Color(0xFF383346),Color(0xFF101014)],
    [Color(0xFF4A3728),Color(0xFF100D0C)],
    [Color(0xFF384852),Color(0xFF080C12)],
  ];
  @override void dispose(){motion.dispose();scroll.dispose();super.dispose();}
  void _message(String text)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));
  Future<void> pick()async{
    try{final result=await FilePicker.platform.pickFiles(type:FileType.image);
      final path=result?.files.single.path;
      if(path!=null&&mounted)setState(()=>photo=File(path));
    }catch(_){if(mounted)_message('Foto tidak bisa dibuka.');}
  }
  void shuffle()=>setState((){
    layout=(layout+1)%3;palette=(palette+1+rng.nextInt(3))%palettes.length;cardStyle=rng.nextInt(3);offsets.clear();
  });
  Future<Uint8List> _capture(double pixels)async{
    await WidgetsBinding.instance.endOfFrame;
    if(!mounted)throw StateError('Editor closed');
    final render=boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if(render==null||!render.hasSize)throw StateError('Canvas unavailable');
    final image=await render.toImage(pixelRatio:pixels/render.size.width);
    try{final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
      if(bytes==null)throw StateError('PNG gagal');
      return bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes);
    }finally{image.dispose();}
  }
  Future<void> export({required bool gif})async{
    if(busy||selected.isEmpty)return;
    motion.stop();setState((){busy=true;progress=0;});
    try{
      if(scroll.hasClients)scroll.jumpTo(0);
      for(final t in selected){
        if(!mounted)return;
        try{await precacheImage(getImageProviderSync(t.thumbnail.urlLow??t.thumbnail.url,fallbackUrl:t.thumbnail.url),context).timeout(const Duration(seconds:4));}catch(_){}
      }
      if(!mounted)return;
      Uint8List bytes;
      if(gif){
        final frames=<Uint8List>[];final count=seconds*4;
        for(var i=0;i<count;i++){
          if(!mounted)return;
          motion.value=(i%16)/16;
          frames.add(await _capture(hd?480:320));
          if(!mounted)return;
          setState(()=>progress=(i+1)/count*.8);
        }
        bytes=await compute(_encodeMotion,frames);
      }else{bytes=await _capture(hd?1080:720);}
      if(!mounted)return;
      final dir=await getTemporaryDirectory();
      final ext=gif?'gif':'png';
      final file=File(dir.path+'/yuuz-poster-'+DateTime.now().millisecondsSinceEpoch.toString()+'.'+ext);
      await file.writeAsBytes(bytes,flush:true);
      if(mounted){setState(()=>progress=1);await SharePlus.instance.share(ShareParams(files:[XFile(file.path,mimeType:gif?'image/gif':'image/png')]));}
    }catch(_){if(mounted)_message('Ekspor gagal. Coba kualitas Standar atau lebih sedikit kartu.');}
    finally{if(mounted){setState(()=>busy=false);if(previewMotion)motion.repeat();else motion.value=0;}}
  }
  List<Offset> _positions(int n){
    if(n==1)return const [Offset(.5,.49)];
    if(n==2)return layout==1?const [Offset(.5,.27),Offset(.5,.73)]:const [Offset(.26,.41),Offset(.74,.57)];
    if(n==3)return layout==1?const [Offset(.5,.24),Offset(.28,.68),Offset(.72,.68)]:const [Offset(.26,.31),Offset(.74,.34),Offset(.5,.73)];
    if(n==4)return const [Offset(.26,.28),Offset(.74,.28),Offset(.28,.72),Offset(.72,.72)];
    return layout==1?const [Offset(.26,.20),Offset(.74,.20),Offset(.5,.49),Offset(.26,.78),Offset(.74,.78)]:const [Offset(.24,.22),Offset(.76,.24),Offset(.5,.49),Offset(.24,.76),Offset(.76,.78)];
  }
  Widget _card(Track track,double w,double h){
    final fill=cardStyle==1?const Color(0xEAF3F4EF):cardStyle==2?const Color(0xE9121713):const Color(0xC43B4240);
    final text=cardStyle==1?const Color(0xFF171917):Colors.white;
    return Container(width:w,height:h,padding:EdgeInsets.all(w*.07),decoration:BoxDecoration(
      color:fill,borderRadius:BorderRadius.circular(w*.12),border:Border.all(color:text.withValues(alpha:.23)),
      boxShadow:[BoxShadow(color:Colors.black45,blurRadius:14,offset:const Offset(0,8)),
        if(glow>0)BoxShadow(color:Colors.white.withValues(alpha:glow*.23),blurRadius:12+glow*18)]),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Icon(Icons.headphones_rounded,size:w*.09,color:text),const SizedBox(width:3),
          Expanded(child:Text('YuuZMusik',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:w*.065,color:text.withValues(alpha:.8)))),
          Icon(Icons.more_horiz,size:w*.12,color:text)]),
        SizedBox(height:w*.04),
        Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(w*.07),child:SizedBox(width:double.infinity,child:LoadImageCached(
          imageUrl:track.thumbnail.urlLow??track.thumbnail.url,fallbackUrl:track.thumbnail.url,fit:BoxFit.cover)))),
        SizedBox(height:w*.05),
        Text(track.title,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:text,fontWeight:FontWeight.w800,fontSize:w*.105)),
        Text(track.artists.map((a)=>a.name).join(', '),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:text.withValues(alpha:.67),fontSize:w*.08)),
        SizedBox(height:w*.06),Container(height:2,width:double.infinity,color:text.withValues(alpha:.23)),
        SizedBox(height:w*.04),
        Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
          Icon(Icons.skip_previous_rounded,color:text,size:w*.14),Icon(Icons.play_arrow_rounded,color:text,size:w*.19),Icon(Icons.skip_next_rounded,color:text,size:w*.14),
        ]),
      ]));
  }
  Widget _canvas()=>Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:330),
    child:RepaintBoundary(key:boundary,child:AspectRatio(aspectRatio:ratio,child:ClipRRect(
      borderRadius:BorderRadius.circular(18),child:LayoutBuilder(builder:(context,c){
        final w=c.maxWidth,h=c.maxHeight,n=selected.length;
        final double cardW = math.min<double>(w * (n <= 1 ? 0.62 : n <= 3 ? 0.40 : 0.36), h * (n >= 3 ? 0.26 : 0.37));
        final double cardH = cardW * 1.47;
        final pos = _positions(n);
        return AnimatedBuilder(animation:motion,builder:(context,_){
          final phase=motion.value*2*math.pi;
          return Stack(fit:StackFit.expand,children:[
            DecoratedBox(decoration:BoxDecoration(gradient:RadialGradient(center:Alignment.topCenter,radius:1.1,colors:palettes[palette]))),
            if(photo!=null)ImageFiltered(imageFilter:ui.ImageFilter.blur(sigmaX:blur,sigmaY:blur),child:Image.file(photo!,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const SizedBox())),
            ColoredBox(color:Colors.black.withValues(alpha:darkness)),
            if(n==0)const Center(child:Text('Pilih lagu untuk membuat poster',style:TextStyle(color:Colors.white70,fontSize:13))),
            for(var i=0;i<n;i++)Positioned(
              left:((offsets[selected[i].id]??pos[i]).dx*w-cardW/2).clamp(0.0,math.max(0.0,w-cardW)).toDouble(),
              top:((offsets[selected[i].id]??pos[i]).dy*h-cardH/2).clamp(0.0,math.max(0.0,h-cardH)).toDouble(),
              child:GestureDetector(onPanUpdate:busy?null:(d)=>setState((){
                final old=offsets[selected[i].id]??pos[i];
                offsets[selected[i].id]=Offset((old.dx+d.delta.dx/w).clamp(.12,.88).toDouble(),(old.dy+d.delta.dy/h).clamp(.12,.88).toDouble());
              }),child:Transform.translate(offset:Offset(math.sin(phase+i)*3,math.cos(phase+i*1.2)*5),
                child:Transform.rotate(angle: (n == 1 ? 0.0 : (i.isEven ? -0.085 : 0.085)) + math.sin(phase+i)*0.025,child:_card(selected[i],cardW,cardH)))),
            ),
            const Positioned(bottom:10,left:0,right:0,child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
              Icon(Icons.headphones_rounded,color:Colors.white70,size:12),SizedBox(width:4),
              Text('YuuZMusik',style:TextStyle(color:Colors.white70,fontSize:11,fontWeight:FontWeight.w600)),
            ])),
          ]);
        });
      }),
    ))),
  ));
  Widget _slider(String name,double value,double max,ValueChanged<double> change)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text(name),Text((value/max*100).round().toString()+'%')]),
    Slider(value:value,max:max,onChanged:busy?null:change),
  ]);
  @override Widget build(BuildContext context){
    final history=context.watch<HistoryCubit>().state.tracks;
    final current=context.read<StreamBeatsPlayerCubit>().streambeatsPlayer.currentTrackInfo;
    final tracks=<String,Track>{for(final t in [current,...history])if(t.id!='Null'&&t.id.isNotEmpty)t.id:t}.values.take(100);
    return Scaffold(appBar:AppBar(title:const Text('Poster Studio'),actions:[
      IconButton(tooltip:'Acak desain',onPressed:busy?null:shuffle,icon:const Icon(Icons.shuffle_rounded)),
      TextButton(onPressed:busy||selected.isEmpty?null:()=>export(gif:false),child:const Text('Simpan')),
    ]),body:ListView(controller:scroll,padding:const EdgeInsets.fromLTRB(16,8,16,30),children:[
      _canvas(),
      if(busy)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:LinearProgressIndicator(value:progress)),
      const SizedBox(height:12),
      Wrap(spacing:7,runSpacing:5,children:[
        for(final item in [(9/16,'9:16'),(1.0,'1:1'),(16/9,'16:9')])ChoiceChip(label:Text(item.$2),selected:ratio==item.$1,onSelected:busy?null:(_)=>setState(()=>ratio=item.$1)),
        FilterChip(label:const Text('Gerak'),selected:previewMotion,onSelected:busy?null:(v){
          setState(()=>previewMotion=v);if(v)motion.repeat();else{motion.stop();motion.value=0;}
        }),
        FilterChip(label:Text(hd?'HD':'Standar'),selected:hd,onSelected:busy?null:(v)=>setState(()=>hd=v)),
      ]),
      const SizedBox(height:8),
      Wrap(spacing:6,children:[for(var i=0;i<4;i++)ChoiceChip(label:Text(['Foto','Kartu','Gaya kartu','Gaya latar'][i]),selected:tab==i,onSelected:busy?null:(_)=>setState(()=>tab=i))]),
      const SizedBox(height:12),
      if(tab==0)...[
        Wrap(spacing:8,children:[
          OutlinedButton.icon(onPressed:busy?null:pick,icon:const Icon(Icons.image_outlined),label:const Text('Pilih foto')),
          if(photo!=null)TextButton(onPressed:busy?null:()=>setState(()=>photo=null),child:const Text('Hapus foto')),
        ]),_slider('Gelap',darkness,.85,(v)=>setState(()=>darkness=v)),_slider('Kabur',blur,16,(v)=>setState(()=>blur=v)),
      ],
      if(tab==1)...[
        Text('Pilih maksimal 5 lagu ('+selected.length.toString()+'/5)'),const Text('Geser kartu langsung pada kanvas.'),
        if(tracks.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('Putar lagu terlebih dahulu.')),
        for(final t in tracks)CheckboxListTile(value:selected.any((x)=>x.id==t.id),title:Text(t.title,maxLines:1,overflow:TextOverflow.ellipsis),
          subtitle:Text(t.artists.map((a)=>a.name).join(', ')),onChanged:busy?null:(v)=>setState((){
            if(v==true&&selected.length<5)selected.add(t);if(v==false){selected.removeWhere((x)=>x.id==t.id);offsets.remove(t.id);}
          })),
      ],
      if(tab==2)...[
        Wrap(spacing:8,children:[for(var i=0;i<3;i++)ChoiceChip(label:Text(['Glass','Putih','Gelap'][i]),selected:cardStyle==i,onSelected:busy?null:(_)=>setState(()=>cardStyle=i))]),
        _slider('Cahaya kartu',glow,1,(v)=>setState(()=>glow=v)),
        OutlinedButton.icon(onPressed:busy?null:shuffle,icon:const Icon(Icons.shuffle),label:const Text('Acak desain')),
      ],
      if(tab==3)...[
        Wrap(spacing:8,children:[for(var i=0;i<palettes.length;i++)ChoiceChip(label:Text(['Forest','Violet','Warm','Ocean'][i]),selected:palette==i,onSelected:busy?null:(_)=>setState(()=>palette=i))]),
        _slider('Gelap',darkness,.85,(v)=>setState(()=>darkness=v)),
      ],
      const SizedBox(height:20),const Text('Ekspor poster bergerak (GIF tanpa audio)'),
      Wrap(spacing:8,children:[for(final s in [8,10,15])ChoiceChip(label:Text(s.toString()+' detik'),selected:seconds==s,onSelected:busy?null:(_)=>setState(()=>seconds=s))]),
      FilledButton.icon(onPressed:busy||selected.isEmpty?null:()=>export(gif:false),icon:const Icon(Icons.image),label:const Text('Simpan PNG')),
      OutlinedButton.icon(onPressed:busy||selected.isEmpty?null:()=>export(gif:true),icon:const Icon(Icons.animation),label:Text(busy?'Memproses…':'Simpan GIF bergerak')),
      const Text('GIF: lebar 320/480 px, 4 fps. PNG: lebar 720/1080 px. MP4, audio dan potong latar belum tersedia.',style:TextStyle(color:Colors.grey,fontSize:12)),
    ]));
  }
}
