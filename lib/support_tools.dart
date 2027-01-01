import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:image_picker/image_picker.dart';

import 'avatar_icons.dart';
import 'country_icons.dart';
import 'console.dart' show ConsoleApi;
import 'glow_color_picker.dart';
import 'main.dart' show rankColorFor;
import 'voice_client.dart' show parseSupportNameColor;
import 'support_permissions.dart';
import 'member_status.dart';
import 'registered_profile.dart';
import 'rooh_text.dart';
import 'i18n.dart';

/* ═══════════════════════════════════════════════════════════════════
 *  أدوات لوحة الدعم الفني:
 *   • الأسماء الوهمية — أسماء تظهر بقائمة غرفة يختارها الدعم، مع رتبة
 *     ولون، ملف ملكي/عادي/بدون، صورة وأيقونة وحالة، ومعلومات مستخدم
 *     (معرف الاتصال، الدولة، المدة) يحددها الدعم أو تتولّد عشوائياً.
 *   • فريق الدعم الفني — حسابات دعم تدخل من البرنامج وتصير دعم بكل الغرف.
 *   • ايقافات البرنامج — ايقاف الخاص/الكاميرا/المستخدم بكامل البرنامج.
 * ═══════════════════════════════════════════════════════════════════ */

// نفس طابع اللوحة الفخم: عاجي دافئ + ذهبي غامق (تباين واضح مع الأبيض).
const _ink = Color(0xFF1D1A13);
const _mute = Color(0xFF787060);
const _line = Color(0xFFEAE3D2);
const _paper = Color(0xFFFAF7EF);
const _accent = Color(0xFF8A6A12);
const _red = Color(0xFFD64545);
const _green = Color(0xFF1FA35A);

const List<(int, String)> kFakeRanks = <(int, String)>[
  (0, 'زائر (بدون لون)'),
  (1, 'عضو'),
  (2, 'أدمن'),
  (3, 'سوبر أدمن'),
  (4, 'ماستر'),
  (5, 'ماستر بنت'),
  (6, 'صاحب الغرفة'),
  (7, 'ROOT'),
];

const List<(String, String)> kFakeProfileTypes = <(String, String)>[
  ('', 'بدون ملف'),
  ('protected', 'ملف عادي'),
  ('royal', 'ملف ملكي'),
];

const List<String> _randomCountries = <String>[
  'العراق', 'العراق', 'العراق', 'السعودية', 'الكويت', 'الأردن', 'مصر',
  'سوريا', 'لبنان', 'الإمارات', 'المغرب', 'تونس', 'اليمن', 'البحرين',
];

final math.Random _rng = math.Random();

String _randomConnectionId() => List<String>.generate(
  8,
  (_) => '0123456789ABCDEF'[_rng.nextInt(16)],
).join();

InputDecoration _input(String label, {String? hint, Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      suffixIcon: suffix,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _line),
      ),
    );

Widget _sectionTitle(String text) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
  child: Text(
    text,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w900,
      color: _accent,
    ),
  ),
);

void _toast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? _red : _ink,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Widget _emptyState(IconData icon, String title, String subtitle) => ListView(
  physics: const AlwaysScrollableScrollPhysics(),
  children: [
    const SizedBox(height: 80),
    Icon(icon, size: 54, color: _mute.withValues(alpha: 0.5)),
    const SizedBox(height: 12),
    Text(
      title,
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w900, color: _ink),
    ),
    const SizedBox(height: 6),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Text(
        subtitle,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: _mute, height: 1.6),
      ),
    ),
  ],
);

/* ═════════════════════════ الأسماء الوهمية ═════════════════════════ */

class SupportFakesView extends StatefulWidget {
  const SupportFakesView({super.key, required this.api, required this.rooms});
  final ConsoleApi api;
  final List<Map<String, dynamic>> rooms;

  @override
  State<SupportFakesView> createState() => _SupportFakesViewState();
}

class _SupportFakesViewState extends State<SupportFakesView> {
  List<Map<String, dynamic>> _fakes = [];
  String? _roomFilter;
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final r = await widget.api.get('/fakes', {
        'roomId': ?_roomFilter,
      });
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = (r['error'] ?? r['message'] ?? '').toString();
        _fakes = List<Map<String, dynamic>>.from(
          ((r['fakes'] ?? const []) as List).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'ما اتصلنا بالسيرفر';
      });
    }
  }

  Future<void> _edit([Map<String, dynamic>? fake]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => FakeMemberEditor(
          api: widget.api,
          rooms: widget.rooms,
          initial: fake,
          initialRoomId: _roomFilter ?? FakeMemberEditor.lastRoomId,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(Map<String, dynamic> fake) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          title: const Text('حذف الاسم الوهمي'),
          content: Text('تحذف «${fake['name']}» من الغرفة؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('الغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final r = await widget.api.post('/fakes/delete', {'id': fake['id']});
    if (!mounted) return;
    if (r['ok'] == true) {
      _toast(context, 'انحذف «${fake['name']}»');
      await _load();
    } else {
      _toast(context, (r['error'] ?? 'تعذر الحذف').toString(), error: true);
    }
  }

  Future<void> _toggleEnabled(Map<String, dynamic> fake) async {
    final r = await widget.api.post('/fakes/save', {
      'id': fake['id'],
      'enabled': fake['enabled'] == false,
    });
    if (!mounted) return;
    if (r['ok'] == true) {
      await _load();
    } else {
      _toast(context, (r['error'] ?? 'تعذر الحفظ').toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: _roomFilter,
                    isExpanded: true,
                    decoration: _input('الغرفة'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('كل الغرف'),
                      ),
                      for (final room in widget.rooms)
                        DropdownMenuItem<String?>(
                          value: (room['id'] ?? '').toString(),
                          child: Text(
                            (room['name'] ?? room['id']).toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      setState(() => _roomFilter = value);
                      unawaited(_load());
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                  ),
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                  label: const Text('اسم جديد'),
                ),
              ],
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(_error, style: const TextStyle(color: _red)),
            ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _fakes.isEmpty && !_loading
                  ? _emptyState(
                      Icons.groups_2_outlined,
                      'ماكو أسماء وهمية',
                      'اضغط «اسم جديد» وحدد الغرفة والاسم والرتبة ونوع الملف والصورة، '
                          'ومعلومات المستخدم اللي تظهر للمشرفين.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                      itemCount: _fakes.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) =>
                          _fakeCard(_fakes[index]),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fakeCard(Map<String, dynamic> fake) {
    final role = (fake['role'] as num?)?.toInt() ?? 0;
    final type = (fake['profileType'] ?? '').toString();
    final enabled = fake['enabled'] != false;
    final status = (fake['status'] ?? '').toString();
    final statusIcon = memberStatusIconAsset(status);
    final typeLabel = kFakeProfileTypes
        .firstWhere((t) => t.$1 == type, orElse: () => kFakeProfileTypes.first)
        .$2;
    final rankLabel = kFakeRanks
        .firstWhere((r) => r.$1 == role, orElse: () => kFakeRanks.first)
        .$2;
    final badge = type.isEmpty ? null : registeredProfileBadgeAsset(type);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _edit(fake),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  height: 52,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6E6E6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: (fake['avatar'] ?? '').toString().isEmpty
                            ? const Icon(Icons.person, color: _mute)
                            : avatarVisual(
                                (fake['avatar'] ?? '').toString(),
                                size: 34,
                              ),
                      ),
                      if (statusIcon != null)
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Image.asset(statusIcon, width: 18),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              (fake['name'] ?? '').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: rankColorFor(role),
                              ),
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 5),
                            Image.asset(badge, width: 18, height: 18),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${fake['roomName'] ?? ''} · $rankLabel · $typeLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: _mute),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'معرف ${fake['connectionId'] ?? ''} · ${fake['country'] ?? ''} · ${fake['minutes'] ?? 0} mins',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: _mute),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') unawaited(_edit(fake));
                    if (value == 'toggle') unawaited(_toggleEnabled(fake));
                    if (value == 'delete') unawaited(_delete(fake));
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(enabled ? 'اخفاء من الغرفة' : 'اظهار بالغرفة'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('حذف', style: TextStyle(color: _red)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شاشة إضافة/تعديل اسم وهمي.
class FakeMemberEditor extends StatefulWidget {
  const FakeMemberEditor({
    super.key,
    required this.api,
    required this.rooms,
    this.initial,
    this.initialRoomId,
  });

  final ConsoleApi api;
  final List<Map<String, dynamic>> rooms;
  final Map<String, dynamic>? initial;
  final String? initialRoomId;

  /// آخر غرفة انضاف بيها اسم وهمي — الاسم الجديد اللي بعده يبدي بنفس
  /// الغرفة (المستخدم: «لمن اضيف اسماء وهمية ليش ديرجعني من بداية اختار
  /// قائمة الغرفة»).
  static String? lastRoomId;

  @override
  State<FakeMemberEditor> createState() => _FakeMemberEditorState();
}

class _FakeMemberEditorState extends State<FakeMemberEditor> {
  final _name = TextEditingController();
  final _statusText = TextEditingController();
  final _connection = TextEditingController();
  final _country = TextEditingController();
  final _minutes = TextEditingController();
  final _realName = TextEditingController();
  final _city = TextEditingController();
  final _bio = TextEditingController();
  final _views = TextEditingController();
  final _talk = TextEditingController();
  final _presence = TextEditingController();

  String? _roomId;
  String _type = '';
  int _role = 0;
  String _avatar = 'avatar:0';
  String _status = '';
  String _gender = 'غير محدد';
  int _background = 0;
  bool _mic = false;
  bool _hand = false;
  bool _deafened = false;
  String _imageBase64 = '';
  bool _removeImage = false;
  String _existingImage = '';
  bool _saving = false;

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final f = widget.initial;
    _roomId = (f?['roomId'] ?? widget.initialRoomId)?.toString();
    if (_roomId != null &&
        !widget.rooms.any((r) => (r['id'] ?? '').toString() == _roomId)) {
      _roomId = null;
    }
    _name.text = (f?['name'] ?? '').toString();
    _type = (f?['profileType'] ?? '').toString();
    _role = (f?['role'] as num?)?.toInt() ?? 0;
    _avatar = (f?['avatar'] ?? 'avatar:0').toString();
    if (_avatar.isEmpty) _avatar = 'avatar:0';
    _status = (f?['status'] ?? '').toString();
    _statusText.text = (f?['statusText'] ?? '').toString();
    _connection.text = (f?['connectionId'] ?? _randomConnectionId()).toString();
    _country.text = (f?['country'] ?? 'العراق').toString();
    _minutes.text = (f?['minutes'] ?? (5 + _rng.nextInt(175))).toString();
    _realName.text = (f?['realName'] ?? '').toString();
    _city.text = (f?['city'] ?? '').toString();
    _bio.text = (f?['bio'] ?? '').toString();
    _gender = (f?['gender'] ?? 'غير محدد').toString();
    _views.text = (f?['views'] ?? 0).toString();
    _talk.text = (f?['talkCount'] ?? 0).toString();
    _presence.text = (f?['presence'] ?? 0).toString();
    _background = (f?['background'] as num?)?.toInt() ?? 0;
    _mic = f?['mic'] == true;
    _hand = f?['hand'] == true;
    _deafened = f?['deafened'] == true;
    _existingImage = (f?['image'] ?? '').toString();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _statusText,
      _connection,
      _country,
      _minutes,
      _realName,
      _city,
      _bio,
      _views,
      _talk,
      _presence,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _randomInfo() {
    setState(() {
      _connection.text = _randomConnectionId();
      _country.text = _randomCountries[_rng.nextInt(_randomCountries.length)];
      _minutes.text = '${3 + _rng.nextInt(240)}';
      _views.text = '${20 + _rng.nextInt(900)}';
      _talk.text = '${_rng.nextInt(400)}';
      _presence.text = '${30 + _rng.nextInt(70)}';
    });
  }

  Future<void> _pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 78,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final isJpeg =
          bytes.length > 3 &&
          bytes[0] == 0xFF &&
          bytes[1] == 0xD8 &&
          bytes[2] == 0xFF;
      if (!isJpeg || bytes.length > 256 * 1024) {
        if (mounted) {
          _toast(context, 'اختار صورة JPG أصغر من 256KB', error: true);
        }
        return;
      }
      setState(() {
        _imageBase64 = base64Encode(bytes);
        _removeImage = false;
      });
    } catch (_) {
      if (mounted) _toast(context, 'تعذر فتح الصور', error: true);
    }
  }

  Future<void> _save() async {
    if (_roomId == null) {
      _toast(context, 'اختار الغرفة', error: true);
      return;
    }
    if (_name.text.trim().isEmpty) {
      _toast(context, 'اكتب الاسم', error: true);
      return;
    }
    setState(() => _saving = true);
    final body = <String, dynamic>{
      if (_isEdit) 'id': widget.initial!['id'],
      'roomId': _roomId,
      'name': _name.text.trim(),
      'profileType': _type,
      'role': _role,
      'avatar': _avatar,
      'status': _status,
      'statusText': _statusText.text.trim(),
      'background': _background,
      'connectionId': _connection.text.trim(),
      'country': _country.text.trim(),
      'minutes': int.tryParse(_minutes.text.trim()) ?? 0,
      'realName': _realName.text.trim(),
      'gender': _gender,
      'city': _city.text.trim(),
      'bio': _bio.text.trim(),
      'views': int.tryParse(_views.text.trim()) ?? 0,
      'talkCount': int.tryParse(_talk.text.trim()) ?? 0,
      'presence': double.tryParse(_presence.text.trim()) ?? 0,
      'mic': _mic,
      'hand': _hand,
      'deafened': _deafened,
      if (_imageBase64.isNotEmpty) 'imageBase64': _imageBase64,
      if (_removeImage) 'removeImage': true,
    };
    try {
      final r = await widget.api.post('/fakes/save', body);
      if (!mounted) return;
      setState(() => _saving = false);
      if (r['ok'] == true) {
        FakeMemberEditor.lastRoomId = _roomId;
        Navigator.of(context).pop(true);
      } else {
        _toast(
          context,
          (r['error'] ?? r['message'] ?? 'تعذر الحفظ').toString(),
          error: true,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(context, 'ما اتصلنا بالسيرفر', error: true);
    }
  }

  Widget _choiceChips<T>(
    List<(T, String)> options,
    T selected,
    ValueChanged<T> onPick, {
    Color Function(T value)? colorOf,
  }) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (value, label) in options)
        ChoiceChip(
          label: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: selected == value
                  ? Colors.white
                  : (colorOf?.call(value) ?? _ink),
            ),
          ),
          selected: selected == value,
          selectedColor: colorOf?.call(value) ?? _accent,
          backgroundColor: Colors.white,
          side: const BorderSide(color: _line),
          showCheckmark: false,
          onSelected: (_) => setState(() => onPick(value)),
        ),
    ],
  );

  Widget _preview() {
    final badge = _type.isEmpty ? null : registeredProfileBadgeAsset(_type);
    final statusIcon = memberStatusIconAsset(_status);
    final background = _type == 'royal'
        ? registeredBackgroundAssetPath(_background)
        : null;
    return Container(
      height: 68,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
        image: background == null
            ? null
            : DecorationImage(
                image: AssetImage(background),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  Colors.white.withValues(alpha: 0.24),
                  BlendMode.srcOver,
                ),
              ),
      ),
      padding: const EdgeInsets.all(6),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCDCDC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: _imageBase64.isNotEmpty && _type.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              base64Decode(_imageBase64),
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                            ),
                          )
                        : avatarVisual(_avatar, size: 32),
                  ),
                  if (statusIcon != null)
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Image.asset(statusIcon, width: 19, height: 19),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name.text.isEmpty ? 'الاسم' : _name.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: rankColorFor(_role),
                    ),
                  ),
                  if (_type == 'royal' && _statusText.text.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        _statusText.text.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF888888),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_mic || _hand)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  _mic ? Icons.mic : Icons.back_hand,
                  color: _mic ? _green : const Color(0xFFE0A400),
                  size: 22,
                ),
              ),
            SizedBox(
              width: 30,
              child: badge == null
                  ? null
                  : Image.asset(badge, width: 24, height: 28),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: Scaffold(
        backgroundColor: _paper,
        appBar: AppBar(
          title: Text(_isEdit ? 'تعديل اسم وهمي' : 'اسم وهمي جديد'),
          backgroundColor: _ink,
          foregroundColor: Colors.white,
          actions: [
            TextButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded, color: Colors.white),
              label: const Text(
                'حفظ',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
          children: [
            _preview(),
            if (_saving) const LinearProgressIndicator(minHeight: 2),
            _sectionTitle('الغرفة والاسم'),
            DropdownButtonFormField<String>(
              initialValue: _roomId,
              isExpanded: true,
              decoration: _input('الغرفة اللي يظهر بيها'),
              items: [
                for (final room in widget.rooms)
                  DropdownMenuItem<String>(
                    value: (room['id'] ?? '').toString(),
                    child: Text(
                      (room['name'] ?? room['id']).toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _roomId = value),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _name,
              maxLength: 32,
              decoration: _input('الاسم'),
              onChanged: (_) => setState(() {}),
            ),
            _sectionTitle('الرتبة (لون الاسم)'),
            _choiceChips<int>(
              kFakeRanks,
              _role,
              (v) => _role = v,
              colorOf: (v) => v == 0 ? _ink : rankColorFor(v),
            ),
            _sectionTitle('نوع الملف (الأيقونة جنب الاسم)'),
            _choiceChips<String>(kFakeProfileTypes, _type, (v) => _type = v),
            _sectionTitle('الصورة الرمزية'),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 55,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final value = 'avatar:$index';
                  final on = _avatar == value;
                  return GestureDetector(
                    onTap: () => setState(() => _avatar = value),
                    child: Container(
                      width: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: on
                            ? _accent.withValues(alpha: 0.15)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: on ? _accent : _line,
                          width: on ? 2 : 1,
                        ),
                      ),
                      child: avatarVisual(value, size: 36),
                    ),
                  );
                },
              ),
            ),
            if (_type.isNotEmpty) ...[
              _sectionTitle('الصورة الشخصية (للملف)'),
              Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('اختيار صورة'),
                  ),
                  const SizedBox(width: 8),
                  if (_imageBase64.isNotEmpty ||
                      (_existingImage.isNotEmpty && !_removeImage))
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _imageBase64 = '';
                        _removeImage = true;
                      }),
                      icon: const Icon(Icons.delete_outline, color: _red),
                      label: const Text(
                        'حذف الصورة',
                        style: TextStyle(color: _red),
                      ),
                    ),
                ],
              ),
              if (_existingImage.isNotEmpty &&
                  !_removeImage &&
                  _imageBase64.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'عنده صورة محفوظة',
                    style: TextStyle(fontSize: 13, color: _mute),
                  ),
                ),
            ],
            _sectionTitle('الحالة (الأيقونة على الصورة)'),
            _choiceChips<String>(
              [for (final o in kMemberStatusOptions) (o.value, o.label)],
              _status,
              (v) => _status = v,
            ),
            if (_type == 'royal') ...[
              const SizedBox(height: 10),
              TextField(
                controller: _statusText,
                maxLength: 80,
                decoration: _input('الحالة المكتوبة تحت الاسم (للملكي)'),
                onChanged: (_) => setState(() {}),
              ),
              DropdownButtonFormField<int>(
                initialValue: _background,
                decoration: _input('خلفية الملكي'),
                items: [
                  const DropdownMenuItem(value: 0, child: Text('بدون خلفية')),
                  for (var i = 1; i <= registeredBackgroundCount; i++)
                    DropdownMenuItem(value: i, child: Text('خلفية $i')),
                ],
                onChanged: (v) => setState(() => _background = v ?? 0),
              ),
            ],
            _sectionTitle('بالقائمة'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('يظهر على المايك'),
              value: _mic,
              onChanged: (v) => setState(() {
                _mic = v;
                if (v) _hand = false;
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('رافع إيده (طلب المايك)'),
              value: _hand,
              onChanged: (v) => setState(() {
                _hand = v;
                if (v) _mic = false;
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('ميوت (كاتم السماع)'),
              subtitle: const Text('تطلع أيقونة الميوت جنب اسمه بقائمة الأعضاء'),
              value: _deafened,
              onChanged: (v) => setState(() => _deafened = v),
            ),
            Row(
              children: [
                Expanded(child: _sectionTitle('معلومات المستخدم')),
                TextButton.icon(
                  onPressed: _randomInfo,
                  icon: const Icon(Icons.casino_outlined, size: 18),
                  label: const Text('عشوائي'),
                ),
              ],
            ),
            TextField(
              controller: _connection,
              textDirection: TextDirection.ltr,
              decoration: _input(
                'معرف الاتصال',
                suffix: IconButton(
                  tooltip: 'توليد',
                  icon: const Icon(Icons.refresh),
                  onPressed: () =>
                      setState(() => _connection.text = _randomConnectionId()),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(controller: _country, decoration: _input('الدولة')),
            const SizedBox(height: 10),
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: _input('المدة بالغرفة (دقائق)'),
            ),
            if (_type.isNotEmpty) ...[
              _sectionTitle('الملف الشخصي'),
              TextField(
                controller: _realName,
                decoration: _input('الاسم الحقيقي'),
              ),
              const SizedBox(height: 10),
              _choiceChips<String>(
                const [
                  ('ذكر', 'ذكر'),
                  ('أنثى', 'أنثى'),
                  ('غير محدد', 'غير محدد'),
                ],
                _gender,
                (v) => _gender = v,
              ),
              const SizedBox(height: 10),
              TextField(controller: _city, decoration: _input('المدينة')),
              const SizedBox(height: 10),
              TextField(
                controller: _bio,
                maxLines: 3,
                maxLength: 240,
                decoration: _input('رسالتي'),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _views,
                      keyboardType: TextInputType.number,
                      decoration: _input('المشاهدات'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _talk,
                      keyboardType: TextInputType.number,
                      decoration: _input('التحدث'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _presence,
                      keyboardType: TextInputType.number,
                      decoration: _input('التواجد %'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: _saving ? null : _save,
              child: Text(_isEdit ? 'حفظ التعديل' : 'إضافة للغرفة'),
            ),
          ],
        ),
      ),
    );
  }
}

/* ═════════════════════════ فريق الدعم الفني ═════════════════════════ */

class SupportTeamView extends StatefulWidget {
  const SupportTeamView({super.key, required this.api, required this.isAppOwner,
    required this.canAddSupport, required this.actorPermissions});
  final ConsoleApi api;
  final bool isAppOwner;
  final bool canAddSupport;
  final Map<String, bool> actorPermissions;

  @override
  State<SupportTeamView> createState() => _SupportTeamViewState();
}

class _SupportTeamViewState extends State<SupportTeamView> {
  List<Map<String, dynamic>> _team = [];
  bool _canEdit = false;
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await widget.api.get('/support-team');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = (r['error'] ?? '').toString();
        _canEdit = r['canEdit'] == true && widget.canAddSupport;
        _team = List<Map<String, dynamic>>.from(
          ((r['team'] ?? const []) as List).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'ما اتصلنا بالسيرفر';
      });
    }
  }

  Future<void> _editMember([Map<String, dynamic>? member]) async {
    if (!_canEdit || (!widget.isAppOwner && member?['supportType'] == 'owner')) return;
    final user = TextEditingController(text: (member?['user'] ?? '').toString());
    final pass = TextEditingController();
    var supportType = member?['supportType'] == 'owner' ? 'owner' : 'support';
    // لون اسمه بالغرف (متوهج) — null = الذهبي الافتراضي.
    final savedColor = parseSupportNameColor(member?['nameColor']);
    Color? pickedColor = savedColor == null ? null : Color(savedColor);
    // لون «الضل» (التوهج) وقوته — null = نفس لون الاسم، القوة 5 = الافتراضي.
    final savedGlow = parseSupportNameColor(member?['nameGlow']);
    Color? pickedGlow = savedGlow == null ? null : Color(savedGlow);
    var pickedStrength =
        (member?['nameGlowStrength'] as num?)?.toInt().clamp(0, 10).toInt() ??
        5;
    final permissions = normalizeSupportPermissions(
      member?['permissions'],
      defaultValue: false,
    );
    // Never grant server ban to delegated staff, and never delegate privileges
    // that the creating account itself does not possess.
    bool canGrant(String key) => key != 'serverBan' &&
        (widget.isAppOwner || widget.actorPermissions[key] == true);
    for (final key in permissions.keys.toList()) {
      if (!canGrant(key)) permissions[key] = false;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          title: Text(member == null ? 'إضافة دعم فني' : 'تعديل ${member['user']}'),
          content: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (ctx, setDialogState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: user,
                enabled: member == null,
                decoration: _input('اسم الدخول (بالبرنامج)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pass,
                decoration: _input(
                  member == null ? 'الرمز' : 'رمز جديد (اختياري)',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: supportType,
                isExpanded: true,
                decoration: _input('نوع الحساب'),
                items: [
                  const DropdownMenuItem(value: 'support', child: Text('دعم فني')),
                  if (widget.isAppOwner)
                    const DropdownMenuItem(value: 'owner', child: Text('Owner مفوّض')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => supportType = value);
                  }
                },
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'لون الاسم بالغرف (متوهج)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: user,
                builder: (_, value, _) => GlowColorPicker(
                  value: pickedColor,
                  defaultColor: rankColorFor(8),
                  previewName: value.text.trim(),
                  onChanged: (color) => pickedColor = color,
                  glowValue: pickedGlow,
                  onGlowChanged: (color) => pickedGlow = color,
                  glowStrength: pickedStrength,
                  onGlowStrengthChanged: (v) => pickedStrength = v,
                ),
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                initiallyExpanded: member == null,
                title: const Text(
                  'صلاحيات الحساب',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
                children: [
                  for (final option in supportPermissionOptions)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(option.label, style: const TextStyle(fontSize: 12.5)),
                      value: permissions[option.key] == true,
                      onChanged: canGrant(option.key) ? (value) => setDialogState(
                        () => permissions[option.key] = value == true,
                      ) : null,
                    ),
                ],
              ),
            ],
          ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('الغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _accent),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final finalColor = pickedColor;
    final r = await widget.api.post('/support-team/save', {
      'user': user.text.trim(),
      'supportType': supportType,
      if (pass.text.isNotEmpty) 'pass': pass.text,
      'nameColor': finalColor == null ? '' : GlowColorPicker.hex(finalColor),
      'nameGlow': pickedGlow == null ? '' : GlowColorPicker.hex(pickedGlow!),
      'nameGlowStrength': pickedStrength,
      'permissions': permissions,
    });
    if (!mounted) return;
    if (r['ok'] == true) {
      // An older backend may acknowledge the save but silently drop the
      // permission map. Reload and compare the actual stored grants.
      final requestedUser = user.text.trim();
      await _load();
      if (!mounted) return;
      final saved = _team.where((m) =>
          (m['user'] ?? '').toString().toLowerCase() == requestedUser.toLowerCase());
      final record = saved.isEmpty ? null : saved.first;
      final actual = record?['permissions'];
      final matches = actual is Map &&
          record?['supportType'] == supportType &&
          permissions.entries.every((e) => actual.containsKey(e.key) && actual[e.key] == e.value);
      _toast(context, matches
          ? 'انحفظ $requestedUser بالصلاحيات المحددة'
          : 'السيرفر لم يؤكد حفظ نوع الحساب والصلاحيات؛ يلزم تحديث السيرفر',
          error: !matches);
    } else {
      _toast(context, (r['error'] ?? 'تعذر الحفظ').toString(), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> member) async {
    if (!_canEdit || (!widget.isAppOwner && member['supportType'] == 'owner')) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          title: const Text('حذف دعم فني'),
          content: Text('تحذف «${member['user']}» من فريق الدعم؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('الغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final r = await widget.api.post('/support-team/delete', {
      'user': member['user'],
    });
    if (!mounted) return;
    if (r['ok'] == true) {
      await _load();
    } else {
      _toast(context, (r['error'] ?? 'تعذر الحذف').toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'فريق الدعم الفني',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                if (_canEdit)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _accent),
                    onPressed: () => _editMember(),
                    icon: const Icon(Icons.support_agent_rounded, size: 19),
                    label: const Text('إضافة'),
                  ),
              ],
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_error, style: const TextStyle(color: _red)),
            ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _team.isEmpty && !_loading
                  ? _emptyState(
                      Icons.support_agent_outlined,
                      'ماكو دعم فني مضاف',
                      _canEdit
                          ? 'اضغط «إضافة» واكتب اسم ورمز — يدخل بيهم من البرنامج.'
                          : 'إضافة الدعم من الدعم الرئيسي أو صاحب البرنامج.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                      itemCount: _team.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final m = _team[index];
                        final online = m['online'] == true;
                        final custom = parseSupportNameColor(m['nameColor']);
                        final nameColor = custom == null
                            ? rankColorFor(8)
                            : Color(custom);
                        final glowArgb = parseSupportNameColor(m['nameGlow']);
                        final glowStrength =
                            (m['nameGlowStrength'] as num?)?.toInt() ?? 5;
                        return Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _line),
                          ),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFFFE9CC),
                              child: Icon(
                                Icons.support_agent_rounded,
                                color: Color(0xFF8A6A3A),
                              ),
                            ),
                            // اللوحة بلا ألوان: الاسم عادي، واللون اللي يطلع
                            // بالغرف بس دائرة صغيرة يمه (بالضل اللي اختاره).
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    (m['user'] ?? '').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16,
                                      color: Color(0xFF222222),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: m['supportType'] == 'owner'
                                        ? const Color(0xFFFFF1C7)
                                        : const Color(0xFFEAF2FF),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    m['supportType'] == 'owner' ? 'OWNER' : 'SUPPORT',
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: 'لون الاسم بالغرف',
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: nameColor,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: const Color(0xFFBBBBBB),
                                      ),
                                      boxShadow: [
                                        if (glowStrength > 0)
                                          BoxShadow(
                                            color: (glowArgb == null
                                                    ? nameColor
                                                    : Color(glowArgb))
                                                .withValues(alpha: 0.8),
                                            blurRadius: 1.2 * glowStrength,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Text(
                              online ? 'متصل الآن' : 'غير متصل',
                              style: TextStyle(
                                color: online ? _green : _mute,
                                fontSize: 13,
                              ),
                            ),
                            trailing: _canEdit && (widget.isAppOwner || m['supportType'] != 'owner')
                                ? PopupMenuButton<String>(
                                    onSelected: (v) {
                                      if (v == 'edit') unawaited(_editMember(m));
                                      if (v == 'delete') unawaited(_delete(m));
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('تعديل (الرمز / الاسم / اللون)'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text(
                                          'حذف',
                                          style: TextStyle(color: _red),
                                        ),
                                      ),
                                    ],
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/* ═════════════════════════ ايقافات البرنامج ═════════════════════════ */

class SupportGlobalStopsView extends StatefulWidget {
  const SupportGlobalStopsView({super.key, required this.api});
  final ConsoleApi api;

  @override
  State<SupportGlobalStopsView> createState() => _SupportGlobalStopsViewState();
}

class _SupportGlobalStopsViewState extends State<SupportGlobalStopsView> {
  List<Map<String, dynamic>> _stops = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await widget.api.get('/global-stops');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _stops = List<Map<String, dynamic>>.from(
          ((r['stops'] ?? const []) as List).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(String deviceId, [String scope = '']) async {
    final r = await widget.api.post('/global-stops/remove', {
      'deviceId': deviceId,
      if (scope.isNotEmpty) 'scope': scope,
    });
    if (!mounted) return;
    if (r['ok'] == true) {
      await _load();
    } else {
      _toast(context, (r['error'] ?? 'تعذر الالغاء').toString(), error: true);
    }
  }

  Widget _scopeChip(String deviceId, String scope, String label) => InputChip(
    label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    backgroundColor: const Color(0xFFFFEDED),
    side: const BorderSide(color: Color(0xFFF2C4C4)),
    deleteIcon: const Icon(Icons.close, size: 16),
    onDeleted: () => _remove(deviceId, scope),
  );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: Column(
        children: [
          const SizedBox(height: 6),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _stops.isEmpty && !_loading
                  ? _emptyState(
                      Icons.verified_user_outlined,
                      'ماكو ايقافات',
                      'محد موقوف بكامل البرنامج حالياً.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                      itemCount: _stops.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final e = _stops[index];
                        final dev = (e['deviceId'] ?? '').toString();
                        final at = DateTime.fromMillisecondsSinceEpoch(
                          (e['at'] as num?)?.toInt() ?? 0,
                        );
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      (e['name'] ?? 'عضو').toString(),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _remove(dev),
                                    child: const Text('الغاء الكل'),
                                  ),
                                ],
                              ),
                              Text(
                                'بواسطة ${e['byName'] ?? ''} · ${at.year}/${at.month}/${at.day} ${at.hour}:${at.minute.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _mute,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (e['all'] == true)
                                    _scopeChip(dev, 'all', 'المستخدم كامل'),
                                  if (e['dm'] == true)
                                    _scopeChip(dev, 'dm', 'الخاص'),
                                  if (e['camera'] == true)
                                    _scopeChip(dev, 'camera', 'الكاميرا'),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}


/* ═══════════ وضع الحماية (بوابة البرنامج) ═══════════
 * إذا صار خرق: يتفعّل، فكل جهاز دخل البرنامج قبل يدخل طبيعي، والجهاز
 * الجديد يطلعله «يرجى الانتظار للموافقة من قبل ادارة البرنامج» لحد ما
 * الدعم يوافق أو يرفض من هنا. */
class SupportLockdownCard extends StatefulWidget {
  const SupportLockdownCard({super.key, required this.api});
  final ConsoleApi api;

  @override
  State<SupportLockdownCard> createState() => _SupportLockdownCardState();
}

class _SupportLockdownCardState extends State<SupportLockdownCard> {
  bool _on = false;
  bool _blockClones = false;
  bool _blockEmulators = false;
  bool _loading = true;
  List<Map<String, dynamic>> _pending = [];
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && _on) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await widget.api.get('/lockdown');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _on = r['on'] == true;
        _blockClones = r['blockClones'] == true;
        _blockEmulators = r['blockEmulators'] == true;
        _pending = List<Map<String, dynamic>>.from(
          ((r['pending'] ?? const []) as List).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(bool value) async {
    final r = await widget.api.post('/lockdown', {'on': value});
    if (!mounted) return;
    if (r['ok'] == true) {
      _toast(
        context,
        value
            ? 'وضع الحماية شغّال — الأجهزة الجديدة تنتظر موافقتك'
            : 'وضع الحماية انطفى',
      );
      await _load();
    } else {
      _toast(context, (r['error'] ?? 'تعذر التغيير').toString(), error: true);
    }
  }

  /// «أوقف النواسخ بصورة عامة» (v6.59.66).
  Future<void> _toggleClones(bool value) async {
    final r = await widget.api.post('/clones', {'on': value});
    if (!mounted) return;
    if (r['ok'] == true) {
      _toast(
        context,
        value
            ? 'النواسخ موقوفة — النسخ المستنسخة ما تدخل'
            : 'النواسخ مسموحة',
      );
      await _load();
    } else {
      _toast(context, (r['error'] ?? 'تعذر التغيير').toString(), error: true);
    }
  }

  /// 6.59.81 «الغي جميع المحاكيات».
  Future<void> _toggleEmulators(bool value) async {
    final r = await widget.api.post('/emulators', {'on': value});
    if (!mounted) return;
    if (r['ok'] == true) {
      _toast(
        context,
        value
            ? 'المحاكيات موقوفة — BlueStacks وLDPlayer وNox وغيرها ما تدخل'
            : 'المحاكيات مسموحة',
      );
      await _load();
    } else if (r['statusCode'] == 404) {
      _toast(context, 'حدّث السيرفر أول (الخيار 2)', error: true);
    } else {
      _toast(context, (r['error'] ?? 'تعذر التغيير').toString(), error: true);
    }
  }

  Future<void> _answer(String deviceId, bool approve) async {
    final r = await widget.api.post('/lockdown/answer', {
      'deviceId': deviceId,
      'approve': approve,
    });
    if (!mounted) return;
    if (r['ok'] != true) {
      _toast(context, (r['error'] ?? 'تعذر').toString(), error: true);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _on ? const Color(0xFFFFF3E0) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _on ? const Color(0xFFFFA726) : const Color(0xFFE0E0E0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  _on ? Icons.shield_rounded : Icons.shield_outlined,
                  color: _on ? const Color(0xFFE65100) : _mute,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'وضع الحماية (بوابة البرنامج)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                if (_loading)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Switch(value: _on, onChanged: (v) => unawaited(_toggle(v))),
              ],
            ),
            const Divider(height: 18),
            Row(
              children: [
                Icon(
                  Icons.copy_all_rounded,
                  color: _blockClones ? const Color(0xFFC62828) : _mute,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'ايقاف النواسخ (النسخ المستنسخة)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                if (!_loading)
                  Switch(
                    value: _blockClones,
                    onChanged: (v) => unawaited(_toggleClones(v)),
                  ),
              ],
            ),
            const Text(
              'التطبيقات المزدوجة وParallel Space وApp Cloner ما تكدر تدخل '
              'لما يكون شغّال (الدعم الفني يدخل طبيعي).',
              style: TextStyle(fontSize: 12, color: _mute),
            ),
            const Divider(height: 18),
            Row(
              children: [
                Icon(
                  Icons.computer_rounded,
                  color: _blockEmulators ? const Color(0xFFC62828) : _mute,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'ايقاف جميع المحاكيات',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                if (!_loading)
                  Switch(
                    value: _blockEmulators,
                    onChanged: (v) => unawaited(_toggleEmulators(v)),
                  ),
              ],
            ),
            const Text(
              'BlueStacks وLDPlayer وNox وMuMu وMEmu وGenymotion ومحاكي أندرويد '
              'ستوديو ما تكدر تدخل لما يكون شغّال (الدعم الفني يدخل طبيعي). '
              'نسخة الحاسبة الأصلية مالتنا تدخل عادي.',
              style: TextStyle(fontSize: 12, color: _mute),
            ),
            if (_on && _pending.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'بانتظار الموافقة (${_pending.length})',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              for (final p in _pending)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${p['name'] ?? 'زائر'} — ${p['model'] ?? ''}'
                          '${(p['country'] ?? '').toString().isEmpty ? '' : ' — ${p['country']}'}'
                          '${(p['roomName'] ?? '').toString().isEmpty ? '' : ' — ${p['roomName']}'}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      IconButton(
                        tooltip: 'موافقة',
                        icon: const Icon(
                          Icons.check_circle,
                          color: Color(0xFF2E7D32),
                        ),
                        onPressed: () => unawaited(
                          _answer((p['deviceId'] ?? '').toString(), true),
                        ),
                      ),
                      IconButton(
                        tooltip: 'رفض',
                        icon: const Icon(Icons.cancel, color: Color(0xFFC62828)),
                        onPressed: () => unawaited(
                          _answer((p['deviceId'] ?? '').toString(), false),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/* ═══════════ نسخة الويب: الأعضاء والمسجلين بس ═══════════
 * المستخدم: «اريد خيار فقط بنسخة الويب اشغلة وطفي من لوحة الدعم الفني،
 * اذا شغلت الخيار محد يكدر يدخل فقط اذا جان عضو او مسجل — يعني زائر
 * ميطب». التطبيق (أندرويد/ويندوز) ما يتأثر. */
class SupportWebAccessCard extends StatefulWidget {
  const SupportWebAccessCard({super.key, required this.api});
  final ConsoleApi api;

  @override
  State<SupportWebAccessCard> createState() => _SupportWebAccessCardState();
}

class _SupportWebAccessCardState extends State<SupportWebAccessCard> {
  bool _on = false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final r = await widget.api.get('/web-access');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _on = r['membersOnly'] == true;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(bool value) async {
    if (_saving) return;
    setState(() => _saving = true);
    final r = await widget.api.post('/web-access', {'membersOnly': value});
    if (!mounted) return;
    setState(() => _saving = false);
    if (r['ok'] == true) {
      setState(() => _on = r['membersOnly'] == true);
      _toast(
        context,
        _on
            ? 'نسخة الويب صارت للأعضاء والمسجلين بس — الزائر ما يدخل'
            : 'نسخة الويب مفتوحة للكل',
      );
    } else {
      _toast(context, (r['error'] ?? 'تعذر التغيير').toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _on ? const Color(0xFFE3F2FD) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _on ? const Color(0xFF42A5F5) : const Color(0xFFE0E0E0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.language_rounded,
                  color: _on ? const Color(0xFF1565C0) : _mute,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'نسخة الويب: الأعضاء والمسجلين بس',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                if (_loading || _saving)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Switch(value: _on, onChanged: (v) => unawaited(_toggle(v))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ═══════════ غرفة المبيعات (زر «غرفة المبيعات» بالمزيد) ═══════════
 * المستخدم: «غرفة المبيعات من خيار المزيد خلي اكدر من لوحة الدعم الفني
 * احدد الغرفة يلي يطبون بيها — يضل ثابت ب المزيد». الزر يبقى بالمزيد،
 * والدعم يختار هنا أي غرفة يفتح. «بدون» = الزر يكول غير متاحة. */
class SupportSalesRoomCard extends StatefulWidget {
  const SupportSalesRoomCard({
    super.key,
    required this.api,
    required this.rooms,
  });
  final ConsoleApi api;
  final List<Map<String, dynamic>> rooms;

  @override
  State<SupportSalesRoomCard> createState() => _SupportSalesRoomCardState();
}

class _SupportSalesRoomCardState extends State<SupportSalesRoomCard> {
  String _roomId = '';
  String _roomName = '';
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final r = await widget.api.get('/sales-room');
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (r['error'] == null) {
          _roomId = (r['roomId'] ?? '').toString();
          _roomName = (r['roomName'] ?? '').toString();
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(String roomId) async {
    if (_saving || roomId == _roomId) return;
    setState(() => _saving = true);
    Map<String, dynamic> r;
    try {
      r = await widget.api.post('/sales-room', {'roomId': roomId});
    } catch (_) {
      r = const {'error': 'تعذر الاتصال بالسيرفر'};
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (r['ok'] == true) {
      setState(() {
        _roomId = (r['roomId'] ?? '').toString();
        _roomName = (r['roomName'] ?? '').toString();
      });
      _toast(
        context,
        _roomId.isEmpty
            ? 'انلغت غرفة المبيعات — الزر يكول غير متاحة'
            : 'غرفة المبيعات صارت: $_roomName',
      );
    } else {
      _toast(context, (r['error'] ?? 'تعذر الحفظ').toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rooms = <(String, String)>[
      for (final room in widget.rooms)
        if ((room['id'] ?? '').toString().isNotEmpty)
          (
            (room['id'] ?? '').toString(),
            (room['name'] ?? room['id'] ?? '').toString(),
          ),
    ];
    // الغرفة المحفوظة مو بالقائمة (القائمة بعدها ما وصلت): نخليها تبين.
    if (_roomId.isNotEmpty && !rooms.any((room) => room.$1 == _roomId)) {
      rooms.insert(0, (_roomId, _roomName.isEmpty ? _roomId : _roomName));
    }
    final active = _roomId.isNotEmpty;
    return Directionality(
      textDirection: roohUiDirection,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFFFF8E1) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? const Color(0xFFE0B341) : const Color(0xFFE0E0E0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.storefront_rounded,
                  color: active ? _accent : _mute,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'غرفة المبيعات (زر المزيد)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                if (_loading || _saving)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'اختر الغرفة اللي تنفتح لمن يدوسون «غرفة المبيعات» بالمزيد.',
              style: TextStyle(fontSize: 12.5, color: _mute, height: 1.5),
            ),
            DropdownButton<String>(
              value: _roomId,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              onChanged: _loading || _saving
                  ? null
                  : (value) => unawaited(_save(value ?? '')),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text(
                    'بدون (الزر يكول غير متاحة)',
                    style: TextStyle(color: _mute),
                  ),
                ),
                for (final room in rooms)
                  DropdownMenuItem<String>(
                    value: room.$1,
                    child: Text(
                      room.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ═══════════ الدول (لوحة الدعم) ═══════════
 * المستخدم: «ضيفلي خيار بلوحة الدعم الفني الدول — اكدر اضيف اي اسم دولة».
 * الدول الأصلية ثابتة؛ اللي يضيفها الدعم يكدر يعدل اسمها وعلمها أو يحذفها
 * (إذا ما بيها غرف). العلم إيموجي اختياري (مثلاً 🇺🇸)، وبلاه يطلع 🌍. */
class SupportCountriesView extends StatefulWidget {
  const SupportCountriesView({super.key, required this.api, this.onChanged});
  final ConsoleApi api;

  /// تغيّرت الدول — اللوحة تعيد تحميل قائمة الدول (إنشاء/نقل الغرف).
  final VoidCallback? onChanged;

  @override
  State<SupportCountriesView> createState() => _SupportCountriesViewState();
}

/// نافذة إضافة/تعديل دولة: «اكتب اسم الدولة» + «خيار ثاني اختار ايقونة
/// الدولة». الأيقونة تنختار وحدها إذا الاسم دولة معروفة، أو من شبكة كل
/// الدول (نفس شكل أيقونات الدول الأصلية)، وتنحفظ كإيموجي العلم.
class _CountryFormDialog extends StatefulWidget {
  const _CountryFormDialog({
    required this.title,
    required this.name,
    required this.flag,
  });

  final String title;
  final String name;
  final String flag;

  @override
  State<_CountryFormDialog> createState() => _CountryFormDialogState();
}

class _CountryFormDialogState extends State<_CountryFormDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  // 🌍 = بلا علم (الافتراضي بالسيرفر).
  late final TextEditingController _flag = TextEditingController(
    text: widget.flag.trim() == '🌍' ? '' : widget.flag,
  );

  /// الأيقونة انختارت وحدها من الاسم (تتبدل إذا تغيّر الاسم).
  bool _autoIcon = false;

  @override
  void initState() {
    super.initState();
    if (_flag.text.trim().isEmpty) _matchName(widget.name);
  }

  @override
  void dispose() {
    _name.dispose();
    _flag.dispose();
    super.dispose();
  }

  void _matchName(String value) {
    final manual = _flag.text.trim().isNotEmpty && !_autoIcon;
    if (manual) return;
    final match = matchCountryIcon(value);
    _flag.text = match?.flag ?? '';
    _autoIcon = match != null;
  }

  Future<void> _pickIcon() async {
    final current = countryCodeFromFlagEmoji(_flag.text);
    final picked = await showCountryIconPicker(
      context,
      selected: current,
      textDirection: roohUiDirection,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _flag.text = picked.flag;
      _autoIcon = false;
      if (_name.text.trim().length < 2) _name.text = picked.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final code = countryCodeFromFlagEmoji(_flag.text);
    final asset = countryIconAsset(code);
    final icon = countryIconFor(code);
    return AlertDialog(
      backgroundColor: _paper,
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 32,
              onChanged: (value) => setState(() => _matchName(value)),
              decoration: _input('اسم الدولة', hint: 'مثلاً: أمريكا'),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: asset != null
                        ? Image.asset(
                            asset,
                            width: 46,
                            height: 46,
                            fit: BoxFit.contain,
                          )
                        : Center(
                            child: Text(
                              _flag.text.trim().isEmpty
                                  ? '🌍'
                                  : _flag.text.trim(),
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(fontSize: 30),
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'أيقونة الدولة',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: _ink,
                          ),
                        ),
                        Text(
                          icon != null
                              ? (_autoIcon
                                    ? '${icon.name} — انختارت من الاسم'
                                    : icon.name)
                              : 'اختار من الشبكة أو اكتب الاسم',
                          maxLines: 2,
                          style: const TextStyle(fontSize: 12, color: _mute),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _pickIcon,
                    child: const Text('اختيار'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _flag,
              maxLength: 8,
              onChanged: (_) => setState(() => _autoIcon = false),
              decoration: _input(
                'العلم (اختياري)',
                hint: 'أو إيموجي العلم، مثلاً 🇺🇸',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(
            context,
          ).pop((_name.text.trim(), _flag.text.trim())),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _SupportCountriesViewState extends State<SupportCountriesView> {
  List<Map<String, dynamic>> _countries = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await widget.api.get('/countries');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _countries = List<Map<String, dynamic>>.from(
          ((r['countries'] ?? const []) as List).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      });
      if (r['error'] != null) {
        _toast(context, r['error'].toString(), error: true);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<(String, String)?> _askCountry({
    String title = 'إضافة دولة',
    String name = '',
    String flag = '',
  }) {
    return showDialog<(String, String)>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: _CountryFormDialog(title: title, name: name, flag: flag),
      ),
    );
  }

  Future<void> _run(
    Future<Map<String, dynamic>> Function() call,
    String done,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    Map<String, dynamic> r;
    try {
      r = await call();
    } catch (_) {
      r = const {'error': 'تعذر الاتصال بالسيرفر'};
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (r['ok'] == true) {
      _toast(context, done);
      widget.onChanged?.call();
      await _load();
    } else {
      _toast(context, (r['error'] ?? 'تعذر الحفظ').toString(), error: true);
    }
  }

  Future<void> _add() async {
    final result = await _askCountry();
    if (result == null || !mounted) return;
    if (result.$1.length < 2) {
      _toast(context, 'اكتب اسم الدولة', error: true);
      return;
    }
    await _run(
      () => widget.api.post('/country/add', {
        'name': result.$1,
        'flag': result.$2,
      }),
      'انضافت الدولة',
    );
  }

  Future<void> _edit(Map<String, dynamic> country) async {
    final result = await _askCountry(
      title: 'تعديل الدولة',
      name: (country['name'] ?? '').toString(),
      flag: (country['flag'] ?? '').toString(),
    );
    if (result == null || !mounted) return;
    if (result.$1.length < 2) {
      _toast(context, 'اكتب اسم الدولة', error: true);
      return;
    }
    await _run(
      () => widget.api.post('/country/update', {
        'code': country['code'],
        'name': result.$1,
        'flag': result.$2,
      }),
      'انحفظت الدولة',
    );
  }

  Future<void> _delete(Map<String, dynamic> country) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          backgroundColor: _paper,
          title: const Text('حذف الدولة'),
          content: Text('تحذف «${country['name'] ?? ''}»؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _red),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (sure != true || !mounted) return;
    await _run(
      () => widget.api.post('/country/delete', {'code': country['code']}),
      'انحذفت الدولة',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: roohUiDirection,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : _add,
                icon: const Icon(Icons.add_location_alt_rounded),
                label: const Text('إضافة دولة'),
              ),
            ),
          ),
          if (_loading || _busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                itemCount: _countries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final c = _countries[index];
                  final code = (c['code'] ?? '').toString();
                  final custom = c['custom'] == true;
                  final roomCount = (c['rooms'] as num?)?.toInt() ?? 0;
                  return Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _line),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 34,
                          height: 34,
                          child: Center(
                            child: countryFlagVisual(
                              code,
                              (c['flag'] ?? '🌍').toString(),
                              size: 30,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (c['name'] ?? code).toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  color: _ink,
                                ),
                              ),
                              Text(
                                custom
                                    ? 'مضافة · $roomCount غرفة'
                                    : 'أصلية · $roomCount غرفة',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _mute,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (custom) ...[
                          IconButton(
                            tooltip: 'تعديل',
                            onPressed: _busy ? null : () => _edit(c),
                            icon: const Icon(Icons.edit_rounded),
                            color: _accent,
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            onPressed: _busy ? null : () => _delete(c),
                            icon: const Icon(Icons.delete_outline_rounded),
                            color: _red,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
