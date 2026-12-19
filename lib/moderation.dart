import 'room_theme.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'main.dart';
import 'voice_client.dart';
import 'avatar_icons.dart';
import 'rooh_text.dart';

/* ====================================================================
   واجهات الإشراف — نفس الستايل الجديد (فاتح + وردي).
   ==================================================================== */

const _kSoft = Color(0xFFF5F5F5);
const _kBorder = Color(0xFFD6D6D6);
Color get _kPink => activeRoomTheme.barColor;
const _kDim = Color(0xFF777777);
const _kText = Color(0xFF1A1A1A);
const _kGreen = Color(0xFF4CAF50);

String _roleLabel(int rank) => switch (rank) {
  9 => 'صاحب البرنامج',
  8 => 'دعم فني',
  7 => 'ROOT',
  6 => 'ماستر رئيسي',
  5 => 'ماستر بنت',
  4 => 'ماستر',
  3 => 'سوبر أدمن',
  2 => 'أدمن',
  _ => 'عضو',
};

/// نسأل عن السبب (اختياري).
Future<String?> askReason(
  BuildContext context, {
  required String title,
  String hint = 'السبب (اختياري)',
  String confirm = 'تأكيد',
}) async {
  var typed = '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: const TextStyle(fontSize: 17, color: _kText)),
      content: TextFormField(
        autofocus: true,
        maxLength: 80,
        style: const TextStyle(fontSize: 15, color: _kText),
        onChanged: (v) => typed = v,
        onFieldSubmitted: (_) => Navigator.of(context).pop(true),
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
          filled: true,
          fillColor: _kSoft,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _kBorder),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('إلغاء', style: TextStyle(color: _kDim)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: activeRoomTheme.lightActionSurfaceColor,
            foregroundColor: activeRoomTheme.actionTextColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok == true ? typed.trim() : null;
}

/// قائمة التصرف على عضو.
Future<void> showModerationSheet(BuildContext context, Member member) async {
  final client = roohClient;
  if (client == null) return;
  final platformLabel = switch (member.platform.toLowerCase()) {
    'android' => 'Android',
    'ios' => 'iPhone / iPad',
    'windows' => 'Windows PC',
    'macos' => 'Mac',
    'linux' => 'Linux PC',
    'web' => 'Web',
    _ => 'غير معروف',
  };
  final countryLabel = member.countryName.trim().isEmpty
      ? 'غير محددة'
      : member.countryName.trim();
  final modelLabel = member.model.trim();

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: _kBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const SizedBox(width: 20),
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kPink.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: avatarVisual(
                  member.avatar.isEmpty ? 'avatar:0' : member.avatar,
                  size: 34,
                  textStyle: const TextStyle(fontSize: 22),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _kText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _roleLabel(member.role),
                      style: const TextStyle(fontSize: 12, color: _kDim),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _kBorder),
          const ListTile(
            dense: true,
            title: Text(
              'خيارات المشرف',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
            ),
          ),
          _tile(
            icon: Icons.info_outline_rounded,
            color: const Color(0xFF607D8B),
            title: 'معلومات المستخدم',
            subtitle: 'عرض الرتبة وتوثيق الاسم والدولة والجهاز وموديله',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              showDialog<void>(
                context: context,
                builder: (dialogCtx) => AlertDialog(
                  title: const Text('معلومات المستخدم'),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('الاسم: ${member.name}'),
                        const SizedBox(height: 8),
                        Text('الرتبة: ${_roleLabel(member.role)}'),
                        const SizedBox(height: 8),
                        Text(
                          'حالة الاسم: ${member.registered ? 'مسجل موثق' : 'غير موثق'}',
                        ),
                        const SizedBox(height: 8),
                        Text('دولة الغرفة: $countryLabel'),
                        const SizedBox(height: 8),
                        Text('نوع الجهاز: $platformLabel'),
                        if (modelLabel.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text('موديل الجهاز: $modelLabel'),
                        ],
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: const Text('إغلاق'),
                    ),
                  ],
                ),
              );
            },
          ),

          // الأدمن يوقف؛ فك الإيقاف للسوبر والرتب الأعلى فقط.
          if (!member.stopped)
            _tile(
              icon: Icons.pause_circle_filled_rounded,
              color: const Color(0xFF0288D1),
              title: 'إيقاف (ما يحجي)',
              subtitle: 'يبقى يسمع، بس ما يصعد مايك ولا يكتب',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                client.stopMember(member.deviceId);
              },
            )
          else if (client.myRank == 3 ||
              client.canManageRoomSettings ||
              client.isSupport)
            _tile(
              icon: Icons.play_circle_fill_rounded,
              color: _kGreen,
              title: 'الغِ الإيقاف',
              subtitle: 'يرجع يصعد مايك ويحجي',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                client.unstopMember(member.deviceId);
              },
            ),

          _tile(
            icon: Icons.volume_off_rounded,
            color: const Color(0xFFF59E0B),
            title: 'طرد فوري',
            subtitle: 'يطلع فوراً بس يكدر يرجع',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              client.kick(member.deviceId);
            },
          ),
          _tile(
            icon: Icons.block_rounded,
            color: _kPink,
            title: 'حضر من الغرفة',
            subtitle: 'الحضر يثبت على جهازه — تغيير الاسم ما ينفع',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              client.ban(member.deviceId);
            },
          ),
          const SizedBox(height: 10),
        ],
      ),
    ),
  );
}

Widget _tile({
  required IconData icon,
  required Color color,
  required String title,
  required String subtitle,
  required VoidCallback onTap,
}) {
  return ListTile(
    onTap: onTap,
    leading: Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 20),
    ),
    title: Text(
      title,
      style: const TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: _kText,
      ),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(fontSize: 11.5, color: _kDim),
    ),
  );
}

/* ====================================================================
   سجل الغرفة
   ==================================================================== */

Future<void> showRoomLog(BuildContext context) async {
  final client = roohClient;
  if (client == null) return;
  client.requestRoomLog();

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (context, scroll) => AnimatedBuilder(
        animation: client,
        builder: (context, _) {
          final entries = client.roomLog;
          return Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: _kBorder,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Icon(Icons.history_rounded, color: _kPink, size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'سجل الغرفة',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: _kText,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: client.requestRoomLog,
                      icon: const Icon(
                        Icons.refresh_rounded,
                        size: 20,
                        color: _kText,
                      ),
                      tooltip: 'تحديث',
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'كل دخول وخروج وطرد وحضر ورتبة — بالوقت والجهاز',
                    style: TextStyle(fontSize: 12, color: _kDim),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: client.roomLogLoading && entries.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : entries.isEmpty
                    ? const Center(
                        child: Text(
                          'السجل فاضي بعد',
                          style: TextStyle(color: _kDim, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 7),
                        itemBuilder: (context, i) => _LogRow(entries[i]),
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _LogRow extends StatelessWidget {
  const _LogRow(this.entry);

  final Map<String, dynamic> entry;

  static Map<String, (IconData, String, Color)> get _meta => {
    'join': (Icons.login_rounded, 'دخول', _kGreen),
    'leave': (Icons.logout_rounded, 'خروج', _kDim),
    'kick': (Icons.volume_off_rounded, 'طرد', Color(0xFFF59E0B)),
    'ban': (Icons.block_rounded, 'حضر', _kPink),
    'unban': (Icons.lock_open_rounded, 'فك حضر', _kGreen),
    'mod': (Icons.star_rounded, 'أدمن', Color(0xFF3B82F6)),
    'unmod': (Icons.star_border_rounded, 'تنزيل', _kDim),
    'owner': (Icons.home_rounded, 'ماستر', Color(0xFFEF4444)),
    'app': (
      Icons.workspace_premium_rounded,
      'صاحب البرنامج',
      Color(0xFFF59E0B),
    ),
  };

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final type = (entry['type'] ?? '').toString();
    final (icon, label, color) =
        _meta[type] ?? (Icons.info_outline_rounded, type, _kDim);
    final at = (entry['at'] as num?)?.toInt() ?? 0;
    final time = at > 0
        ? TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(at))
        : null;
    final clock = time == null
        ? '—'
        : '${time.hour.toString().padLeft(2, '0')}:'
              '${time.minute.toString().padLeft(2, '0')}';
    final sn = (entry['sn'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _kSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (entry['text'] ?? '').toString(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: _kText,
                  ),
                ),
                if (sn.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '$label • جهاز $sn',
                    style: const TextStyle(fontSize: 10.5, color: _kDim),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(clock, style: const TextStyle(fontSize: 11, color: _kDim)),
        ],
      ),
    );
  }
}

/* ====================================================================
   قائمة المحظورين
   ==================================================================== */

Future<void> showBans(BuildContext context) async {
  final client = roohClient;
  if (client == null) return;
  client.requestBans();

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      maxChildSize: 0.92,
      builder: (context, scroll) => AnimatedBuilder(
        animation: client,
        builder: (context, _) {
          final list = client.banList;
          return Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: _kBorder,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Icon(Icons.block_rounded, color: _kPink, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'المحظورون (${list.length})',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: _kText,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: client.requestBans,
                      icon: const Icon(
                        Icons.refresh_rounded,
                        size: 20,
                        color: _kText,
                      ),
                      tooltip: 'تحديث',
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'الحضر على جهازهم — تغيير الاسم ما يلغي الحضر',
                    style: TextStyle(fontSize: 12, color: _kDim),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: client.banListLoading && list.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : list.isEmpty
                    ? const Center(
                        child: Text(
                          'ماكو محظورين',
                          style: TextStyle(color: _kDim, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final b = list[i];
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: _kSoft,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _kPink.withValues(alpha: 0.30),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      InkWell(
                                        onTap: () => unawaited(
                                          _showBannedMemberMenu(
                                            context,
                                            client,
                                            b,
                                          ),
                                        ),
                                        child: Text(
                                          (b['name'] ?? 'عضو').toString(),
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: _kText,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'جهاز ${b['sn'] ?? b['deviceId']}'
                                        '${(b['byName'] ?? '').toString().isEmpty ? '' : ' • حظره ${b['byName']}'}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: _kDim,
                                        ),
                                      ),
                                      if ((b['reason'] ?? '')
                                          .toString()
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          'السبب: ${b['reason']}',
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: _kDim,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () => client.unban(
                                    (b['deviceId'] ?? '').toString(),
                                  ),
                                  icon: const Icon(
                                    Icons.lock_open_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('فك'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: _kGreen,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

Future<void> _showBannedMemberMenu(
  BuildContext context,
  VoiceClient client,
  Map<String, dynamic> entry,
) async {
  final deviceId = (entry['deviceId'] ?? '').toString();
  if (deviceId.isEmpty) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => Dialog(
      backgroundColor: const Color(0xFF2B2B2B),
      constraints: const BoxConstraints(minWidth: 0, maxWidth: 300),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: const BorderSide(color: Color(0xFF414141)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 47,
            child: Center(
              child: Text(
                (entry['name'] ?? 'عضو محظور').toString(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 5),
            child: Divider(height: 1, color: Color(0xFF5B5B5B)),
          ),
          InkWell(
            onTap: () {
              Navigator.of(dialogContext).pop();
              client.unban(deviceId);
            },
            child: const SizedBox(
              height: 48,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 13),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'فك الحظر',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_left_rounded,
                        color: Color(0xFFE0E0E0),
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
