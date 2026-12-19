import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'main.dart';
import 'music_library.dart';
import 'room_theme.dart';
import 'voice_client.dart';
import 'rooh_text.dart';
import 'i18n.dart';

/* ═══════════════════════════════════════════════════════════════
 * مكتبة الأغاني
 *
 * المستخدم: «ضيفلي مكتبة اكدر اضيف اغنية والكل يسمعه اللي بالروم،
 * خيار مثلا اغاني، اضيف اغنية من جهازي والكل يسمعه اللي بالروم».
 *
 * الطريقة:
 *   ١) تختار أغنية من جهازك
 *   ٢) تنرفع للسيرفر
 *   ٣) تنشغّل **لكل اللي بالغرفة بنفس اللحظة** — السيرفر يرسل وقت
 *      البدء، وكل واحد يزامن مشغّله عليه.
 * ═══════════════════════════════════════════════════════════════ */

const _kInk = Color(0xFF111827);
const _kMute = Color(0xFF6B7280);
const _kLine = Color(0xFFE5E7EB);
const _kPaper = Color(0xFFFFFFFF);
Color get _kSoft => activeRoomTheme.pageColor;
Color get _kRose => activeRoomTheme.barColor;
const _kGreen = Color(0xFF10B981);

Future<List<Map<String, dynamic>>> fetchRoomMusicTracks(
  VoiceClient client,
) async {
  final response = await http
      .get(
        Uri.parse('$kHttpBase/api/music/list').replace(
          queryParameters: {
            'device': client.selfDeviceId,
            'roomId': client.roomId,
          },
        ),
      )
      .timeout(const Duration(seconds: 20));
  final body =
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  return List<Map<String, dynamic>>.from(
    ((body['tracks'] ?? []) as List).map(
      (entry) => Map<String, dynamic>.from(entry),
    ),
  );
}

/* ─────────────── المشغّل ─────────────── */

/// مشغّل واحد لكل التطبيق — يزامن نفسه على وقت السيرفر.
class RoomMusic {
  RoomMusic._();
  static final RoomMusic i = RoomMusic._();

  String? currentId;
  String title = '', by = '', lastError = '', byDevice = '';
  bool playing = false, loading = false;
  double volume = 1, progress = 0;
  Duration total = Duration.zero, position = Duration.zero;
  Timer? _timer;
  final _listeners = <VoidCallback>{};
  void addListener(VoidCallback cb) => _listeners.add(cb);
  void removeListener(VoidCallback cb) => _listeners.remove(cb);
  void _notify() { for (final cb in _listeners.toList()) { cb(); } }

  Future<void> start({required String id, required String url, required String title,
    required String by, required int at, String byDevice = '', int durationMs = 0, double? volume, VoidCallback? onNaturalEnd}) async {
    currentId=id; this.title=title; this.by=by; this.byDevice=byDevice;
    if (volume != null) {
      this.volume=volume;
    }
    playing=true; total=Duration(milliseconds:durationMs); progress=0;
    _timer?.cancel();
    void tick() {
      position=Duration(milliseconds:(DateTime.now().millisecondsSinceEpoch-at).clamp(0,1<<40).toInt());
      if (total.inMilliseconds > 0) {
        progress=(position.inMilliseconds/total.inMilliseconds).clamp(0,1).toDouble();
      }
      _notify();
    }
    tick(); _timer=Timer.periodic(const Duration(seconds:1),(_)=>tick());
  }
  Future<void> stop() async {
    _timer?.cancel(); currentId=null; playing=false; byDevice=''; position=Duration.zero; _notify();
  }
  void setDuration(int ms) { total=Duration(milliseconds:ms); _notify(); }
  Future<void> setVolume(double value) async { volume=value.clamp(0,1).toDouble(); _notify(); }

  static String fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

/* ─────────────── الشاشة ─────────────── */

class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key, required this.client});
  final VoiceClient client;

  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends State<MusicScreen> {
  List<Map<String, dynamic>> _tracks = [];
  bool _loading = true;
  bool _uploading = false;
  double _upProgress = 0;
  String _err = '';

  @override
  void initState() {
    super.initState();
    RoomMusic.i.addListener(_onMusic);
    _load();
  }

  @override
  void dispose() {
    RoomMusic.i.removeListener(_onMusic);
    super.dispose();
  }

  void _onMusic() {
    if (mounted) {
      setState(() {});
    }
    /* لو غادرنا الغرفة واني مشغّل أغنية — نوقفها.
     *
     * المستخدم: «اني مشغل اغنية وطرت من الغرفة، الاغنية مكاعد توقف؟» */
    if (!widget.client.joined && RoomMusic.i.playing) {
      RoomMusic.i.stop();
    }
  }

  Future<void> _load() async {
    try {
      final tracks = await fetchRoomMusicTracks(widget.client);
      if (!mounted) {
        return;
      }
      setState(() {
        _tracks = tracks;
        _loading = false;
        _err = '';
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _err = 'ما وصلنا للسيرفر';
      });
    }
  }

  /* ── رفع الأغنية ──
   *
   * ⚠️ **النسخة الأولى كانت تفشل وتگول «تعذّر الرفع» بلا سبب.**
   *
   * السبب: كنا نبني `StreamedRequest` ونغذّيه من `openRead()` قبل
   * `send()` — وهذا الترتيب يعلّق أو يفشل على أندرويد.
   *
   * هسه نقرا الملف كامل ونرسله بـ`http.post` عادي، ونطبع **السبب
   * الحقيقي** لو فشل حتى نعرف شنو صار.
   */
  Future<void> _pickAndUpload() async {
    String picked = '';
    String pickedName = '';
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        withData: false,
      );
      if (res == null || res.files.isEmpty) {
        return;
      }
      final f = res.files.first;
      picked = f.path ?? '';
      pickedName = f.name;
      if (picked.isEmpty) {
        _toast('ما قدرنا نقرا الملف — جرّب ملف ثاني');
        return;
      }
    } catch (e) {
      _toast('تعذّر فتح الملفات: $e');
      return;
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _uploading = true;
      _upProgress = 0;
    });

    try {
      final file = File(picked);
      final size = await file.length();
      if (!mounted) {
        return;
      }
      if (size > 40 * 1024 * 1024) {
        setState(() => _uploading = false);
        _toast(
          'الملف كبير — الأقصى ٤٠ م.ب (حجمه ${(size / 1048576).toStringAsFixed(1)} م.ب)',
        );
        return;
      }
      if (size < 1024) {
        setState(() => _uploading = false);
        _toast('الملف فاضي أو تالف');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) {
        return;
      }
      setState(() => _upProgress = 0.5);

      final name = pickedName;
      final uri = Uri.parse('$kHttpBase/api/music/upload').replace(
        queryParameters: {
          'name': name,
          'device': widget.client.selfDeviceId,
          'roomId': widget.client.roomId,
        },
      );
      final r = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/octet-stream'},
            body: bytes,
          )
          .timeout(const Duration(minutes: 4));
      if (!mounted) {
        return;
      }
      setState(() {
        _uploading = false;
        _upProgress = 1;
      });

      Map<String, dynamic> m;
      try {
        m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        /* نطبع **جزء من الرد** حتى نعرف وين وصل الطلب بالضبط —
         * مثلاً صفحة ٤٠٤ تعني إن الرابط غلط. */
        final raw = utf8
            .decode(r.bodyBytes, allowMalformed: true)
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        _toast(
          'رد غير متوقع (${r.statusCode}): '
          '${raw.length > 90 ? '${raw.substring(0, 90)}...' : raw}',
        );
        return;
      }
      if (m['error'] != null) {
        _toast(m['error'].toString());
        return;
      }
      _toast('انضافت للمكتبة ✓');
      await _load();
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() => _uploading = false);
      /* نطبع السبب الحقيقي بدل «تعذّر الرفع» الغامضة. */
      final t = e.toString();
      if (t.contains('TimeoutException')) {
        _toast('الرفع تأخر — جرّب أغنية أصغر');
      } else if (t.contains('SocketException') || t.contains('Failed host')) {
        _toast('ما وصلنا للسيرفر — تأكد من الإنترنت');
      } else {
        _toast('تعذّر الرفع: $t');
      }
    }
  }

  void _playAdjacentTrack(int direction) {
    final index = adjacentMusicTrackIndex(
      _tracks,
      currentId: RoomMusic.i.currentId,
      direction: direction,
    );
    if (index < 0) {
      return;
    }
    final id = (_tracks[index]['id'] ?? '').toString();
    if (id.isNotEmpty) {
      widget.client.musicPlay(id);
    }
  }

  void _toast(String t) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(t),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final m = RoomMusic.i;
    final canControl =
        m.byDevice == widget.client.selfDeviceId && widget.client.micOn;
    final activeForMe = canControl && (m.playing || m.loading);
    final visibleTracks = withNowPlayingTrack(
      _tracks,
      currentId: activeForMe ? m.currentId : null,
      title: activeForMe ? m.title : '',
      by: activeForMe ? m.by : '',
      active: activeForMe,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeRoomTheme.systemOverlayStyle,
      child: Directionality(
        textDirection: roohUiDirection,
        child: Scaffold(
          backgroundColor: _kSoft,
          appBar: AppBar(
            backgroundColor: activeRoomTheme.interfaceColor,
            foregroundColor: activeRoomTheme.actionTextColor,
            elevation: 0,
            centerTitle: true,
            iconTheme: IconThemeData(color: activeRoomTheme.actionTextColor),
            title: Text(
              'الأغاني',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: activeRoomTheme.barTextColor,
              ),
            ),
          ),
          body: Column(
            children: [
              if (m.lastError.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(m.lastError, style: TextStyle(color: _kRose)),
                ),
              /* ── اللي ينشغّل هسه ── */
              if (activeForMe)
                Container(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _kInk,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.graphic_eq_rounded,
                            color: _kGreen,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  'شغّلها ${m.by}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.white60,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'الأغنية السابقة',
                                  onPressed: _tracks.isEmpty
                                      ? null
                                      : () => _playAdjacentTrack(-1),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 34,
                                    height: 34,
                                  ),
                                  icon: const Icon(
                                    Icons.skip_previous_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'الأغنية التالية',
                                  onPressed: _tracks.isEmpty
                                      ? null
                                      : () => _playAdjacentTrack(1),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 34,
                                    height: 34,
                                  ),
                                  icon: const Icon(
                                    Icons.skip_next_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'إيقاف الأغنية للجميع',
                                  onPressed: widget.client.musicStop,
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 34,
                                    height: 34,
                                  ),
                                  icon: Icon(
                                    Icons.stop_circle_rounded,
                                    color: _kRose,
                                    size: 26,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: m.progress.clamp(0.0, 1.0),
                          minHeight: 5,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            _kGreen,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            RoomMusic.fmt(m.position),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white54,
                            ),
                          ),
                          Text(
                            RoomMusic.fmt(m.total),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      const Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          'مستوى صوت الأغنية للجميع',
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(
                            Icons.volume_down_rounded,
                            size: 18,
                            color: Colors.white70,
                          ),
                          Expanded(
                            child: Slider(
                              value: m.volume.clamp(0.0, 1.0).toDouble(),
                              min: 0,
                              max: 1,
                              activeColor: _kGreen,
                              inactiveColor: Colors.white24,
                              onChanged: (value) =>
                                  unawaited(m.setVolume(value)),
                              onChangeEnd: widget.client.musicVolume,
                            ),
                          ),
                          const Icon(
                            Icons.volume_up_rounded,
                            size: 18,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

              /* ── زر الإضافة ── */
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: _uploading ? null : _pickAndUpload,
                          icon: _uploading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.library_music_rounded,
                                  size: 20,
                                ),
                          label: Text(
                            _uploading
                                ? 'ينرفع... ${(_upProgress * 100).round()}%'
                                : 'أضف أغنية من جهازي',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                activeRoomTheme.lightActionSurfaceColor,
                            foregroundColor: activeRoomTheme.actionTextColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: visibleTracks.isEmpty
                            ? ListView(
                                children: [
                                  const SizedBox(height: 60),
                                  Center(
                                    child: Text(
                                      _err.isEmpty
                                          ? 'ماكو أغاني بعد — أضف وحدة'
                                          : _err,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: _kMute,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  20,
                                ),
                                itemCount: visibleTracks.length,
                                itemBuilder: (_, i) => _row(
                                  visibleTracks[i],
                                  canControl: canControl,
                                ),
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> t, {required bool canControl}) {
    final id = (t['id'] ?? '').toString();
    final title = (t['title'] ?? '').toString();
    final on =
        canControl &&
        RoomMusic.i.currentId == id &&
        (RoomMusic.i.playing || RoomMusic.i.loading);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _kPaper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: on ? _kGreen : _kLine),
      ),
      child: ListTile(
        onTap: () {
          if (!widget.client.micOn &&
              widget.client.micHolder != widget.client.selfDeviceId &&
              !widget.client.micShared.contains(widget.client.selfDeviceId)) {
            _toast('اصعد على المايك أولاً حتى تشغّل الأغنية للغرفة');
            return;
          }
          widget.client.musicPlay(id);
        },
        leading: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? _kGreen.withValues(alpha: 0.15) : _kSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            on ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
            color: on ? _kGreen : _kMute,
            size: 20,
          ),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
        subtitle: Text(
          on
              ? (RoomMusic.i.loading
                    ? 'جاري تجهيز الأغنية للغرفة...'
                    : 'ينشغّل هسه — الكل يسمعه')
              : 'دوس حتى تسمعه الغرفة كلها',
          style: TextStyle(fontSize: 11.5, color: on ? _kGreen : _kMute),
        ),
        trailing: on
            ? IconButton(
                onPressed: () => widget.client.musicStop(),
                icon: Icon(Icons.stop_circle_rounded, color: _kRose),
              )
            : const Icon(
                Icons.play_circle_fill_rounded,
                color: _kInk,
                size: 30,
              ),
      ),
    );
  }
}
