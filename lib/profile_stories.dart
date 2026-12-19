import 'dart:async';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';
import 'voice_client.dart';
import 'registered_profile.dart' show registeredProfileImageUrl;
import 'avatar_icons.dart' show avatarVisual;
import 'profile_crop.dart';
import 'main.dart' show roohMembersOpen;
import 'keep_alive.dart';
import 'ephemeral_image.dart' show SecureScreen;

class StoryGlow extends StatefulWidget {
  const StoryGlow({super.key, this.circle = false});
  final bool circle;
  @override
  State<StoryGlow> createState() => _GlowState();
}

class _GlowState extends State<StoryGlow> with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 950))..repeat(reverse: true);
  @override
  void dispose() {pulse.dispose();super.dispose();}
  @override
  Widget build(BuildContext context) => IgnorePointer(child: AnimatedBuilder(
    animation:pulse, builder: (_, _) {
      final t = Curves.easeInOut.transform(pulse.value);
      // «قوّي التوهج حتى يبين إنه ناشر ستوري».
      return Transform.scale(scale:1+.05*t,child:DecoratedBox(decoration:BoxDecoration(
        shape:widget.circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius:widget.circle ? null : BorderRadius.circular(8),
        border:Border.all(color:Color.lerp(const Color(0xffb45cff),const Color(0xffffe4fd),t)!,width:2.6+1.2*t),
        boxShadow:[
          BoxShadow(color:Color.lerp(const Color(0xd09b3cf0),const Color(0xfff07af6),t)!,
            blurRadius:7+10*t,spreadRadius:1.2+2.6*t,blurStyle:BlurStyle.outer),
          BoxShadow(color:Color.lerp(const Color(0x80c86cff),const Color(0xccffb8fb),t)!,
            blurRadius:14+12*t,spreadRadius:.5+1.5*t,blurStyle:BlurStyle.outer),
        ],
      )));
    },
  ));
}

Future<void> showProfileStories(BuildContext context, VoiceClient client, Member member, {bool edit=false, Widget Function(Uint8List)? bannerPreview}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => _Stories(client,member,edit,bannerPreview)));

class _Stories extends StatefulWidget {
  const _Stories(this.client,this.member,this.edit,this.bannerPreview);
  final Widget Function(Uint8List)? bannerPreview;
  final VoiceClient client;
  final Member member;
  final bool edit;
  @override
  State<_Stories> createState()=>_StoriesState();
}

class _StoriesState extends State<_Stories> {
  List<Map<String,dynamic>> stories=[];
  bool busy=true;
  String message='';
  @override
  void initState(){super.initState();unawaited(openInitial());}
  Future<void> openInitial() async {
    await request('list');
    if (mounted && stories.isNotEmpty && !widget.edit) {
      setState(() => showingStory = true);
    }
  }
  bool showingStory = false;
  Future<void> play(Map<String,dynamic> story) async {
    await Navigator.push<void>(context,MaterialPageRoute(builder:(_)=>
      _StorySequence(widget.client,widget.member,stories,stories.indexOf(story))));
    if(mounted) await request('list');
  }
  Future<void> request(String action,{String? id}) async {
    if (!mounted) return;
    setState(() {busy=true;message='';});
    try {
      Uint8List? bytes;
      if(action=='story' || action=='banner'){
        final video=action=='story';
        final limit=(video?12:3)*1024*1024;
        final selection=await FilePicker.platform.pickFiles(type:FileType.custom,
          allowedExtensions:video?['mp4']:['png','jpg','jpeg','webp'],withData:true);
        if(selection==null)return;
        bytes=selection.files.single.bytes;
        if(bytes==null) {message='تعذرت قراءة الملف';return;}
        if(!video){
          if(!mounted)return;
          bytes=await cropProfilePhoto(context,bytes,banner:true);
          if(bytes==null)return;
        }
        if(bytes.length>limit){message=video?'الحد 12 ميغابايت':'الحد 3 ميغابايت';return;}
        final preview = widget.bannerPreview;
        if (!video && preview != null) {
          if (!mounted) return;
          final candidate = bytes;
          final confirmed = await showDialog<bool>(context: context, builder: (context) =>
            AlertDialog(title: const Text('معاينة خلفية الاسم'), content: SizedBox(
              width: 360, child: preview(candidate)),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
                FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('اعتماد الخلفية')),
              ]));
          if (confirmed != true || !mounted) return;
        }
      }
      final res=await widget.client.profileMedia(widget.member.id,action,id:id,bytes:bytes);
      if(res['ok']!=true){message=res['message']?.toString() ?? 'تعذر تنفيذ الطلب';return;}
      stories=List<Map<String,dynamic>>.from(res['stories'] ?? []);
    } catch (_) {message='تعذر فتح الملف أو الاتصال بالسيرفر';}
    finally {if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context) {
    if (showingStory && stories.isNotEmpty) {
      final first = stories.indexWhere((story) => story['seen'] != true);
      return _StorySequence(widget.client, widget.member, stories, first < 0 ? 0 : first);
    }
    return Scaffold(appBar:AppBar(title:Text(widget.edit?'صور وستوري الملف':'ستوري ${widget.member.name}')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      if(busy) const LinearProgressIndicator(),
      if(message.isNotEmpty) ...[Text(message),
        if(!widget.edit) TextButton(onPressed:busy?null:openInitial,child:const Text('إعادة المحاولة'))],
      if (widget.edit) ...[
        if (widget.bannerPreview != null) ...[
        OutlinedButton.icon(
          onPressed: busy ? null : () => request('banner'),
          icon: const Icon(Icons.panorama_outlined),
          label: const Text('اختيار صورة لخلفية الاسم'),
        ),
        const Text('يمكنك قص الصورة بعد اختيارها · المقاس المقترح 1000 × 200'),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy || stories.length >= 5 ? null : () => request('story'),
          icon: const Icon(Icons.video_call_outlined),
          label: const Text('اختيار فيديو ونشر ستوري'),
        ),
        Text('MP4 · حتى 12 ميغابايت · منشور ${stories.length} من 5'),
        const SizedBox(height: 16),
      ],
      if(!busy && stories.isEmpty) const Center(child:Text('ماكو ستوريات منشورة')),
      for(final (index,s) in stories.indexed) Card(child:ListTile(
        leading:Icon(Icons.play_circle_fill_rounded,size:34,
          color:s['seen']==true && !widget.edit ? Colors.grey : const Color(0xFFA850EF)),
        title:Text('ستوري ${index+1}'),
        subtitle:widget.edit
          ? Text('👁 ${(s['viewers'] as List? ?? []).length}  ·  ♥ ${(s['hearts'] as List? ?? []).length}'
              '${(s['viewers'] as List? ?? []).isEmpty ? '' : '\n${(s['viewers'] as List).join('، ')}'}')
          : (s['seen']==true ? const Text('شفتها') : const Text('جديدة')),
        trailing:widget.edit?IconButton(tooltip:'حذف',icon:const Icon(Icons.delete_outline),onPressed:busy?null:()=>request('delete',id:s['id'])):null,
        onTap:busy?null:()=>play(s),
      )),
    ]));
  }
}

class _StorySequence extends StatefulWidget {
  const _StorySequence(this.client,this.member,this.stories,this.first);
  final VoiceClient client;
  final Member member;
  final List<Map<String,dynamic>> stories;
  final int first;
  @override
  State<_StorySequence> createState()=>_StorySequenceState();
}

class _StorySequenceState extends State<_StorySequence> {
  late int index = widget.first;
  bool muted = false;

  /* «من شخص يشاهد الستوري ما يكدر ياخذ سكرين للستوري»: طول ما الستوري
   * معروضة السكرين وتسجيل الشاشة ممنوعين (أندرويد، نفس الصورة المؤقتة). */
  @override
  void initState() {
    super.initState();
    unawaited(SecureScreen.acquire());
  }

  @override
  void dispose() {
    unawaited(SecureScreen.release());
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final story = widget.stories[index];
    return _StoryPlayer(key: ValueKey(story['id']), client: widget.client, member: widget.member,
      story:story, index:index, total:widget.stories.length, muted:muted,
      onFinished: () {
        if (index + 1 < widget.stories.length) {
          setState(() => index++);
        } else {
          roohMembersOpen.value = false;
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      },
      toggleMute:()=>setState(()=>muted=!muted),
      previous:index==0?null:()=>setState(()=>index--),
      next:index+1==widget.stories.length?null:()=>setState(()=>index++));
  }
}

class _StoryPlayer extends StatefulWidget {
  const _StoryPlayer({super.key, required this.client, required this.member, required this.story,
    required this.index, required this.total, required this.muted, required this.toggleMute, required this.onFinished,
    this.previous,this.next});
  final VoiceClient client;
  final Member member;
  final Map<String,dynamic> story;
  final int index,total;
  final bool muted;
  final VoidCallback toggleMute, onFinished;
  final VoidCallback? previous,next;
  @override
  State<_StoryPlayer> createState()=>_StoryPlayerState();
}

class _StoryPlayerState extends State<_StoryPlayer> {
  late final player=VideoPlayerController.networkUrl(
    Uri.parse('${widget.client.httpBase}${widget.story['url']}'),
    httpHeaders: widget.client.privateMediaHeaders,
    videoPlayerOptions:VideoPlayerOptions(mixWithOthers:true));
  late Map<String,dynamic> info=widget.story;
  bool recording=false, recorded=false, sendingHeart=false;
  bool finished = false, viewingAudience = false;
  DateTime nextAttempt=DateTime(0);
  String error='';
  @override
  void initState(){
    super.initState();
    // صاحب الستوري هم يبلّغ السيرفر إنه شافه، حتى ينطفي التوهج عنده.
    recorded = info['seen'] == true;
    player.addListener(update);
    unawaited(start());
  }
  @override
  void didUpdateWidget(_StoryPlayer old){
    super.didUpdateWidget(old);
    if(old.muted!=widget.muted && player.value.isInitialized) unawaited(player.setVolume(widget.muted?0:1));
  }
  Future<void> start() async {
    try{
      await player.initialize();
      if(!mounted)return;
      await player.setLooping(false);
      if (!mounted) return;
      await player.setVolume(widget.muted?0:1);
      if(mounted)await player.play();
      if(mounted)await syncRoomRoute();
    }catch(_){if(mounted)setState(()=>error='تعذّر تشغيل الفيديو');}
  }
  Future<void> syncRoomRoute() async {
    if (widget.client.joined) await RoohKeepAlive.setAudioRoute(true);
  }

  Future<void> togglePlayback() async {
    if (player.value.isPlaying) {
      await player.pause();
    } else {
      await player.play();
    }
    if (mounted) await syncRoomRoute();
  }

  Future<bool> action(String name) async {
    final res=await widget.client.profileMedia(widget.member.id,name,id:widget.story['id']);
    if(!mounted)return false;
    if(res['ok']!=true){
      if(name!='seen') ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(res['message']?.toString()??'تعذّر الاتصال')));
      return false;
    }
    final current=(res['stories'] as List).whereType<Map>().where((s)=>s['id']==widget.story['id']).firstOrNull;
    if(current==null)return false;
    setState(()=>info=Map<String,dynamic>.from(current));
    return true;
  }
  Future<void> markSeen() async {
    recording=true;
    try{recorded=await action('seen');}finally{
      recording=false;
      nextAttempt=DateTime.now().add(const Duration(seconds:3));
    }
  }
  void update(){
    if(!mounted)return;
    if(!recorded && !recording && player.value.position>Duration.zero && DateTime.now().isAfter(nextAttempt)) unawaited(markSeen());
    if (!finished && !viewingAudience && player.value.isCompleted &&
        ModalRoute.of(context)?.isCurrent == true) {
      finished = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) widget.onFinished();
      });
    }
    setState((){});
  }
  Future<void> heart() async {
    if(sendingHeart)return;
    setState(()=>sendingHeart=true);
    try{await action(info['liked']==true?'unheart':'heart');}
    finally{if(mounted)setState(()=>sendingHeart=false);}
  }
  Future<void> viewers() async {
    if (viewingAudience || finished) return;
    viewingAudience = true;
    final resume = player.value.isPlaying;
    try {
      if (resume) await player.pause();
      if (!mounted || !await action('list') || !mounted) return;
    final names=List<String>.from(info['viewers']??[]);
    final hearts=List<String>.from(info['hearts']??[]);
    await showModalBottomSheet<void>(context:context,showDragHandle:true,builder:(_)=>SafeArea(
      child:ListView(shrinkWrap:true,padding:const EdgeInsets.symmetric(horizontal:16),children:[
        ListTile(title:Text('المشاهدون (${names.length})')),
        if(names.isEmpty) const ListTile(title:Text('بعد ماكو مشاهدات')),
        for(final name in names) ListTile(leading:const Icon(Icons.visibility_outlined),title:Text(name)),
        ListTile(title:Text('القلوب (${hearts.length})')),
        for(final name in hearts) ListTile(leading:const Icon(Icons.favorite,color:Colors.pink),title:Text(name)),
      ])));
    } finally {
      viewingAudience = false;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        if (player.value.isCompleted) {
          update();
        } else if (resume) {
          await player.play();
        }
      }
    }
  }
  @override
  void dispose(){
    final client = widget.client;
    player.removeListener(update);
    unawaited(player.dispose().whenComplete(() async {
      if (client.joined) await RoohKeepAlive.setAudioRoute(true);
    }));
    super.dispose();
  }
  /* ═══ «رتب العرض مال الستوري بعد اكثر» (6.59.16) ═══
   * مثل تطبيقات الستوري المعروفة:
   *  • ضغطة على طرف الشاشة = الستوري الجاية/السابقة، والنص = إيقاف/تشغيل.
   *  • ضغط مطوّل = إيقاف مؤقت (والأزرار تختفي)، ورفع الإصبع = يكمل.
   *  • سحب لجوه = إغلاق.
   *  • فوك: أشرطة التقدم، الاسم ووقت النشر، الصوت والإغلاق.
   *  • جوه: لصاحب الستوري عدد المشاهدات والقلوب (تفتح القائمة)، وللباقي
   *    زر القلب. */
  bool holding = false;

  /// «تظهر صورة الشخص الدائرية بدل أول حرف من اسمه»: صورة ملفه، وإذا ما
  /// عنده صورة فأيقونته، وإذا لا هذا ولا هذا فأول حرف مثل قبل.
  Widget _storyAvatar(String initial) {
    final live = widget.client.memberByDevice(widget.member.deviceId) ?? widget.member;
    final photo = registeredProfileImageUrl(live.registeredProfileImage, widget.client.httpBase);
    final letter = Text(initial, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800));
    Widget inner;
    if (photo.isNotEmpty) {
      inner = Image.network(photo, width: 36, height: 36, fit: BoxFit.cover, cacheWidth: 160,
        errorBuilder: (_, _, _) => Center(child: letter));
    } else if (live.avatar.trim().isNotEmpty) {
      inner = Center(child: avatarVisual(live.avatar, size: 30));
    } else {
      inner = Center(child: letter);
    }
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFFA850EF),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: ClipOval(child: SizedBox(width: 36, height: 36, child: inner)),
    );
  }

  String _ago() {
    final at = (info['createdAt'] as num?)?.toInt() ?? 0;
    if (at <= 0) return '';
    final diff = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at));
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes} د';
    if (diff.inHours < 24) return 'قبل ${diff.inHours} س';
    return 'قبل ${diff.inDays} يوم';
  }

  void _tapAt(TapUpDetails details, double width) {
    final x = details.localPosition.dx;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final leftSide = x < width * 0.3;
    final rightSide = x > width * 0.7;
    if (!leftSide && !rightSide) {
      if (player.value.isInitialized && !player.value.hasError) unawaited(togglePlayback());
      return;
    }
    final goNext = rtl ? leftSide : rightSide;
    if (goNext) {
      (widget.next ?? widget.onFinished)();
    } else if (widget.previous != null) {
      widget.previous!();
    } else if (player.value.isInitialized) {
      unawaited(player.seekTo(Duration.zero));
      unawaited(player.play());
    }
  }

  Future<void> _hold(bool down) async {
    if (!player.value.isInitialized || finished) return;
    setState(() => holding = down);
    if (down) {
      await player.pause();
    } else {
      await player.play();
      if (mounted) await syncRoomRoute();
    }
  }

  Future<void> _retry() async {
    setState(() => error = '');
    await start();
  }

  Widget _statChip(IconData icon, int count, {Color color = Colors.white}) => Material(
    color: Colors.black45,
    shape: const StadiumBorder(),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: viewers,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 6),
          Text('$count', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
        ]),
      ),
    ),
  );

  @override
  Widget build(BuildContext context){
    final value=player.value;
    final owner=info.containsKey('viewers');
    final failed = error.isNotEmpty || value.hasError;
    final paused = value.isInitialized && !value.isPlaying && !finished && !failed && !holding;
    final ago = _ago();
    final name = widget.member.name;
    final initial = name.trim().isEmpty ? '؟' : name.trim().characters.first;
    return Scaffold(backgroundColor:Colors.black,body:IconTheme(data:const IconThemeData(color:Colors.white),
      child:LayoutBuilder(builder:(context,box)=>GestureDetector(
        behavior:HitTestBehavior.opaque,
        onTapUp:(d)=>_tapAt(d,box.maxWidth),
        onLongPressStart:(_)=>unawaited(_hold(true)),
        onLongPressEnd:(_)=>unawaited(_hold(false)),
        onVerticalDragEnd:(d){ if((d.primaryVelocity ?? 0)>350) Navigator.maybePop(context); },
        child:Stack(fit:StackFit.expand,children:[
          Center(child: failed
            ? Column(mainAxisSize:MainAxisSize.min,children:[
                const Icon(Icons.error_outline,size:42,color:Colors.white70),
                const SizedBox(height:10),
                const Text('تعذّر تشغيل الفيديو',style:TextStyle(color:Colors.white,fontSize:16)),
                const SizedBox(height:12),
                OutlinedButton(
                  style:OutlinedButton.styleFrom(foregroundColor:Colors.white,side:const BorderSide(color:Colors.white54)),
                  onPressed:_retry, child:const Text('إعادة المحاولة')),
              ])
            : !value.isInitialized
              ? const SizedBox(width:34,height:34,child:CircularProgressIndicator(strokeWidth:2.6,color:Colors.white))
              : AspectRatio(aspectRatio:value.aspectRatio,child:VideoPlayer(player))),
          // تدرّج فوك وجوه حتى الكتابة تبين على أي فيديو.
          IgnorePointer(child:AnimatedOpacity(opacity:holding?0:1,duration:const Duration(milliseconds:150),
            child:const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
              begin:Alignment.topCenter,end:Alignment.bottomCenter,
              stops:[0,0.18,0.78,1],
              colors:[Color(0xB3000000),Color(0x00000000),Color(0x00000000),Color(0x99000000)],
            ))))),
          SafeArea(child:AnimatedOpacity(opacity:holding?0:1,duration:const Duration(milliseconds:150),
            child:Column(children:[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                child: Row(children: [
                  for (var i = 0; i < widget.total; i++) Expanded(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: LinearProgressIndicator(
                      minHeight: 2.6, borderRadius: BorderRadius.circular(3),
                      color: Colors.white, backgroundColor: Colors.white30,
                      value: i < widget.index ? 1 : i > widget.index || value.duration.inMilliseconds <= 0 ? 0 :
                          (value.position.inMilliseconds / value.duration.inMilliseconds).clamp(0.0, 1.0).toDouble(),
                    ),
                  )),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children:[
                  _storyAvatar(initial),
                  const SizedBox(width:9),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
                    Text(name,maxLines:1,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(color:Colors.white,fontSize:16.5,fontWeight:FontWeight.w800,
                        shadows:[Shadow(color:Colors.black54,blurRadius:4)])),
                    if (ago.isNotEmpty || widget.total > 1)
                      Text([if (ago.isNotEmpty) ago, if (widget.total > 1) '${widget.index+1}/${widget.total}'].join(' · '),
                        style:const TextStyle(color:Colors.white70,fontSize:12.5)),
                  ])),
                  IconButton(tooltip:widget.muted?'فتح الصوت':'كتم الصوت',
                    icon:Icon(widget.muted?Icons.volume_off_rounded:Icons.volume_up_rounded),onPressed:widget.toggleMute),
                  IconButton(tooltip:'إغلاق',icon:const Icon(Icons.close_rounded,size:28),onPressed:()=>Navigator.pop(context)),
                ]),
              ),
              const Spacer(),
              if (paused)
                IgnorePointer(child:Container(
                  width:68,height:68,
                  decoration:const BoxDecoration(color:Colors.black45,shape:BoxShape.circle),
                  child:const Icon(Icons.play_arrow_rounded,size:44,color:Colors.white))),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Row(children:[
                  if (owner) ...[
                    _statChip(Icons.visibility_outlined,(info['viewers'] as List).length),
                    const SizedBox(width:8),
                    _statChip(Icons.favorite,(info['hearts'] as List? ?? []).length,color:Colors.pinkAccent),
                  ],
                  const Spacer(),
                  if(info['canHeart']==true)
                    Material(color:Colors.black45,shape:const CircleBorder(),child:IconButton(
                      tooltip:'قلب',iconSize:30,onPressed:sendingHeart?null:heart,
                      icon:Icon(info['liked']==true?Icons.favorite:Icons.favorite_border,
                        color:info['liked']==true?Colors.pinkAccent:Colors.white))),
                ]),
              ),
            ]))),
        ]))))
    );
  }
}
