import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:streambeats/blocs/history/cubit/history_cubit.dart';
import 'package:streambeats/blocs/media_player/streambeats_player_cubit.dart';
import 'package:streambeats/core/models/exported.dart';
import 'package:streambeats/utils/load_image.dart';

class YuuzPosterView extends StatefulWidget {
  const YuuzPosterView({super.key});
  @override State<YuuzPosterView> createState()=>_YuuzPosterViewState();
}
class _YuuzPosterViewState extends State<YuuzPosterView> {
  final boundary=GlobalKey();
  final selected=<Track>[];
  File? photo;
  bool busy=false;
  bool hd=true;
  Future<void> pick() async {
    final result=await FilePicker.platform.pickFiles(type:FileType.image);
    final path=result?.files.single.path;
    if (path!=null && mounted) setState(()=>photo=File(path));
  }
  Future<void> export() async {
    if (busy || selected.isEmpty) return;
    setState(()=>busy=true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final render=boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image=await render.toImage(pixelRatio:hd?3:2);
      final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
      image.dispose();
      if (bytes==null) throw StateError('PNG gagal');
      final dir=await getTemporaryDirectory();
      final file=File(dir.path+'/yuuz-poster-'+DateTime.now().millisecondsSinceEpoch.toString()+'.png');
      await file.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes));
      if (mounted) await SharePlus.instance.share(ShareParams(files:[XFile(file.path)]));
    } catch(e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Poster gagal diekspor. Coba lagi.')));
    } finally {if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context) {
    final history=context.watch<HistoryCubit>().state.tracks;
    final current=context.read<StreamBeatsPlayerCubit>().streambeatsPlayer.currentTrackInfo;
    final tracks=<String,Track>{for(final t in [current,...history]) if(t.id!='Null'&&t.id.isNotEmpty)t.id:t}.values.take(100);
    return Scaffold(appBar:AppBar(title:const Text('Poster Studio')),body:ListView(
      padding:const EdgeInsets.all(16),children:[
        Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:340),child:RepaintBoundary(key:boundary,
          child:AspectRatio(aspectRatio:9/16,child:ClipRRect(borderRadius:BorderRadius.circular(24),child:Stack(fit:StackFit.expand,children:[
            const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(colors:[Color(0xFF304B21),Color(0xFF070A07)],begin:Alignment.topLeft,end:Alignment.bottomRight))),
            if(photo!=null) Image.file(photo!,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const SizedBox()),
            const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(colors:[Color(0x33000000),Color(0xAA000000)],begin:Alignment.topCenter,end:Alignment.bottomCenter))),
            Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('YUUZ MUSIK',style:TextStyle(color:Color(0xFFB6FF00),fontWeight:FontWeight.w900,letterSpacing:2)),
              const Spacer(),
              for(final t in selected) Container(margin:const EdgeInsets.only(top:6),padding:const EdgeInsets.all(8),decoration:BoxDecoration(color:const Color(0xD91B2019),borderRadius:BorderRadius.circular(15),border:Border.all(color:Colors.white24)),child:Row(children:[
                ClipRRect(borderRadius:BorderRadius.circular(8),child:SizedBox(width:36,height:36,child:LoadImageCached(imageUrl:t.thumbnail.urlLow??t.thumbnail.url,fallbackUrl:t.thumbnail.url,fit:BoxFit.cover))),
                const SizedBox(width:8),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text(t.title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:12)),
                  Text(t.artists.map((a)=>a.name).join(', '),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:10)),
                ])),const Icon(Icons.graphic_eq,color:Color(0xFFB6FF00),size:18),
              ])),
              const SizedBox(height:8),const Text('MY MUSIC / MY STORY',style:TextStyle(color:Colors.white70,fontSize:10)),
            ])),
          ])))))),
        const SizedBox(height:16),
        Wrap(spacing:8,children:[OutlinedButton.icon(onPressed:busy?null:pick,icon:const Icon(Icons.image),label:const Text('Pilih foto')),
          if(photo!=null)TextButton(onPressed:busy?null:()=>setState(()=>photo=null),child:const Text('Hapus foto')),
          FilterChip(label:const Text('HD'),selected:hd,onSelected:busy?null:(v)=>setState(()=>hd=v))]),
        FilledButton.icon(onPressed:busy||selected.isEmpty?null:export,icon:const Icon(Icons.ios_share),label:Text(busy?'Memproses...':'Ekspor PNG')),
        const SizedBox(height:8),
        Text('Pilih maksimal 5 lagu dari riwayat ('+selected.length.toString()+'/5)'),
        if(tracks.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('Putar lagu terlebih dahulu untuk membuat poster.')),
        for(final t in tracks) CheckboxListTile(value:selected.any((x)=>x.id==t.id),title:Text(t.title),subtitle:Text(t.artists.map((a)=>a.name).join(', ')),onChanged:busy?null:(v)=>setState((){
          if(v==true&&selected.length<5)selected.add(t);
          if(v==false)selected.removeWhere((x)=>x.id==t.id);
        })),
      ],
    ));
  }
}
