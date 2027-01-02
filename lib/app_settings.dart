import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alert_sounds.dart';
import 'chat_design.dart';
import 'color_wheel.dart';
import 'room_theme.dart';
import 'system_arabic_font.dart';
import 'rooh_text.dart';
import 'i18n.dart';
import 'voice_client.dart';
import 'desktop_flag.dart';
import 'desktop_window.dart';
import 'avatar_icons.dart';
import 'member_status.dart';
import 'ref_dialog.dart' show showRefNotice;
import 'ref_popup_menu.dart'
    show RefMenuAlign, RefMenuEntry, refGlobalRectOf, showRefMenu;
import 'registered_profile.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show navigator, MediaDeviceInfo;

Color get _pink => activeRoomTheme.interfaceColor;
Color get _accent => activeRoomTheme.actionColor;
Color get _page => activeRoomTheme.pageColor;
const _ink = Color(0xFF292929);

class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({
    super.key,
    this.onSaved,
    this.client,
    this.onEditProfile,
    this.onProfilePhoto,
    this.onProfileGallery,
    this.onPermissions,
    this.windowSize,
    this.initialTab = 0,
  });

  /// التبويب اللي تنفتح عليه النافذة (1 = «تعديل الملف»).
  final int initialTab;
  final void Function(int textColor, double textSize)? onSaved;

  /// الحاسبة (نافذة «أنا»، الصور 21–24): الحالة والأيقونة من الغرفة.
  final VoiceClient? client;

  /// الحاسبة (Capture20/21): موجود = أنا اسم مسجل (تبويب «تعديل الملف»).
  final VoidCallback? onEditProfile;

  /// «صورة الملف» و«الصور» بتبويب «تعديل الملف».
  final VoidCallback? onProfilePhoto;
  final VoidCallback? onProfileGallery;

  /// «صلاحياتي» تحت يسار.
  final VoidCallback? onPermissions;

  /// حجم النافذة (تقصر بتبويب كلمة المرور).
  final ValueNotifier<Size>? windowSize;

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  static const _colors = <Color>[
    Color(0xFF18A5E0),
    Color(0xFF1717F5),
    Color(0xFFF10B15),
    Color(0xFF07851C),
    Color(0xFFA52A2A),
    Color(0xFF666666),
    Color(0xFFB643E8),
    Color(0xFFFFA500),
    Color(0xFFEF62AA),
    Color(0xFFE000D8),
    Color(0xFF88C8DD),
    Color(0xFF111111),
    Color(0xFF818000),
    Color(0xFF408080),
    Color(0xFFB38D7A),
    Color(0xFF8CBD73),
    Color(0xFFEA91A5),
    Color(0xFF14147D),
  ];

  int _color = 11;
  /// لون مختار من عجلة الألوان (غير الألوان الجاهزة). null = لون جاهز.
  int? _customColor;
  Color get _chosenColor =>
      _customColor != null ? Color(_customColor!) : _colors[_color];
  double _fontSize = 20;

  /// «من اكبر الخط خلي يكبر بعد»: الحاسبة لحد 40، الهاتف لحد 22.
  static double get _maxChatTextSize => roohDesktop ? 40 : 22;
  bool _boldText = false;
  /// «الخط المائل»: كلامي بالعام يطلع مائل للكل.
  bool _italicText = false;
  int _privateMode = 2;
  bool _callState = true;
  bool _pullAway = true;
  bool _oldText = true;
  bool _muteVoice = false;
  bool _muteTalking = false;
  bool _muteName = false;
  bool _mutePrivate = false;
  // أصوات انضم/غادر شغّالة افتراضياً (المستخدم يكدر يطفيها).
  bool _welcomeEnabled = false;
  String _welcomeText = defaultJoinWelcome;
  bool _entryExit = true;
  bool _micSounds = true;
  /// «الطمرة»: صوتي الشخصي لمن أصعد المايك.
  bool _tamraOn = false;
  bool _autoShare = VoiceClient.autoShareDefault;
  String _tamraName = '';
  bool _tamraBusy = false;
  String _language = 'العربية';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final savedTextColor = p.getInt('rooh.profile.textColor');
    final savedColorIndex = savedTextColor == null
        ? -1
        : _colors.indexWhere((color) => color.toARGB32() == savedTextColor);
    if (!mounted) return;
    setState(() {
      _color =
          (p.getInt('ui.sampleColor') ??
                  (savedColorIndex < 0 ? _color : savedColorIndex))
              .clamp(0, _colors.length - 1);
      _customColor = p.getInt('ui.customTextColor');
      _fontSize =
          p.getDouble('ui.messageSize') ??
          p.getDouble('rooh.chat.textSize') ??
          _fontSize;
      _boldText = p.getBool('ui.boldText') ?? _boldText;
      _italicText = p.getBool('ui.italicText') ?? _italicText;
      _privateMode = (p.getInt('ui.dmAcceptMode') ?? _privateMode).clamp(0, 2);
      _callState = p.getBool('ui.callState') ?? _callState;
      _pullAway = p.getBool('ui.pullAway') ?? _pullAway;
      _oldText = p.getBool('ui.oldText') ?? _oldText;
      _muteVoice = p.getBool('ui.muteVoice') ?? _muteVoice;
      _muteTalking = p.getBool('ui.muteTalking') ?? _muteTalking;
      _muteName = p.getBool('ui.muteName') ?? _muteName;
      _mutePrivate = p.getBool('ui.mutePrivate') ?? _mutePrivate;
      _welcomeEnabled = p.getBool(welcomeEnabledKey) ?? false;
      _welcomeText = p.getString(welcomeTextKey) ?? defaultJoinWelcome;
      _entryExit =
          p.getBool(RoohAlertSounds.entryExitPrefKey) ?? _entryExit;
      _micSounds = p.getBool(RoohAlertSounds.micPrefKey) ?? _micSounds;
      _tamraOn = p.getBool(VoiceClient.tamraOnKey) ?? false;
      _autoShare = p.getBool(VoiceClient.autoShareKey) ?? VoiceClient.autoShareDefault;
      _tamraName = p.getString(VoiceClient.tamraNameKey) ?? '';
      _language =
          roohLanguageCodeFor(p.getString('ui.language')) == kRoohLangEnglish
          ? 'English'
          : 'العربية';
      _loading = false;
    });
  }

  /// «لاغي الاشعارات الصوتية ودتظهر»: خيارات الأصوات تنحفظ وتشتغل فوراً
  /// من تضغطها، ما تنتظر زر «حفظ» (قبل إذا رجع بلا حفظ تبقى الأصوات).
  void _alertToggle(String key, bool value, VoidCallback apply) {
    setState(apply);
    unawaited(() async {
      try {
        final p = await SharedPreferences.getInstance();
        await p.setBool(key, value);
      } catch (_) {}
    }());
    final silencing = key.startsWith('ui.mute') ? value : !value;
    if (silencing) RoohAlertSounds.silence();
  }

  /* ═══ «الطمرة» ═══
   * «من افعلها يظهرلي اختر الطمرة من هاتفك — يجب أن تكون أقل من دقيقة
   * ونصف. بعد الحفظ من أصعد المايك بدل talk.mp3 الكل يسمع اللي سويته أنا».
   * تنحفظ فوراً (بلا زر «حفظ»). */
  void _tamraSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleTamra(bool on) async {
    if (_tamraBusy) return;
    if (on) {
      await _pickTamra();
      return;
    }
    setState(() => _tamraOn = false);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(VoiceClient.tamraOnKey, false);
      final client = VoiceClient.current;
      if (client != null && client.joined && await client.clearTamraOnServer()) {
        await p.setBool(VoiceClient.tamraSyncedKey, false);
      }
    } catch (_) {}
    _tamraSnack('تم إيقاف الطمرة — سيعود صوت المايك المعتاد');
  }

  Future<void> _pickTamra() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الطمرة'),
        content: const Text('اختر الطمرة من هاتفك\nيجب أن تكون أقل من دقيقة ونصف'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('اختيار')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    setState(() => _tamraBusy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'm4a', 'aac', 'ogg', 'opus', 'wav'],
        withData: true,
      );
      final file = picked?.files.single;
      final bytes = file?.bytes;
      if (file == null || bytes == null || bytes.isEmpty) return;
      if (bytes.length > VoiceClient.tamraMaxBytes) {
        _tamraSnack('حجم الطمرة كبير — يجب أن تكون أقل من دقيقة ونصف (2.5MB)');
        return;
      }
      // المدة: أقل من دقيقة ونص.
      if (!kIsWeb && file.path != null) {
        final probe = AudioPlayer();
        try {
          final duration = await probe.setFilePath(file.path!);
          if (duration != null && duration > const Duration(seconds: 90)) {
            _tamraSnack('مدة الطمرة ${duration.inSeconds} ثانية — يجب أن تكون أقل من دقيقة ونصف');
            return;
          }
        } catch (_) {
          _tamraSnack('تعذّرت قراءة الملف — اختر ملفاً صوتياً آخر');
          return;
        } finally {
          unawaited(probe.dispose());
        }
      }
      final ext = file.name.split('.').last.toLowerCase();
      final p = await SharedPreferences.getInstance();
      if (!kIsWeb) {
        final dir = await getApplicationSupportDirectory();
        final oldPath = p.getString(VoiceClient.tamraFileKey) ?? '';
        if (oldPath.isNotEmpty) {
          try { await File(oldPath).delete(); } catch (_) {}
        }
        final target = '${dir.path}${Platform.pathSeparator}rooh_tamra_${DateTime.now().millisecondsSinceEpoch}.$ext';
        await File(target).writeAsBytes(bytes, flush: true);
        await p.setString(VoiceClient.tamraFileKey, target);
      }
      await p.setString(VoiceClient.tamraNameKey, file.name);
      await p.setBool(VoiceClient.tamraOnKey, true);
      await p.setBool(VoiceClient.tamraSyncedKey, false);
      if (mounted) setState(() { _tamraOn = true; _tamraName = file.name; });
      final client = VoiceClient.current;
      if (client != null && client.joined) {
        final error = await client.uploadTamra(bytes, file.name);
        if (error == null) {
          await p.setBool(VoiceClient.tamraSyncedKey, true);
          _tamraSnack('تم حفظ الطمرة ✔ — عند صعودك إلى المايك سيسمعها الجميع');
        } else if (error == 'offline') {
          _tamraSnack('تم الحفظ — ستُرفع عند دخولك إلى غرفة');
        } else {
          _tamraSnack(error);
        }
      } else {
        _tamraSnack(kIsWeb
            ? 'ادخل إلى غرفة أولاً لرفع الطمرة'
            : 'تم الحفظ — ستُرفع عند دخولك إلى غرفة');
      }
    } catch (_) {
      _tamraSnack('تعذّر اختيار الطمرة');
    } finally {
      if (mounted) setState(() => _tamraBusy = false);
    }
  }

  Future<void> _save() async {
    final client = widget.client;
    if (roohDesktop && client != null) {
      if (_deskStatus != null && _deskStatus != client.profileStatus) {
        client.updatePublicProfile(status: _deskStatus);
      }
      if (_deskAvatar != null && _deskAvatar != client.selfAvatar) {
        client.changeAvatar(_deskAvatar!);
      }
    }
    final p = await SharedPreferences.getInstance();
    await p.setInt('ui.sampleColor', _color);
    await p.setDouble('ui.messageSize', _fontSize);
    await p.setInt('rooh.profile.textColor', _chosenColor.toARGB32());
    if (_customColor != null) {
      await p.setInt('ui.customTextColor', _customColor!);
    } else {
      await p.remove('ui.customTextColor');
    }
    // الحاسبة: الخط يكبر لحد 40 (العام كله يكبر وياه — الاسم والصورة
    // والوقت). الهاتف مثل ما هو (لحد 22).
    await p.setDouble(
      'rooh.chat.textSize',
      _fontSize.clamp(12, _maxChatTextSize).toDouble(),
    );
    await p.setBool('ui.boldText', _boldText);
    await p.setBool('ui.italicText', _italicText);
    await p.setInt('ui.dmAcceptMode', _privateMode);
    dmAcceptMode.value = _privateMode;
    await p.setBool('ui.callState', _callState);
    await p.setBool('ui.pullAway', _pullAway);
    await p.setBool('ui.oldText', _oldText);
    chatOldTextDesign.value = _oldText;
    if (_muteVoice || _muteTalking || _mutePrivate || _muteName || !_entryExit || !_micSounds) {
      RoohAlertSounds.silence();
    }
    await p.setBool('ui.muteVoice', _muteVoice);
    await p.setBool('ui.muteTalking', _muteTalking);
    await p.setBool('ui.muteName', _muteName);
    await p.setBool('ui.mutePrivate', _mutePrivate);
    await p.setBool(RoohAlertSounds.entryExitPrefKey, _entryExit);
    await p.setBool(RoohAlertSounds.micPrefKey, _micSounds);
    final greeting = _welcomeText.trim();
    joinWelcomeText = greeting.isEmpty ? defaultJoinWelcome : greeting;
    joinWelcomeEnabled = _welcomeEnabled;
    await p.setString(welcomeTextKey, joinWelcomeText);
    await p.setBool(welcomeEnabledKey, joinWelcomeEnabled);
    await p.setString('ui.language', _language);
    // تتطبق فوراً على كل البرنامج.
    applyRoohLanguage(roohLanguageCodeFor(_language));
    final textSize = _fontSize.clamp(12, _maxChatTextSize).toDouble();
    widget.onSaved?.call(_chosenColor.toARGB32(), textSize);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    if (roohDesktop) return _desktopSelfWindow();
    return Scaffold(
      backgroundColor: roohDesktop ? Colors.white : _page,
      appBar: roohDesktop
          ? const DesktopWindowTitleBar(title: 'الاعدادات')
          : AppBar(
        backgroundColor: _pink,
        foregroundColor: activeRoomTheme.actionTextColor,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: const Text(
          'الاعدادات',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 21),
        ),
        // سهم الرجوع يسار مثل المرجع.
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Image.asset(
              'assets/settings_icons/back.png',
              width: 30,
              height: 30,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: roohDesktop
          ? DesktopWindowFooter(
              buttons: [
                ('موافق', _save),
                ('الغاء', () => Navigator.of(context).pop()),
              ],
            )
          : SafeArea(
        top: false,
        child: Container(
          color: _pink,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              _bottomButton('حفظ', onPressed: _save, primary: true),
              const SizedBox(width: 14),
              _bottomButton(
                'الغاء',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: _pink))
          : ListView(
              padding: roohDesktop
                  ? const EdgeInsets.fromLTRB(10, 6, 10, 14)
                  : const EdgeInsets.fromLTRB(12, 12, 12, 28),
              children: [
                _sectionTitle('الخط'),
                _card([
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            // عجلة ألوان مثل المرجع.
                            GestureDetector(
                              onTap: _showColorPicker,
                              child: Container(
                                width: 30,
                                height: 30,
                                margin: const EdgeInsets.all(9),
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: SweepGradient(
                                    colors: [
                                      Color(0xFFE53935),
                                      Color(0xFFFFB300),
                                      Color(0xFFFDD835),
                                      Color(0xFF43A047),
                                      Color(0xFF00ACC1),
                                      Color(0xFF3949AB),
                                      Color(0xFF8E24AA),
                                      Color(0xFFE53935),
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 11,
                                    height: 11,
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              // نفس «العريض» مال رسائل العام والخاص بالضبط:
                              // وزن 700، وإذا خط الهاتف ما بيه عريض حقيقي
                              // نضيف التكرار الخفيف يمين ويسار. قبل جانت
                              // 900/500 بلا تكرار فبالهواتف اللي خطها ما
                              // بيه عريض «Test Message» ما جان يتغيّر.
                              child: Text(
                                'Test Message',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: _fontSize,
                                  fontStyle: _italicText ? FontStyle.italic : FontStyle.normal,
                                  fontWeight: _boldText
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: _chosenColor,
                                  shadows: _boldText && !SystemArabicFont.hasBold
                                      ? <Shadow>[
                                          Shadow(
                                            color: _chosenColor,
                                            offset: const Offset(0.6, 0),
                                          ),
                                          Shadow(
                                            color: _chosenColor,
                                            offset: const Offset(-0.6, 0),
                                          ),
                                        ]
                                      : null,
                                ),
                              ),
                            ),
                            const SizedBox(width: 48),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            const Text(
                              'عريض',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            _roohSwitch(
                              _boldText,
                              (v) => setState(() => _boldText = v),
                            ),
                          ],
                        ),
                        // رمز لون خطي — تضغطه وينتسخ (حتى ما تنساه).
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            icon: Icon(Icons.copy_rounded, size: 18, color: _chosenColor),
                            label: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                'رمز لونك  ${colorCode(_chosenColor)}',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                              ),
                            ),
                            onPressed: () {
                              unawaited(Clipboard.setData(ClipboardData(text: colorCode(_chosenColor))));
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(content: Text('انتسخ رمز اللون ${colorCode(_chosenColor)}')),
                              );
                            },
                          ),
                        ),
                        // «ضيفلي خيار الخط المائل تحت العريض: إذا فعلته
                        // يصير بس خطي مائل بالعام يشوفوه».
                        Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            const Text(
                              'مائل',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                            _roohSwitch(
                              _italicText,
                              (v) => setState(() => _italicText = v),
                            ),
                          ],
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            children: [
                              const Text('صغر', style: TextStyle(fontSize: 17)),
                              Expanded(
                                child: Slider(
                                  value: _fontSize.clamp(14, 30).toDouble(),
                                  min: 14,
                                  max: 30,
                                  activeColor: const Color(0xFF9E9E9E),
                                  inactiveColor: const Color(0xFFB0B0B0),
                                  thumbColor: const Color(0xFF1AA6C8),
                                  onChanged: (v) =>
                                      setState(() => _fontSize = v),
                                ),
                              ),
                              const Text('كبر', style: TextStyle(fontSize: 17)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
                _sectionTitle('الرسائل الخاصة'),
                _card([
                  _radio('رفض جميع الرسائل الخاصة', 0),
                  _divider(),
                  _radio('قبول فقط من الاعضاء والمسجلين', 1),
                  _divider(),
                  _radio('قبول جميع الرسائل الخاصة', 2),
                ]),
                _sectionTitle('عام'),
                _card([
                  _toggle(
                    'تحويل الحالة ل هاتف اثناء المكالمات',
                    _callState,
                    (v) => setState(() => _callState = v),
                  ),
                  _divider(),
                  _toggle(
                    'عند وجود مكالمه هاتفية اسحب مني',
                    _pullAway,
                    (v) => setState(() => _pullAway = v),
                  ),
                ]),
                _sectionTitle('تصميم النص'),
                _card([
                  _toggle(
                    'استخدام تصميم النص القديم',
                    _oldText,
                    (v) => setState(() => _oldText = v),
                  ),
                ]),
                _sectionTitle('الترحيب'),
                _card([
                  _toggle(
                    'الترحيب عند الضغط على إشعار الانضمام',
                    _welcomeEnabled,
                    (v) => setState(() => _welcomeEnabled = v),
                  ),
                  if (_welcomeEnabled)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                      child: TextFormField(
                        initialValue: _welcomeText,
                        onChanged: (text) => _welcomeText = text,
                        decoration: const InputDecoration(labelText: 'رسالة الترحيب'),
                      ),
                    ),
                ]),
                _sectionTitle('الاشعارات'),
                _card([
                  _toggle(
                    'الغاء التنبيهات الصوتية',
                    _muteVoice,
                    (v) => _alertToggle('ui.muteVoice', v, () => _muteVoice = v),
                  ),
                  _divider(),
                  _toggle(
                    'الغاء تنبيهات تذكير الاسم',
                    _muteName,
                    (v) => _alertToggle('ui.muteName', v, () => _muteName = v),
                  ),
                  // v6.59.71: «اثناء التحدث» والخاص والدخول/الخروج والمايك انشالت من الهاتف —
                  // «الغاء التنبيهات الصوتية» يسكّتهن كلهن (إلا تذكير الاسم).
                  _divider(),
                  if (!kIsWeb && (Platform.isAndroid || Platform.isWindows)) ...[
                    _toggle(
                        Platform.isWindows
                            ? 'ارسال صوت الحاسبة ويا المايك'
                            : 'مشاركة الصوت التلقائية',
                        _autoShare, (v) {
                      setState(() => _autoShare = v);
                      unawaited(() async {
                        try {
                          final p = await SharedPreferences.getInstance();
                          await p.setBool(VoiceClient.autoShareKey, v);
                        } catch (_) {}
                      }());
                    }),
                    _divider(),
                  ],
                  _toggle('الطمرة', _tamraOn, (v) => unawaited(_toggleTamra(v))),
                  if (_tamraOn || _tamraBusy)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _tamraBusy ? 'جارٍ تجهيز الطمرة…' : _tamraName,
                              textAlign: TextAlign.right,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, color: Color(0xFF707070)),
                            ),
                          ),
                          TextButton(
                            onPressed: _tamraBusy ? null : () => unawaited(_pickTamra()),
                            child: const Text('تغيير الطمرة'),
                          ),
                        ],
                      ),
                    ),
                ]),
                _sectionTitle('اللغة'),
                _card([
                  // لغتين حقيقيات بس: كل البرنامج يتحوّل (مو بس شكل).
                  for (final language in const ['العربية', 'English']) ...[
                    _languageRadio(language),
                    if (language != 'English') _divider(),
                  ],
                ]),
              ],
            ),
    );
  }

  /* ═══ نافذة «أنا» بالحاسبة (الصور 21–24 و Capture19) ═══
   * فوك: الاسم، والأيقونة بأسهمها، والحالات بعمودين. بعدها مربعات التأشير
   * (الخاص والتنبيهات…)، بعدها نوع المايك ونوع السماعات، وآخر شي مربع
   * الخط (B، I، اللون، A+، A، A-) وتحته «تجريب» بنفس الشكل. تحت: موافق /
   * الغاء. للمسجل فوك تبويبات: حسابي / تعديل الملف / تغيير كلمة المرور. */
  String? _deskStatus;
  String? _deskAvatar;
  String _deskMic = '';
  String _deskSpeaker = '';
  Future<List<MediaDeviceInfo>>? _deskDevices;

  static const _kDeskMicKey = 'ui.micDeviceId';
  static const _kDeskSpeakerKey = 'ui.speakerDeviceId';

  void _deskInit() {
    if (_deskDevices != null) return;
    final client = widget.client;
    _deskStatus = client?.profileStatus;
    _deskAvatar = client?.selfAvatar;
    _deskDevices = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        _deskMic = prefs.getString(_kDeskMicKey) ?? '';
        _deskSpeaker = prefs.getString(_kDeskSpeakerKey) ?? '';
      } catch (_) {}
      try {
        return await navigator.mediaDevices.enumerateDevices();
      } catch (_) {
        return <MediaDeviceInfo>[];
      }
    }();
  }

  /// يختار جهاز المايك/السماعة (ينحفظ، والسماعة تتطبق فوراً).
  Future<void> _deskPickDevice({required bool mic, required String id}) async {
    setState(() {
      if (mic) {
        _deskMic = id;
      } else {
        _deskSpeaker = id;
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      if (id.isEmpty) {
        await prefs.remove(mic ? _kDeskMicKey : _kDeskSpeakerKey);
      } else {
        await prefs.setString(mic ? _kDeskMicKey : _kDeskSpeakerKey, id);
      }
    } catch (_) {}
    if (id.isEmpty) return;
    try {
      await const MethodChannel('FlutterWebRTC.Method').invokeMethod<void>(
        mic ? 'selectAudioInput' : 'selectAudioOutput',
        <String, dynamic>{'deviceId': id},
      );
    } catch (_) {}
  }

  Widget _deskCheck(String text, bool value, ValueChanged<bool> onChanged) =>
      _desktopChoice(text, value, () => onChanged(!value));

  Widget _deskStatusRadio(MemberStatusOption option) => InkWell(
    onTap: () => setState(() => _deskStatus = option.value),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            (_deskStatus ?? '') == option.value
                ? Icons.radio_button_checked
                : Icons.radio_button_off,
            size: 18,
            color: (_deskStatus ?? '') == option.value
                ? const Color(0xFF222222)
                : const Color(0xFF8C8C8C),
          ),
          const SizedBox(width: 5),
          Text(
            option.label,
            textDirection: TextDirection.rtl,
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
          ),
        ],
      ),
    ),
  );

  Widget _deskAvatarBox() {
    final avatar = _deskAvatar ?? '';
    void step(int delta) {
      if (kAvatarChoices.isEmpty) return;
      var index = kAvatarChoices.indexOf(avatar);
      if (index < 0) index = 0;
      index = (index + delta) % kAvatarChoices.length;
      if (index < 0) index += kAvatarChoices.length;
      setState(() => _deskAvatar = kAvatarChoices[index]);
    }

    Widget arrow(IconData icon, int delta) => InkWell(
      onTap: () => step(delta),
      child: Icon(icon, size: 18, color: const Color(0xFF222222)),
    );
    return Container(
      width: 66,
      height: 70,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFBDBDBD)),
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: avatar.isEmpty
                  ? const Icon(Icons.person, size: 40, color: Color(0xFF3A9E9E))
                  : avatarVisual(avatar, size: 42),
            ),
          ),
          Row(
            textDirection: TextDirection.ltr,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              arrow(Icons.chevron_left, -1),
              arrow(Icons.chevron_right, 1),
            ],
          ),
        ],
      ),
    );
  }

  Widget _deskDeviceRow({
    required IconData icon,
    required String label,
    required bool mic,
    required List<MediaDeviceInfo> devices,
  }) {
    final kind = mic ? 'audioinput' : 'audiooutput';
    final list = devices.where((d) => d.kind == kind).toList();
    final selected = mic ? _deskMic : _deskSpeaker;
    final values = <String>{'', for (final d in list) d.deviceId};
    final current = values.contains(selected) ? selected : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              textAlign: TextAlign.left,
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
            ),
          ),
          Icon(icon, size: 22, color: const Color(0xFF2E7D32)),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFBDBDBD)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: current,
                  isExpanded: true,
                  isDense: true,
                  iconSize: 18,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF111111)),
                  items: [
                    const DropdownMenuItem<String>(
                      value: '',
                      child: Text('الافتراضي'),
                    ),
                    for (final d in list)
                      DropdownMenuItem<String>(
                        value: d.deviceId,
                        child: Text(
                          d.label.isEmpty ? d.deviceId : d.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                  ],
                  onChanged: (value) => unawaited(
                    _deskPickDevice(mic: mic, id: value ?? ''),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deskTextStyleBox() {
    Widget tool(Widget child, String tip, VoidCallback onTap, {bool on = false}) =>
        Tooltip(
          message: tip,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 28,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? const Color(0xFFD6E4F5) : null,
                border: on ? Border.all(color: const Color(0xFF8FB2DA)) : null,
              ),
              child: child,
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFBDBDBD)),
      ),
      child: Column(
        children: [
          Container(
            height: 30,
            color: const Color(0xFFF1F1F1),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              textDirection: TextDirection.ltr,
              children: [
                tool(
                  const Text(
                    'B',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                  'عريض',
                  () => setState(() => _boldText = !_boldText),
                  on: _boldText,
                ),
                tool(
                  const Text(
                    'I',
                    style: TextStyle(
                      fontSize: 16,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  'مائل',
                  () => setState(() => _italicText = !_italicText),
                  on: _italicText,
                ),
                tool(
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: _chosenColor,
                      border: Border.all(color: const Color(0xFF555555)),
                    ),
                  ),
                  'اللون',
                  () => unawaited(_showDesktopColorDialog()),
                ),
                const Spacer(),
                tool(
                  const Icon(Icons.text_increase, size: 20, color: Color(0xFF2479C2)),
                  'تكبير الخط',
                  () => setState(
                    () => _fontSize = (_fontSize + 2)
                        .clamp(12, _maxChatTextSize)
                        .toDouble(),
                  ),
                ),
                tool(
                  const Icon(Icons.text_fields, size: 18, color: Color(0xFF2479C2)),
                  'الحجم الأصلي',
                  () => setState(() => _fontSize = 20),
                ),
                tool(
                  const Icon(Icons.text_decrease, size: 18, color: Color(0xFF2479C2)),
                  'تصغير الخط',
                  () => setState(
                    () => _fontSize = (_fontSize - 2)
                        .clamp(12, _maxChatTextSize)
                        .toDouble(),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 64,
            child: Center(
              child: Text(
                'تجريب',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: _fontSize,
                  fontStyle: _italicText ? FontStyle.italic : FontStyle.normal,
                  fontWeight: _boldText ? FontWeight.w700 : FontWeight.w400,
                  color: _chosenColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// نافذة الألوان مثل ويندوز (الصورة 25): «Basic colors» 8×6، و«Custom
  /// colors» بيها ألوان البرنامج، و«Define Custom Colors >>» يفتح العجلة.
  Future<void> _showDesktopColorDialog() async {
    const basic = <int>[
      0xFFFF8080, 0xFFFFFF80, 0xFF80FF80, 0xFF00FF80, 0xFF80FFFF, 0xFF0080FF, 0xFFFF80C0, 0xFFFF80FF,
      0xFFFF0000, 0xFFFFFF00, 0xFF80FF00, 0xFF00FF40, 0xFF00FFFF, 0xFF0080C0, 0xFF8080C0, 0xFFFF00FF,
      0xFF804040, 0xFFFF8040, 0xFF00FF00, 0xFF008080, 0xFF004080, 0xFF8080FF, 0xFF800040, 0xFFFF0080,
      0xFF800000, 0xFFFF8000, 0xFF008000, 0xFF008040, 0xFF0000FF, 0xFF0000A0, 0xFF800080, 0xFF8000FF,
      0xFF400000, 0xFF804000, 0xFF004000, 0xFF004040, 0xFF000080, 0xFF000040, 0xFF400040, 0xFF400080,
      0xFF000000, 0xFF808000, 0xFF808040, 0xFF808080, 0xFF408080, 0xFFC0C0C0, 0xFF400040, 0xFFFFFFFF,
    ];
    int? pickedCustom = _customColor;
    int pickedIndex = _color;
    bool usePalette = _customColor == null;
    final result = await showDialog<String>(
      context: context,
      barrierColor: const Color(0x14000000),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocal) {
          bool isOn(int argb) => !usePalette && pickedCustom == argb;
          Widget swatch(Color color, bool on, VoidCallback onTap) => GestureDetector(
            onTap: onTap,
            child: Container(
              width: 22,
              height: 18,
              margin: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: color,
                border: Border.all(
                  color: on ? Colors.black : const Color(0xFF9A9A9A),
                  width: on ? 2 : 1,
                ),
              ),
            ),
          );
          return Center(
            child: Material(
              color: const Color(0xFFF0F0F0),
              elevation: 10,
              child: Container(
                width: 236,
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFF7A7A7A)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DesktopWindowTitleBar(
                      title: 'Color',
                      onClose: () => Navigator.of(dialogContext).pop(),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Basic colors:', style: TextStyle(fontSize: 12)),
                            const SizedBox(height: 3),
                            Wrap(
                              children: [
                                for (final argb in basic)
                                  swatch(Color(argb), isOn(argb), () => setLocal(() {
                                    usePalette = false;
                                    pickedCustom = argb;
                                  })),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text('Custom colors:', style: TextStyle(fontSize: 12)),
                            const SizedBox(height: 3),
                            Wrap(
                              children: [
                                for (var i = 0; i < _colors.length; i++)
                                  swatch(_colors[i], usePalette && pickedIndex == i, () => setLocal(() {
                                    usePalette = true;
                                    pickedIndex = i;
                                  })),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              height: 24,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  shape: const RoundedRectangleBorder(),
                                ),
                                onPressed: () => Navigator.of(dialogContext).pop('wheel'),
                                child: const Text(
                                  'Define Custom Colors >>',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF111111)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 24,
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        shape: const RoundedRectangleBorder(),
                                        side: const BorderSide(color: Color(0xFF2E7BD6)),
                                      ),
                                      onPressed: () => Navigator.of(dialogContext).pop('ok'),
                                      child: const Text(
                                        'OK',
                                        style: TextStyle(fontSize: 12, color: Color(0xFF111111)),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: SizedBox(
                                    height: 24,
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        shape: const RoundedRectangleBorder(),
                                      ),
                                      onPressed: () => Navigator.of(dialogContext).pop(),
                                      child: const Text(
                                        'Cancel',
                                        style: TextStyle(fontSize: 12, color: Color(0xFF111111)),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (!mounted) return;
    if (result == 'wheel') {
      await _showColorPicker();
      return;
    }
    if (result != 'ok') return;
    setState(() {
      if (usePalette) {
        _color = pickedIndex;
        _customColor = null;
      } else {
        _customColor = pickedCustom;
      }
    });
  }

  /* ═══ نافذة «أنا» بالحاسبة (Capture20 و Capture21) — v6.59.61 ═══
   * «شوف تعديل الملف الشخصي شون هنا يظهر، رتب الوضع هيج بنسخة حاسبة فقط…
   * مو خيار من زر أنا … وواجهات تغيير كلمة السر هيج»: نافذة وحدة بثلاث
   * تبويبات حقيقية — «عام» (الاعدادات اللي جانت)، «تعديل الملف» (الاسم،
   * الجنس، الميلاد، الجنسية، الاقامة، الحالة الاجتماعية، العمل، الروابط،
   * عني، تاريخ الانتهاء، «صورة الملف» و«الصور»)، و«تغيير كلمة المرور»
   * (الحالية، الكود، الجديدة، التأكيد). تحت: «صلاحياتي» يسار، و«الغاء»
   * و«موافق» يمين — «موافق» يحفظ كلشي تغيّر بالتبويبات. */
  late int _deskTab = widget.initialTab;
  bool _profileReady = false;
  bool _profileDirty = false;
  bool _socialLoaded = false;
  int _profileExpiresAt = 0;
  bool _pwBusy = false;
  final TextEditingController _pName = TextEditingController();
  final TextEditingController _pCountry = TextEditingController();
  final TextEditingController _pCity = TextEditingController();
  final TextEditingController _pWork = TextEditingController();
  final TextEditingController _pBio = TextEditingController();
  final TextEditingController _pStatus = TextEditingController();
  String _pGender = 'غير محدد';
  String _pSocialStatus = 'غير محدد';
  DateTime? _pBirthday;
  // «لون الحالة» (المميز) — v6.59.64.
  Color? _pStatusColor;
  final TextEditingController _pwCurrent = TextEditingController();
  final TextEditingController _pwNext = TextEditingController();
  final TextEditingController _pwConfirm = TextEditingController();

  static const List<(String, String)> _deskSocialSites = [
    ('facebook', 'Facebook'),
    ('instagram', 'Instagram'),
    ('youtube', 'Youtube'),
    ('x', 'Twitter'),
    ('tiktok', 'Tiktok'),
  ];
  final Map<String, TextEditingController> _pSocial = {
    for (final site in _deskSocialSites) site.$1: TextEditingController(),
  };
  final Map<String, bool> _pSocialOn = {
    for (final site in _deskSocialSites) site.$1: false,
  };

  @override
  void dispose() {
    for (final controller in <TextEditingController>[
      _pName,
      _pCountry,
      _pCity,
      _pWork,
      _pBio,
      _pStatus,
      _pwCurrent,
      _pwNext,
      _pwConfirm,
      ..._pSocial.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// أنا بقائمة أعضاء الغرفة.
  Member? get _selfMember {
    final client = widget.client;
    if (client == null) return null;
    for (final member in client.members) {
      if (member.id == client.selfId || member.deviceId == client.selfDeviceId) {
        return member;
      }
    }
    return null;
  }

  /// «تعديل الملف» للاسم المسجل بس.
  bool get _profileAllowed =>
      widget.client != null &&
      widget.onEditProfile != null &&
      (_selfMember?.registered ?? false);

  /// «تغيير كلمة المرور»: الاسم المسجل (كلمة مرور الاسم) أو حساب الغرفة.
  // v6.59.67: «الاعدادات ← تغيير كلمة المرور فقط للاسم المسجل» — كلمة
  // مرور الاسم المسجل. رمز الرتبة يتغيّر من قائمة «أنا ▾».
  bool get _passwordAllowed => _profileAllowed;

  void _profileInit() {
    if (_profileReady || !_profileAllowed) return;
    final member = _selfMember;
    if (member == null) return;
    _profileReady = true;
    _pName.text = member.registeredProfileRealName;
    _pCountry.text = member.registeredProfileCountry;
    _pCity.text = member.registeredProfileCity;
    _pWork.text = member.registeredProfileWork;
    _pBio.text = member.registeredProfileBio;
    _pStatus.text = member.registeredProfileStatusText;
    _pStatusColor =
        member.statusColor == null ? null : Color(member.statusColor!);
    _pGender = normalizeRegisteredProfileGender(member.registeredProfileGender);
    _pSocialStatus = normalizeRegisteredSocialStatus(
      member.registeredProfileSocialStatus,
    );
    final date = normalizeRegisteredBirthday(member.registeredProfileBirthday);
    _pBirthday = date.isEmpty ? null : DateTime.tryParse(date);
    unawaited(_profileLoadExtras(member.id));
  }

  /// الروابط وتاريخ الانتهاء من السيرفر.
  Future<void> _profileLoadExtras(String memberId) async {
    final client = widget.client;
    if (client == null) return;
    try {
      final response = await client.fetchRegisteredProfile(memberId);
      final profile = response['profile'];
      if (!mounted) return;
      if (response['ok'] != true || profile is! Map) {
        setState(() => _socialLoaded = true);
        return;
      }
      final social = profile['social'];
      setState(() {
        _profileExpiresAt = (profile['expiresAt'] as num?)?.toInt() ?? 0;
        if (social is Map) {
          for (final site in _deskSocialSites) {
            final link = (social[site.$1] ?? '').toString();
            _pSocial[site.$1]!.text = link;
            _pSocialOn[site.$1] = link.isNotEmpty;
          }
        }
        _socialLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _socialLoaded = true);
    }
  }

  void _deskSelectTab(int tab) {
    if (tab == 1) _profileInit();
    setState(() => _deskTab = tab);
    // النافذة تقصر بتبويب كلمة المرور (مثل Capture21) وترجع لطولها.
    widget.windowSize?.value = Size(390, tab == 2 ? 290 : 700);
  }

  String _birthdayIso() {
    final value = _pBirthday;
    if (value == null) return '';
    return '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
  }

  String _birthdayLabel() {
    final value = _pBirthday;
    if (value == null) return '';
    return '${value.day.toString().padLeft(2, '0')}/'
        '${value.month.toString().padLeft(2, '0')}/'
        '${value.year}';
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _pBirthday ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, now.month, now.day),
      helpText: 'اختيار تاريخ الميلاد',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _pBirthday = DateTime(selected.year, selected.month, selected.day);
      _profileDirty = true;
    });
  }

  Future<void> _pickOption(
    BuildContext anchor,
    List<String> options,
    String current,
    ValueChanged<String> onPicked,
  ) async {
    final picked = await showRefMenu<String>(
      context,
      anchorRect: refGlobalRectOf(anchor),
      align: RefMenuAlign.start,
      entries: [
        for (final option in options)
          RefMenuEntry(
            option,
            option,
            icon: Icon(
              option == current ? Icons.check : null,
              size: 16,
            ),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      onPicked(picked);
      _profileDirty = true;
    });
  }

  void _sendProfile() {
    final client = widget.client;
    if (client == null || !_profileReady) return;
    client.updateRegisteredProfile(
      realName: _pName.text.trim(),
      gender: _pGender,
      birthday: _birthdayIso(),
      country: _pCountry.text.trim(),
      city: _pCity.text.trim(),
      socialStatus: _pSocialStatus,
      work: _pWork.text.trim(),
      bio: _pBio.text.trim(),
      statusText: _pStatus.text.trim(),
      statusColor: _selfPremium
          ? (_pStatusColor == null ? '' : colorWheelHex(_pStatusColor!))
          : null,
      social: _socialLoaded
          ? {
              for (final site in _deskSocialSites)
                if (_pSocialOn[site.$1] == true &&
                    _pSocial[site.$1]!.text.trim().isNotEmpty)
                  site.$1: _pSocial[site.$1]!.text.trim(),
            }
          : null,
    );
  }

  bool get _passwordTyped =>
      _pwCurrent.text.isNotEmpty ||
      _pwNext.text.isNotEmpty ||
      _pwConfirm.text.isNotEmpty;

  /// يغيّر كلمة المرور؛ true = تغيّرت.
  Future<bool> _submitPassword() async {
    final client = widget.client;
    if (client == null || _pwBusy || !_passwordAllowed) return false;
    final current = _pwCurrent.text;
    final next = _pwNext.text;
    var problem = '';
    if (current.isEmpty || next.isEmpty || _pwConfirm.text.isEmpty) {
      problem = 'اكتب كلمة المرور الحالية والجديدة والتأكيد';
    } else if (next != _pwConfirm.text) {
      problem = 'تأكيد كلمة المرور الجديدة ما يطابق';
    } else if (next.contains(' ')) {
      problem = 'كلمة المرور الجديدة بدون فراغات';
    }
    if (problem.isNotEmpty) {
      await showRefNotice(context, problem);
      return false;
    }
    setState(() => _pwBusy = true);
    final result = await client.changeRegisteredPassword(current, '', next);
    if (!mounted) return false;
    setState(() => _pwBusy = false);
    final ok = result['ok'] == true;
    await showRefNotice(
      context,
      (result['message'] ?? (ok ? 'تم تغيير كلمة المرور' : 'تعذر التغيير'))
          .toString(),
    );
    if (ok) {
      _pwCurrent.clear();
      _pwNext.clear();
      _pwConfirm.clear();
    }
    return ok;
  }

  /// «موافق»: كلمة المرور (إذا انكتبت)، الملف (إذا تغيّر)، والاعدادات.
  Future<void> _deskOk() async {
    if (_pwBusy) return;
    if (_passwordTyped) {
      final changed = await _submitPassword();
      if (!changed || !mounted) return;
    }
    if (_profileDirty) _sendProfile();
    await _save();
  }

  /* ─── أدوات الرسم (بالبكسل من Capture20/21) ─── */
  static const Color _deskFieldLine = Color(0xFF7A7A7A);

  Widget _deskFieldBox({
    required Widget child,
    IconData? icon,
    Widget? leading,
    double height = 22,
  }) => Container(
    height: height,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: _deskFieldLine),
    ),
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        Container(
          width: leading != null || icon != null ? 22 : 6,
          margin: leading != null || icon != null
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
          color: leading != null || icon != null
              ? const Color(0xFFE6E6E6)
              : const Color(0xFFDDDDDD),
          alignment: Alignment.center,
          child: leading ??
              (icon == null
                  ? null
                  : Icon(icon, size: 15, color: const Color(0xFF6A6A6A))),
        ),
        const SizedBox(width: 4),
        Expanded(child: child),
      ],
    ),
  );

  Widget _deskInput(
    TextEditingController controller, {
    String hint = '',
    int? maxLength,
    bool obscure = false,
    bool profile = true,
  }) => TextField(
    controller: controller,
    maxLength: maxLength,
    obscureText: obscure,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.left,
    textAlignVertical: TextAlignVertical.center,
    style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
    onChanged: profile ? (_) => _profileDirty = true : null,
    decoration: InputDecoration(
      isDense: true,
      filled: false,
      counterText: '',
      hintText: hint.isEmpty ? null : hint,
      hintTextDirection: TextDirection.rtl,
      hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF8E8E8E)),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
    ),
  );

  Widget _deskLabelled(String label, Widget field, {double height = 28}) =>
      SizedBox(
        height: height,
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            SizedBox(
              width: 118,
              child: Text(
                '$label :',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 12, color: Color(0xFF1E1E1E)),
              ),
            ),
            Expanded(child: field),
          ],
        ),
      );

  Widget _deskPickerField(
    IconData icon,
    String value,
    void Function(BuildContext anchor) onTap,
  ) => Builder(
    builder: (anchor) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(anchor),
        child: _deskFieldBox(
          icon: icon,
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF111111),
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_drop_down,
                size: 18,
                color: Color(0xFF555555),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _deskSocialLogo(String key) {
    final asset = switch (key) {
      'facebook' => 'assets/reference_icons/fb.png',
      'instagram' => 'assets/reference_icons/inst.png',
      'youtube' => 'assets/reference_icons/yt.png',
      'x' => 'assets/reference_icons/twt.png',
      _ => null,
    };
    if (asset != null) {
      return Image.asset(asset, width: 17, height: 17, fit: BoxFit.contain);
    }
    return Container(
      width: 17,
      height: 17,
      color: Colors.black,
      alignment: Alignment.center,
      child: const Icon(Icons.music_note, size: 13, color: Colors.white),
    );
  }

  Widget _deskWindowButton(String label, VoidCallback? onTap,
          {double width = 162, double height = 24}) =>
      MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: width,
            height: height,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFFFFF), Color(0xFFE6E6E6)],
              ),
              border: Border.all(color: const Color(0xFF9C9C9C)),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: onTap == null
                    ? const Color(0xFF9A9A9A)
                    : const Color(0xFF111111),
              ),
            ),
          ),
        ),
      );

  /// المميز (premium): لون الحالة تحت الاسم.
  bool get _selfPremium => _selfMember?.registeredProfileType == 'premium';

  /// «لون الحالة ماكو؟ الألوان اللي سويناها» (v6.59.64): نفس عجلة الألوان
  /// الكاملة (48 لون + كود HEX) مال لون الغرفة.
  Future<void> _pickStatusColor() async {
    var picked = _pStatusColor ?? const Color(0xFF6F6F6F);
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('لون الحالة', textAlign: TextAlign.center),
        content: SizedBox(
          width: 300,
          child: SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ColorWheelPicker(
                initial: picked,
                size: 220,
                showPalette: true,
                onChanged: (color) => picked = color,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(2),
            child: const Text('الافتراضي'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(0),
            child: const Text('الغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(1),
            child: const Text('موافق'),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result == 0) return;
    setState(() {
      _pStatusColor = result == 2 ? null : picked;
      _profileDirty = true;
    });
  }

  /// «تعديل الملف» (Capture20).
  Widget _deskProfileTab() {
    if (!_profileAllowed) {
      return const Center(
        child: Text(
          'تعديل الملف للاسم المسجل فقط',
          style: TextStyle(fontSize: 13, color: Color(0xFF666666)),
        ),
      );
    }
    _profileInit();
    final days = _profileExpiresAt <= 0
        ? null
        : (DateTime.fromMillisecondsSinceEpoch(_profileExpiresAt)
                      .difference(DateTime.now())
                      .inHours /
                  24)
              .ceil()
              .clamp(0, 99999);
    return ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        children: [
          _deskLabelled(
            'الاسم',
            _deskFieldBox(
              icon: Icons.badge_outlined,
              child: _deskInput(_pName, maxLength: 40),
            ),
          ),
          // «حقل الحالة ما يظهر بتعديل الملف» (v6.59.63): نفس الهاتف —
          // الكلام اللي يطلع تحت الاسم.
          _deskLabelled(
            'الحالة',
            _deskFieldBox(
              icon: Icons.chat_bubble_outline,
              child: _deskInput(_pStatus, maxLength: 80),
            ),
          ),
          if (_selfPremium)
            _deskLabelled(
              'لون الحالة',
              Row(
                textDirection: TextDirection.ltr,
                children: [
                  Container(
                    width: 26,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _pStatusColor ?? const Color(0xFF6F6F6F),
                      border: Border.all(color: const Color(0xFF8A8A8A)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _pStatus,
                      builder: (_, value, _) => Text(
                        value.text.trim().isEmpty
                            ? 'نموذج الحالة'
                            : value.text.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _pStatusColor ?? const Color(0xFF6F6F6F),
                        ),
                      ),
                    ),
                  ),
                  _deskWindowButton(
                    'اختيار اللون',
                    () => unawaited(_pickStatusColor()),
                    width: 96,
                  ),
                ],
              ),
            ),
          _deskLabelled(
            'الجنس',
            _deskPickerField(
              Icons.wc,
              _pGender,
              (anchor) => unawaited(
                _pickOption(
                  anchor,
                  const ['ذكر', 'أنثى', 'غير محدد'],
                  _pGender,
                  (value) => _pGender = value,
                ),
              ),
            ),
          ),
          _deskLabelled(
            'تاريخ الميلاد',
            _deskPickerField(
              Icons.cake_outlined,
              _birthdayLabel(),
              (_) => unawaited(_pickBirthday()),
            ),
          ),
          _deskLabelled(
            'الجنسية',
            _deskFieldBox(
              icon: Icons.flag_outlined,
              child: _deskInput(_pCountry, maxLength: 48),
            ),
          ),
          _deskLabelled(
            'مكان الاقامة',
            _deskFieldBox(
              icon: Icons.location_on_outlined,
              child: _deskInput(_pCity, maxLength: 48),
            ),
          ),
          _deskLabelled(
            'الحالة الاجتماعية',
            _deskPickerField(
              Icons.favorite_border,
              _pSocialStatus,
              (anchor) => unawaited(
                _pickOption(
                  anchor,
                  registeredSocialStatuses,
                  _pSocialStatus,
                  (value) => _pSocialStatus = value,
                ),
              ),
            ),
          ),
          _deskLabelled(
            'العمل',
            _deskFieldBox(
              icon: Icons.work_outline,
              child: _deskInput(_pWork, maxLength: 64),
            ),
          ),
          const SizedBox(height: 14),
          for (final site in _deskSocialSites)
            SizedBox(
              height: 28,
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  SizedBox(
                    width: 118,
                    child: InkWell(
                      onTap: () => setState(() {
                        _pSocialOn[site.$1] = !(_pSocialOn[site.$1] ?? false);
                        _profileDirty = true;
                      }),
                      child: Row(
                        textDirection: TextDirection.ltr,
                        children: [
                          Icon(
                            _pSocialOn[site.$1] == true
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 16,
                            color: const Color(0xFF333333),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            site.$2,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF1E1E1E),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: _deskFieldBox(
                      leading: _deskSocialLogo(site.$1),
                      child: _socialLoaded
                          ? _deskInput(
                              _pSocial[site.$1]!,
                              hint: 'https://www.${site.$1 == 'x' ? 'twitter' : site.$1}.com',
                              maxLength: 200,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          const Text(
            'عني :',
            textAlign: TextAlign.left,
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 12, color: Color(0xFF1E1E1E)),
          ),
          const SizedBox(height: 4),
          Container(
            height: 70,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: _deskFieldLine),
            ),
            child: TextField(
              controller: _pBio,
              maxLength: 240,
              maxLines: null,
              expands: true,
              textAlign: TextAlign.left,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
              onChanged: (_) => _profileDirty = true,
              decoration: const InputDecoration(
                isDense: true,
                filled: false,
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.all(5),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (days != null)
            SizedBox(
              height: 22,
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  const SizedBox(
                    width: 118,
                    child: Text(
                      'تاريخ الانتهاء :',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 12, color: Color(0xFF1E1E1E)),
                    ),
                  ),
                  Text(
                    '$days days',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF111111),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: _deskWindowButton(
              'صورة الملف والخلفية',
              widget.onProfilePhoto,
            ),
          ),
          const SizedBox(height: 7),
          Align(
            alignment: Alignment.centerRight,
            child: _deskWindowButton('الصور', widget.onProfileGallery),
          ),
        ],
    );
  }

  /// «تغيير كلمة المرور» (Capture21).
  Widget _deskPasswordTab() {
    if (!_passwordAllowed) {
      return const Center(
        child: Text(
          'تغيير كلمة المرور للاسم المسجل أو حساب الغرفة',
          style: TextStyle(fontSize: 13, color: Color(0xFF666666)),
        ),
      );
    }
    // «حقل الكود حذفه لأن ما بيه فايدة» (v6.59.63).
    Widget box(TextEditingController controller, String hint,
            {bool enabled = true}) =>
        _deskFieldBox(
          height: 24,
          child: IgnorePointer(
            ignoring: !enabled,
            child: Opacity(
              opacity: enabled ? 1 : 0.45,
              child: _deskInput(
                controller,
                hint: hint,
                obscure: true,
                profile: false,
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        children: [
          _deskLabelled(
            'كلمة المرور الحالية',
            box(_pwCurrent, ''),
            height: 33,
          ),
          const SizedBox(height: 6),
          _deskLabelled(
            'كلمة المرور الجديدة',
            box(_pwNext, ': كلمة المرور الجديدة'),
            height: 33,
          ),
          _deskLabelled(
            'تأكيد كلمة المرور',
            box(_pwConfirm, 'تأكيد كلمة المرور'),
            height: 33,
          ),
        ],
      ),
    );
  }

  List<Widget> _deskGeneralChildren(
    VoiceClient? client,
    List<MemberStatusOption> statuses,
  ) => [
                      if (client != null) ...[
                        Text(
                          client.myName,
                          textAlign: TextAlign.left,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111111),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          textDirection: TextDirection.ltr,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _deskAvatarBox(),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Wrap(
                                textDirection: TextDirection.ltr,
                                spacing: 10,
                                children: [
                                  for (final option in statuses)
                                    SizedBox(
                                      width: 110,
                                      child: _deskStatusRadio(option),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      _deskCheck(
                        'رفض الرسائل الخاصة',
                        _privateMode == 0,
                        (v) => setState(() => _privateMode = v ? 0 : 2),
                      ),
                      _deskCheck(
                        'قبول الخاص من الاعضاء والمسجلين فقط',
                        _privateMode == 1,
                        (v) => setState(() => _privateMode = v ? 1 : 2),
                      ),
                      _deskCheck(
                        'الغاء التنبيهات الصوتية',
                        _muteVoice,
                        (v) => _alertToggle('ui.muteVoice', v, () => _muteVoice = v),
                      ),
                      _deskCheck(
                        'الغاء التنبيهات الصوتية عندما اتحدث',
                        _muteTalking,
                        (v) => _alertToggle('ui.muteTalking', v, () => _muteTalking = v),
                      ),
                      _deskCheck(
                        'الغاء تنبيهات الغرفة',
                        !_entryExit,
                        (v) => _alertToggle(
                          RoohAlertSounds.entryExitPrefKey,
                          !v,
                          () => _entryExit = !v,
                        ),
                      ),
                      _deskCheck(
                        'الغاء تنبيهات المايك',
                        !_micSounds,
                        (v) => _alertToggle(
                          RoohAlertSounds.micPrefKey,
                          !v,
                          () => _micSounds = !v,
                        ),
                      ),
                      _deskCheck(
                        'الغاء تنبيهات تذكير الاسم',
                        _muteName,
                        (v) => _alertToggle('ui.muteName', v, () => _muteName = v),
                      ),
                      _deskCheck(
                        'الغاء تنبيهات الرسائل الخاصة',
                        _mutePrivate,
                        (v) => _alertToggle('ui.mutePrivate', v, () => _mutePrivate = v),
                      ),
                      _deskCheck(
                        'استخدام تصميم النص القديم',
                        _oldText,
                        (v) => setState(() => _oldText = v),
                      ),
                      _deskCheck(
                        'الترحيب عند الضغط على إشعار الانضمام',
                        _welcomeEnabled,
                        (v) => setState(() => _welcomeEnabled = v),
                      ),
                      if (_welcomeEnabled)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(28, 0, 4, 4),
                          child: TextFormField(
                            initialValue: _welcomeText,
                            onChanged: (text) => _welcomeText = text,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                              hintText: 'رسالة الترحيب',
                            ),
                          ),
                        ),
                      // «بلا مشاركة، فوراً ياخذ الصوت من الحاسبة كامل»: صوت
                      // البرامج كله (الاغاني واليوتيوب) يطلع ويا المايك.
                      if (!kIsWeb && Platform.isWindows)
                        _deskCheck('بث صوت الجهاز تلقائياً مع المايك (الطلعة التالية)', _autoShare, (v) {
                          setState(() => _autoShare = v);
                          unawaited(() async {
                            try {
                              final p = await SharedPreferences.getInstance();
                              await p.setBool(VoiceClient.autoShareKey, v);
                            } catch (_) {}
                          }());
                        }),
                      _deskCheck('الطمرة', _tamraOn, (v) => unawaited(_toggleTamra(v))),
                      if (_tamraOn || _tamraBusy)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(28, 0, 4, 2),
                          child: Row(
                            textDirection: TextDirection.ltr,
                            children: [
                              Expanded(
                                child: Text(
                                  _tamraBusy ? 'جارٍ تجهيز الطمرة…' : _tamraName,
                                  textAlign: TextAlign.left,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF707070)),
                                ),
                              ),
                              TextButton(
                                onPressed: _tamraBusy ? null : () => unawaited(_pickTamra()),
                                child: const Text('تغيير الطمرة', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      FutureBuilder<List<MediaDeviceInfo>>(
                        future: _deskDevices,
                        builder: (context, snapshot) {
                          final devices = snapshot.data ?? const <MediaDeviceInfo>[];
                          return Column(
                            children: [
                              _deskDeviceRow(
                                icon: Icons.mic,
                                label: 'نوع المايك',
                                mic: true,
                                devices: devices,
                              ),
                              _deskDeviceRow(
                                icon: Icons.headphones,
                                label: 'نوع السماعات',
                                mic: false,
                                devices: devices,
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      _deskTextStyleBox(),
  ];

  Widget _desktopSelfWindow() {
    _deskInit();
    final client = widget.client;
    final statuses = kMemberStatusOptions;
    final frame = activeRoomTheme.interfaceColor;
    final frameText = activeRoomTheme.actionTextColor;
    // «تغيير كلمة المرور ما تظهر إلا للي عنده صلاحية» (v6.59.63): التبويب
    // اللي ما مسموح لك ينشال كامل (مو رمادي).
    final tabs = <(int, String, IconData, Color)>[
      (0, 'عام', Icons.settings, const Color(0xFF3C78B5)),
      if (_profileAllowed)
        (1, 'تعديل الملف', Icons.how_to_reg, const Color(0xFF2E73C6)),
      if (_passwordAllowed)
        (2, 'تغيير كلمة المرور', Icons.vpn_key, const Color(0xFFD9A40B)),
    ];
    if (!tabs.any((t) => t.$1 == _deskTab)) _deskTab = 0;
    Widget tab(int index) {
      final (id, label, icon, color) = tabs[index];
      final selected = _deskTab == id;
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => _deskSelectTab(id),
          child: Opacity(
            opacity: 1,
            child: Container(
              height: selected ? 32 : 30,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              decoration: BoxDecoration(
                gradient: selected
                    ? null
                    : const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFFFFFFF), Color(0xFFEDEDED)],
                      ),
                color: selected ? Colors.white : null,
                border: const Border(
                  top: BorderSide(color: Color(0xFFB0B0B0)),
                  left: BorderSide(color: Color(0xFFB0B0B0)),
                  right: BorderSide(color: Color(0xFFB0B0B0)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                children: [
                  Icon(icon, size: 19, color: color),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      color: const Color(0xFF111111),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final Widget body = switch (_deskTab) {
      1 => _deskProfileTab(),
      2 => _deskPasswordTab(),
      _ => ListView(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
        children: _deskGeneralChildren(client, statuses),
      ),
    };
    return Scaffold(
      backgroundColor: frame,
      appBar: DesktopWindowTitleBar(
        title: 'أنا',
        color: frame,
        textColor: frameText,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                  color: Colors.white,
                  alignment: Alignment.bottomLeft,
                  height: 34,
                  child: Row(
                    textDirection: TextDirection.ltr,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < tabs.length; i++) tab(i),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(6, 0, 6, 0),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFB0B0B0)),
                    ),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: body,
                    ),
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        if (widget.onPermissions != null)
                          _deskWindowButton(
                            'صلاحياتي',
                            widget.onPermissions,
                            width: 92,
                            height: 28,
                          ),
                        const Spacer(),
                        for (final (label, onTap) in <(String, VoidCallback?)>[
                          ('الغاء', () => Navigator.of(context).pop()),
                          (_pwBusy ? '...' : 'موافق', _pwBusy ? null : () => unawaited(_deskOk())),
                        ])
                          InkWell(
                            onTap: onTap,
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 70),
                              height: 40,
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: onTap == null
                                      ? frameText.withValues(alpha: 0.45)
                                      : frameText,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sectionTitle(String text) => roohDesktop
      ? Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 3),
          child: Text(
            text,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF333333),
            ),
          ),
        )
      : Padding(
    padding: const EdgeInsets.fromLTRB(8, 14, 8, 7),
    child: Text(
      text,
      textAlign: TextAlign.right,
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w900,
        color: Color(0xFF707070),
      ),
    ),
  );

  /* «خلي الوان الخط اكدر انسخ رمز خاص بيها — كل لون خط بي رقم أو رمز معين
   * حتى ما انسى لون خطي»: كل لون (الجاهز والعجلة) رمزه مثل #E53935. تنسخه،
   * وتكتبه بعدين يرجع نفس اللون بالضبط. */
  static String colorCode(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static Color? parseColorCode(String raw) {
    final hex = raw.trim().replaceAll('#', '').replaceAll(' ', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return Color(0xFF000000 | int.parse(hex, radix: 16));
  }

  /// اختيار لون الخط: الألوان الجاهزة + عجلة ألوان كاملة + الرمز.
  Future<void> _showColorPicker() async {
    Color wheelColor = _chosenColor;
    final codeCtrl = TextEditingController(text: colorCode(_chosenColor));
    Color? typedColor;
    final selected = await showDialog<int>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: activeRoomTheme.isRoomActive
            ? activeRoomTheme.roomMenuSurfaceColor
            : Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 36),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 7,
                alignment: WrapAlignment.center,
                children: List.generate(
                  _colors.length,
                  (i) => GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(i),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _colors[i],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _customColor == null && _color == i
                              ? Colors.white
                              : Colors.black12,
                          width: _customColor == null && _color == i ? 3 : 1,
                        ),
                        boxShadow: const [
                          BoxShadow(color: Colors.black12, blurRadius: 3),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Directionality(
                textDirection: TextDirection.ltr,
                child: ColorWheelPicker(
                  initial: wheelColor,
                  size: 220,
                  onChanged: (color) {
                    wheelColor = color;
                    codeCtrl.text = colorCode(color);
                  },
                ),
              ),
              const SizedBox(height: 6),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(-1),
                child: const Text('اختيار لون العجلة'),
              ),
              const SizedBox(height: 10),
              // رمز اللون: تنسخه وتحفظه، أو تكتبه وترجع لنفس اللون.
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 1),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(),
                          hintText: '#E53935',
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'نسخ الرمز',
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () {
                        unawaited(Clipboard.setData(ClipboardData(text: codeCtrl.text.trim())));
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          SnackBar(content: Text('انتسخ رمز اللون ${codeCtrl.text.trim()}')),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: () {
                  final parsed = parseColorCode(codeCtrl.text);
                  if (parsed == null) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(content: Text('الرمز لازم يكون 6 حروف/أرقام مثل #E53935')),
                    );
                    return;
                  }
                  typedColor = parsed;
                  Navigator.of(ctx).pop(-2);
                },
                child: const Text('استعمال هذا الرمز'),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (selected == -2 && typedColor != null) {
        final typed = typedColor!.toARGB32();
        final preset = _colors.indexWhere((c) => c.toARGB32() == typed);
        if (preset >= 0) {
          _customColor = null;
          _color = preset;
        } else {
          _customColor = typed;
        }
      } else if (selected < 0) {
        _customColor = wheelColor.withValues(alpha: 1).toARGB32();
      } else {
        _customColor = null;
        _color = selected;
      }
    });
  }

  Widget _roohSwitch(bool value, ValueChanged<bool> onChanged) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: Switch(
          value: value,
          onChanged: onChanged,
          thumbColor: WidgetStateProperty.all(_accent),
          trackColor: WidgetStateProperty.all(const Color(0xFFC9C9C9)),
          trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        ),
      );

  Widget _card(List<Widget> children) => roohDesktop
      ? Column(mainAxisSize: MainAxisSize.min, children: children)
      : Container(
    decoration: BoxDecoration(
      color: activeRoomTheme.chatColor,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(mainAxisSize: MainAxisSize.min, children: children),
  );

  Widget _divider() => roohDesktop
      ? const SizedBox.shrink()
      : const Padding(
    padding: EdgeInsets.symmetric(horizontal: 20),
    child: Divider(height: 1, color: Color(0xFFE0E0E0)),
  );

  Widget _radio(String text, int value) => roohDesktop
      ? _desktopChoice(
          text,
          _privateMode == value,
          () => setState(() => _privateMode = value),
          radio: true,
        )
      : InkWell(
    onTap: () => setState(() => _privateMode = value),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      child: Row(
        children: [
          Icon(
            _privateMode == value
                ? Icons.radio_button_checked
                : Icons.radio_button_off,
            color: _privateMode == value ? _accent : Colors.grey,
            size: 24,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  /// الحاسبة (الصورة 21): مربع تأشير/دائرة صغيرة وجنبها الكلام، سطر مرصوص.
  Widget _desktopChoice(
    String text,
    bool value,
    VoidCallback onTap, {
    bool radio = false,
  }) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          Icon(
            radio
                ? (value ? Icons.radio_button_checked : Icons.radio_button_off)
                : (value ? Icons.check_box : Icons.check_box_outline_blank),
            size: 17,
            color: value ? const Color(0xFF1F6FC5) : const Color(0xFF555555),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.left,
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _toggle(String text, bool value, ValueChanged<bool> onChanged) =>
      roohDesktop
      ? _desktopChoice(text, value, () => onChanged(!value))
      : Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _roohSwitch(value, onChanged),
          ],
        ),
      );

  Widget _languageRadio(String language) => roohDesktop
      ? _desktopChoice(
          language,
          _language == language,
          () => setState(() => _language = language),
          radio: true,
        )
      : InkWell(
    onTap: () => setState(() => _language = language),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Icon(
            _language == language
                ? Icons.radio_button_checked
                : Icons.radio_button_off,
            color: _language == language ? _accent : Colors.grey,
          ),
          const SizedBox(width: 10),
          Text(
            language,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _bottomButton(
    String label, {
    required VoidCallback onPressed,
    bool primary = false,
  }) => SizedBox(
    width: 112,
    height: 48,
    child: ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: activeRoomTheme.lightActionSurfaceColor,
        foregroundColor: activeRoomTheme.actionTextColor,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
    ),
  );
}
