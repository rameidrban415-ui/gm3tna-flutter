import 'profile_stories.dart';
import 'dart:async';

import 'route_cover.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_design.dart';
import 'ephemeral_image.dart';
import 'dm_inbox_rules.dart';
import 'voice_client.dart';
import 'device_label.dart';
import 'desktop_mode.dart';
import 'camera_view.dart';
import 'member_camera_action.dart';
import 'avatar_icons.dart';
import 'registered_profile.dart';
import 'desktop_photo_capture.dart' show pickChatImage;
import 'main.dart' hide memberIsCurrentlyOnMic;
import 'mic_status.dart';
import 'photo_preview.dart';
import 'mic_status_card.dart';
import 'room_theme.dart';
import 'room_ui_metrics.dart';
import 'support_ban_policy.dart';
import 'ref_dialog.dart';
import 'ref_popup_menu.dart';
import 'ref_page_transitions.dart';
import 'emoji_slot.dart';
import 'press_fx.dart';
import 'bottom_pinned_scroll.dart';
import 'chat_image_viewer.dart';
import 'console.dart' show ControlConsoleScreen;
import 'room_settings.dart' show showRoomSettings;
import 'rooh_text.dart';
import 'i18n.dart';

const Color _kLine = Color(0xFFE2E8F0);
const Color _kText = Color(0xFF0F172A);
const Color _kDim = Color(0xFF64748B);
const Color _kFaint = Color(0xFF94A3B8);
const Color _kRed = Color(0xFFEF4444);
// قوائم الغرفة المنبثقة غامقة بنص أبيض مثل الصور المرجعية.
Color get _roomActionSurface => const Color(0xFF333333);
Color get _roomActionText => Colors.white;
Color get _roomActionDivider => const Color(0xFF5A5A5A);

const _kDmDeletedKey = 'rooh.dm.deleted';
const _kIgnoredRoomMembersKey = 'rooh.room.ignored_members';

final ValueNotifier<Set<String>> ignoredRoomMemberKeys =
    ValueNotifier<Set<String>>(<String>{});

Future<void> loadIgnoredRoomMembers() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    ignoredRoomMemberKeys.value =
        (prefs.getStringList(_kIgnoredRoomMembersKey) ?? <String>[]).toSet();
  } catch (_) {}
}

bool isRoomMemberIgnored(Member member) {
  final keys = ignoredRoomMemberKeys.value;
  return keys.contains(member.id) ||
      (member.deviceId.isNotEmpty && keys.contains(member.deviceId));
}

Future<bool> toggleRoomMemberIgnored(Member member) async {
  final memberKeys = <String>{member.id, member.deviceId}
    ..removeWhere((key) => key.trim().isEmpty);
  final next = Set<String>.from(ignoredRoomMemberKeys.value);
  final wasIgnored = memberKeys.any(next.contains);
  if (wasIgnored) {
    next.removeAll(memberKeys);
  } else {
    next.addAll(memberKeys);
  }
  ignoredRoomMemberKeys.value = next;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kIgnoredRoomMembersKey, next.toList());
  } catch (_) {}
  return !wasIgnored;
}

/* ═══════════════════════ إدارة المحادثات المحذوفة ═══════════════════════ */

Future<Set<String>> loadDeletedDms() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_kDmDeletedKey) ?? []).toSet();
  } catch (_) {
    return <String>{};
  }
}

Future<void> markDmDeleted(String deviceId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kDmDeletedKey) ?? [];
    if (!list.contains(deviceId)) {
      list.add(deviceId);
      await prefs.setStringList(_kDmDeletedKey, list);
    }
  } catch (_) {}
}

Future<void> unmarkDmDeleted(String deviceId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_kDmDeletedKey) ?? [];
    if (!list.remove(deviceId)) return;
    await prefs.setStringList(_kDmDeletedKey, list);
  } catch (_) {}
}

void deleteDmCompletely(VoiceClient client, String deviceId) {
  client.dms.remove(deviceId);
  client.dmUnread.remove(deviceId);
  client.forgetDmPeerLeft(deviceId);
  client.clearDm(deviceId);
  unawaited(markDmDeleted(deviceId));
}

/* ═══════════════════════ صندوق الرسائل الخاصة ═══════════════════════ */

Future<void> showDmInbox(BuildContext context, VoiceClient client) async {
  final deleted = await loadDeletedDms();
  if (!context.mounted) return;
  // مثل المرجع: قائمة الخاص تتبدل مكان العام فوراً بلا انزلاق.
  await Navigator.of(context).push<void>(
    RefInstantPageRoute<void>(
      builder: (_) => _DmInboxPage(client: client, initiallyDeleted: deleted),
    ),
  );
}

(String, String) _dmSpeakerLabel(VoiceClient client) {
  if (client.status != LinkStatus.online) return ('جاري الاتصال…', '');
  final active = client.members
      .where(
        (m) => memberIsCurrentlyOnMic(
          mode: client.micMode,
          deviceId: m.deviceId,
          muted: m.deviceId == client.selfDeviceId ? !client.micOn : m.muted,
          stopped: m.stopped,
          speaking: m.speaking,
          holderId: client.micHolder,
          sharedIds: client.micShared,
        ),
      )
      .toList();
  final display = micStatusDisplay(
    mode: client.micMode,
    activeMicCount: active.length,
    holderId: client.micHolder,
    holderName: client.micHolderName,
    selfDeviceId: client.selfDeviceId,
    secondsLeft: client.micLeftLive,
    activeNames: active.map((member) => member.name).toList(),
    queueNames: client.micQueueNames,
    unlimited: client.micUnlimited,
  );
  final micFree =
      display.title == kMicFreeTitle && client.micQueue.isEmpty;
  return (
    micFree ? 'Mic Free' : display.title,
    micFree ? '--:--' : display.subtitle,
  );
}

/// بطاقة المايك بالخاص (الصندوق والمحادثة): العدّاد يتحدث لحاله كل ثانية
/// (micClock) بلا ما تنبني صفحة الخاص.
Widget _micCard(VoiceClient client, double maxWidth) =>
    ValueListenableBuilder<int>(
      valueListenable: client.micClock,
      builder: (context, _, _) {
        final micLabel = _dmSpeakerLabel(client);
        return MicStatusCard(
          maxWidth: maxWidth,
          title: micLabel.$1,
          subtitle: micLabel.$2,
          tooltip: client.deafened ? 'تشغيل صوت الغرفة' : 'كتم سماع الغرفة',
          onToggleAudio: client.toggleDeafen,
          leading: _DmPngIcon(client.deafened ? 'mute' : 'mute_open', size: 30),
        );
      },
    );

class _DmInboxPage extends StatefulWidget {
  const _DmInboxPage({required this.client, required this.initiallyDeleted});

  final VoiceClient client;
  final Set<String> initiallyDeleted;

  @override
  State<_DmInboxPage> createState() => _DmInboxPageState();
}

class _DmInboxPageState extends State<_DmInboxPage>
    with RouteCoverAwareState<_DmInboxPage> {
  late final Set<String> _deleted = Set<String>.from(widget.initiallyDeleted);

  RoomTheme get _roomTheme => widget.client.joined
      ? RoomTheme.fromSettings(widget.client.roomSettings, isRoomActive: true)
      : const RoomTheme();

  @override
  void initState() {
    super.initState();
    widget.client.addListener(_onChange);
  }

  @override
  void dispose() {
    widget.client.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() => refreshUnlessCovered();

  List<String> _visibleKeys() {
    final client = widget.client;
    final keys = client.dms.keys
        .where(
          (deviceId) => shouldShowDmInboxEntry(
            deviceId: deviceId,
            selfDeviceId: client.selfDeviceId,
            deleted: _deleted,
            unread: client.dmUnread[deviceId] ?? 0,
          ),
        )
        .toList();
    keys.sort((a, b) {
      int lastAt(String id) {
        final messages = client.dms[id] ?? const <Map<String, dynamic>>[];
        return messages.isEmpty
            ? 0
            : (messages.last['at'] as num?)?.toInt() ?? 0;
      }

      return lastAt(b).compareTo(lastAt(a));
    });
    return keys;
  }

  Member _contactFor(String deviceId, List<Map<String, dynamic>> messages) {
    final client = widget.client;
    final live = client.memberByDevice(deviceId);
    if (live != null) return live;
    final cached = client.dmContacts[deviceId];
    if (cached != null) return cached;

    final incoming = messages.reversed
        .where((m) => m['from'] == deviceId)
        .firstOrNull;
    final last = messages.isEmpty ? null : messages.last;
    final name = incoming != null
        ? (incoming['fromName'] ?? 'عضو').toString()
        : (last?['toName'] ?? last?['name'] ?? 'عضو').toString();
    final avatar = incoming != null
        ? (incoming['fromAvatar'] ?? '').toString()
        : (last?['toAvatar'] ?? '').toString();
    return Member(
      id: deviceId,
      deviceId: deviceId,
      name: name,
      avatar: avatar,
      muted: true,
      speaking: false,
    );
  }

  /// زر X بالصندوق: يسد المحادثة فوراً (بلا نافذة تأكيد).
  void _closeNow(String deviceId) {
    deleteDmCompletely(widget.client, deviceId);
    setState(() => _deleted.add(deviceId));
  }

  Future<void> _open(String deviceId) async {
    final messages =
        widget.client.dms[deviceId] ?? const <Map<String, dynamic>>[];
    final member = _contactFor(deviceId, messages);
    if (!mounted) return;
    unawaited(showDmChat(context, member, widget.client));
  }

  void _returnToGeneral() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _showMembers() {
    _returnToGeneral();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      roohMembersOpen.value = true;
    });
  }

  Widget _roomHeader() {
    final client = widget.client;
    final roomTheme = _roomTheme;
    final micCardMaxWidth = MediaQuery.sizeOf(context).width - 132;
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      color: roomTheme.barColor,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            _micCard(client, micCardMaxWidth),
            const Spacer(),
            IconButton(
              tooltip: 'الأعضاء',
              onPressed: _showMembers,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 48),
              icon: RoomMembersIcon(count: widget.client.members.length),
            ),
            // نفس حجم أيقونات العام بالضبط.
            IconButton(
              tooltip: 'صندوق الخاص',
              onPressed: _onChange,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 48),
              // رسالة خاص جديدة (من غير هالمحادثة) = pvt2 بالنقطة الحمرة.
              icon: client.dmUnreadTotal > 0
                  ? Image.asset(
                      'assets/reference_icons/pvt2.png',
                      width: roomHeaderActionIconSize,
                      height: roomHeaderActionIconSize,
                      fit: BoxFit.contain,
                    )
                  : const _DmPngIcon(
                      'private_chat',
                      size: roomHeaderActionIconSize,
                    ),
            ),
            _DmRefMenuButton(
              width: 40,
              entries: const [RefMenuEntry('room', 'العودة للغرفة')],
              onSelected: (value) {
                if (value == 'room') _returnToGeneral();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _inboxTitle() {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: _returnToGeneral,
        child: Container(
          // مقاس من فيديو المرجع: أيقونة صغيرة يسار، «All» عريض،
          // وتحته «العودة الى الدردشة العامة.» رمادي.
          constraints: const BoxConstraints(minHeight: 52),
          width: double.infinity,
          // «والخاص هيج» (صورة المرجع): الاسم أكبر، والأيقونة بمستوى الاسم.
          padding: const EdgeInsets.fromLTRB(6, 7, 12, 3),
          decoration: BoxDecoration(
            color: Colors.white,
            border: const Border(bottom: BorderSide(color: Color(0xFFD7D7D7))),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: _DmPngIcon('users', size: 22),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'All',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF000000),
                        ),
                      ),
                      SizedBox(height: 1),
                      Text(
                        'العودة الى الدردشة العامة.',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF808080),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyInbox() => const SizedBox.expand();

  /// سطر محادثة بصندوق الخاص مثل المرجع: الاسم أسود عريض وتحته آخر رسالة
  /// رمادي، علامة الإغلاق الرمادية يمين، والسطر يصير أصفر إذا بيه رسالة
  /// جديدة ما انقرت.
  Widget _conversationRow(String deviceId) {
    final client = widget.client;
    final roomTheme = _roomTheme;
    final messages = client.dms[deviceId] ?? const <Map<String, dynamic>>[];
    final last = messages.isEmpty ? null : messages.last;
    final member = _contactFor(deviceId, messages);
    final name = member.name.trim().isEmpty ? 'عضو' : member.name;
    final unread = client.dmUnread[deviceId] ?? 0;
    final avatar = member.avatar.isNotEmpty ? member.avatar : 'avatar:0';
    final text = last == null
        ? 'ابدأ محادثة خاصة'
        : (last['kind'] ?? '').toString() == 'image'
        ? '📷 صورة'
        : (last['text'] ?? '').toString().trim().isEmpty
        ? 'رسالة خاصة'
        : (last['text'] ?? '').toString();
    final rowColor = unread > 0 ? const Color(0xFFFAD87A) : Colors.white;

    return Dismissible(
      key: ValueKey('dm-$deviceId'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: _kRed,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: const Icon(Icons.delete_rounded, color: Colors.white, size: 24),
      ),
      confirmDismiss: (_) => _confirmDeleteDm(context, name, roomTheme),
      onDismissed: (_) {
        deleteDmCompletely(client, deviceId);
        if (mounted) setState(() => _deleted.add(deviceId));
      },
      child: Material(
        color: rowColor,
        child: InkWell(
          onTap: () => unawaited(_open(deviceId)),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.fromLTRB(6, 4, 2, 4),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFD7D7D7))),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  // الأيقونة بمستوى الاسم (فوك شوية) مثل صورة المرجع، وX
                  // يبقى بنص السطر.
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: Center(child: avatarVisual(avatar, size: 24)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          textAlign: TextAlign.left,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF000000),
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text.rich(
                          TextSpan(
                            children: roomEmojiInlineSpans(
                              text,
                              emojiSize: 17,
                            ),
                          ),
                          textAlign: TextAlign.left,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: unread > 0
                                ? const Color(0xFF5E5E5E)
                                : const Color(0xFF808080),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    // X يسد المحادثة فوراً بلا سؤال «هل تريد حذف المحادثة».
                    tooltip: 'إغلاق المحادثة',
                    onPressed: () => _closeNow(deviceId),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 24),
                    color: const Color(0xFF777777),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final keys = _visibleKeys();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeRoomTheme.systemOverlayStyle,
      child: Scaffold(
        backgroundColor: activeRoomTheme.chatColor,
        body: SafeArea(
          top: true,
          bottom: false,
          child: Column(
            children: [
              _roomHeader(),
              _inboxTitle(),
              if (keys.isEmpty)
                Expanded(child: _emptyInbox())
              else
                Expanded(
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: keys.length,
                    itemBuilder: (context, index) =>
                        _conversationRow(keys[index]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool?> _confirmDeleteDm(
  BuildContext context,
  String name,
  RoomTheme roomTheme,
) {
  return showRefDialog<bool>(
    context,
    message: 'هل تريد حذف المحادثة مع «$name» ؟',
    actions: const [
      RefDialogAction<bool>('نعم', true),
      RefDialogAction<bool>('لا', false),
    ],
  );
}

/* ═══════════════════════ نافذة المحادثة الخاصة ═══════════════════════ */

/// نسخة الحاسبة: يفتح الخاص تبويب (ويسكّر أي صفحة فوك الغرفة مثل صندوق
/// الرسائل). يرجّع false بالهاتف حتى تنفتح الصفحة العادية.
bool _openDesktopDmTab(BuildContext context, Member member, {bool departed = false}) {
  if (!roohDesktop || !DesktopDmTabs.i.attached) return false;
  final navigator = Navigator.of(context, rootNavigator: true);
  navigator.popUntil((route) => route.isFirst);
  DesktopDmTabs.i.open(member, departed: departed);
  return true;
}

Future<void> showDmChat(
  BuildContext context,
  Member member,
  VoiceClient client,
) async {
  if (client.canReadDepartedDm(member.deviceId)) {
    if (_openDesktopDmTab(context, member, departed: true)) return;
    return Navigator.of(context).push<void>(RefInstantPageRoute<void>(
      builder: (_) => DmChatPage(member: member, client: client, departed: true),
    ));
  }
  final target = client.memberByDevice(member.deviceId) ?? member;
  if (target.dmStopped || client.memberById(client.selfId)?.dmStopped == true) {
    await showRefNotice(context, target.dmStopped
        ? 'هذا المستخدم ممنوع من استقبال وإرسال المحادثات الخاصة'
        : 'أنت ممنوع من استقبال وإرسال المحادثات الخاصة');
    return;
  }
  // الخاص مقفول بإعدادات الغرفة: نفس نافذة المرجع قبل ما تنفتح المحادثة.
  final policy = (client.roomSettings['dmPolicy'] ?? 'everyone').toString();
  // «الأعضاء والمشرفين»: الاسم المسجل أو أي رتبة (عضو فما فوك) — v6.59.62.
  final hasIdentity =
      client.accountUser != null ||
      client.members.any(
        (m) =>
            (m.registered || m.role >= 1) &&
            (m.id == client.selfId || m.deviceId == client.selfDeviceId),
      );
  final blocked = switch (policy) {
    'none' => 'الرسائل الخاصة في هذه الغرفة معطلة للجميع',
    'moderators' =>
      client.canModerate
          ? ''
          : 'الرسائل الخاصة في هذه الغرفة متاحه للمشرفين فقط',
    'registered' =>
      hasIdentity || client.canModerate
          ? ''
          : 'الرسائل الخاصة في هذه الغرفة متاحه للاعضاء والمسجلين والمشرفين فقط',
    _ => '',
  };
  // الخاص مسكّر لي، بس إذا صاحب رتبة هو اللي فتح المحادثة وياي أكدر أرد.
  // الرتبة ناخذها من الرسالة نفسها (fromRole) مو بس من بطاقة العضو: لمن
  // تنفتح المحادثة من صندوق الخاص البطاقة ما بيها رتبة، فكان الرد ينرفض.
  final staffStarted =
      (client.dms[member.deviceId] ?? const <Map<String, dynamic>>[]).any(
        (m) =>
            (m['from'] ?? '').toString() == member.deviceId &&
            (member.role >= 2 ||
                ((m['fromRole'] as num?)?.toInt() ?? 0) >= 2),
      );
  // المحادثات القديمة ما تفتح الباب بعد (v6.59.62): «حتى يوزر كاعد يدخل».
  if (blocked.isNotEmpty && (!staffStarted || policy == 'none')) {
    await showRefNotice(context, 'الرسائل الخاصة معطلة\n$blocked');
    return;
  }
  /* «الخاص داحسه ثكيل من اطب له مرات»: قبل جان ينتظر رد السيرفر (فحص
   * الخاص) قبل ما تنفتح الصفحة — على نت بطيء ثانية أو أكثر. هسه ننتظر
   * أقصى شي ربع ثانية؛ إذا الرد تأخر نفتح الصفحة فوراً ونكمل الفحص وراها،
   * وإذا طلع مرفوض نسكّرها ونطلّع السبب. */
  bool deniedAccess(Map<String, dynamic> access) {
    final closedBySetting = access['canOpen'] == true ||
        access['code'] == 'dm_closed' ||
        (access['message']?.toString() ?? '').startsWith('المستخدم لا يستقبل');
    return access['ok'] != true && !closedBySetting;
  }

  final accessFuture = client.checkDm(member.deviceId);
  Map<String, dynamic>? access;
  try {
    access = await accessFuture.timeout(const Duration(milliseconds: 250));
  } on TimeoutException {
    access = null;
  } catch (_) {
    access = null;
  }
  if (!context.mounted) return;
  if (access != null && deniedAccess(access)) {
    await showRefNotice(context, access['message']?.toString() ?? 'تعذر فتح المحادثة');
    return;
  }
  unawaited(unmarkDmDeleted(member.deviceId));
  client.rememberDmContact(member);
  // نسخة الحاسبة: الخاص ينفتح تبويب جنب «الجميع» مو صفحة.
  if (_openDesktopDmTab(context, target)) {
    if (access == null) {
      unawaited(accessFuture.then((late) async {
        if (!deniedAccess(late)) return;
        DesktopDmTabs.i.close(member.deviceId);
        if (context.mounted) {
          await showRefNotice(context, late['message']?.toString() ?? 'تعذر فتح المحادثة');
        }
      }).catchError((Object _) {}));
    }
    return;
  }
  /* «التأثير من انقل على الخاص ماريدة … ديعلك الصفحة»: الخاص ينفتح فوراً
   * بلا حركة انتقال (مثل صندوق الخاص). */
  final navigator = Navigator.of(context);
  final route = RefInstantPageRoute<void>(
    builder: (_) => DmChatPage(member: member, client: client),
  );
  if (access == null) {
    unawaited(accessFuture.then((late) async {
      if (!deniedAccess(late) || !route.isActive) return;
      navigator.removeRoute(route);
      final noticeContext = navigator.context;
      if (noticeContext.mounted) {
        await showRefNotice(
          noticeContext,
          late['message']?.toString() ?? 'تعذر فتح المحادثة',
        );
      }
    }).catchError((Object _) {}));
  }
  return navigator.push<void>(route);
}

class DmChatPage extends StatefulWidget {
  const DmChatPage({super.key, required this.member, required this.client, this.departed = false});
  final bool departed;
  final Member member;
  final VoiceClient client;

  @override
  State<DmChatPage> createState() => _DmChatPageState();
}

class _DmChatPageState extends State<DmChatPage> {
  int _seenMessages = -1;
  Map<String, dynamic>? _lastDmTail;
  bool _followQueued = false;
  double _dmTextSize = roohDesktop ? kDesktopChatBaseTextSize : 18;
  Future<void> _loadDmTextSize() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(
      // نفس مفتاح ونفس افتراضي خط العام — حتى الخاص يطلع بنفس الحجم.
      () => _dmTextSize =
          (prefs.getDouble('rooh.chat.textSize') ??
                  (roohDesktop ? kDesktopChatBaseTextSize : 18))
              .clamp(12.0, roomChatMaxTextSize)
              .toDouble(),
    );
  }

  /// أول رسالة بالمحادثة — إذا تغيّرت (انمسحت القديمة) مكان القراءة ما يصح.
  Map<String, dynamic>? _anchor;

  void _rememberPosition(ScrollMetrics metrics) {
    final positions = widget.client.dmReadingPositions;
    final peer = widget.member.deviceId;
    final anchor = _anchor;
    if (_atBottom || anchor == null) {
      positions.remove(peer);
    } else {
      positions[peer] = (anchor, metrics.pixels);
    }
  }

  final _controller = TextEditingController();
  // آخر رسالة تبقى ثابتة وقت طلوع الكيبورد ولمن توصل رسالة (مثل العام،
  // بلا رجفة).
  late final BottomPinnedScrollController _scroll =
      BottomPinnedScrollController(
        initialScrollOffset: _restoredOffset ?? 0,
        pinned: () => _atBottom && !_userDragging,
      );
  double? _restoredOffset;
  /// أول فتح بلا مكان محفوظ: القائمة مخفية لحظة لحد ما تنزل لآخر رسالة
  /// (حتى ما تبين أول المحادثة وتقفز).
  bool _openingAtEnd = false;
  final _focus = FocusNode();

  /* ═══ «النص بي مشكلة شون اليركص؟ … يصعد او ينزل» ═══
   * قبل: كل رسالة توصل تسحب المحادثة لآخرها (حركة) حتى لو انت صاعد تقرا
   * رسائل قديمة، وأول ما تنفتح تتحرك من فوك لجوه. هسه مثل العام: بآخرها
   * تبقى بآخرها بلا حركة، وإذا صاعد تقرا ما نسحبك — بس رسالتك انت تنزلك. */
  bool _atBottom = true;
  bool _userDragging = false;
  Timer? _bottomSettleTimer;

  /// زر النزول لآخر رسالة (مثل العام): -1 = مخفي، 0 = بلا رقم، وإلا عدد
  /// الرسائل الجديدة تحت. يتحدث لحاله بلا ما تنبني الصفحة.
  final ValueNotifier<int> _below = ValueNotifier<int>(-1);

  bool _onListScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if ((notification is ScrollStartNotification &&
            notification.dragDetails != null) ||
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null)) {
      _userDragging = true;
      // سحب لفوك = يريد يقرا — نوقف النزول التلقائي ويبين الزر.
      if (notification is ScrollUpdateNotification &&
          (notification.scrollDelta ?? 0) < -2 &&
          _atBottom) {
        _atBottom = false;
        if (_below.value < 0) _below.value = 0;
      }
      _rememberPosition(notification.metrics);
    } else if (roohDesktop && notification is ScrollUpdateNotification) {
      /* 6.59.81: بالحاسبة عجلة الماوس/الشريط بلا dragDetails — أي صعود يوقف
       * النزول التلقائي ويبين الزر، والرجوع للآخر يرجّع المتابعة. */
      final delta = notification.scrollDelta ?? 0;
      final metrics = notification.metrics;
      if (delta < -1 && _atBottom) {
        _atBottom = false;
        if (_below.value < 0) _below.value = 0;
        _rememberPosition(metrics);
      } else if (delta > 0 && !_atBottom &&
          metrics.maxScrollExtent - metrics.pixels < 90) {
        _atBottom = true;
        _below.value = -1;
        _rememberPosition(metrics);
      }
    } else if (notification is ScrollEndNotification) {
      _userDragging = false;
      final metrics = notification.metrics;
      _atBottom = metrics.maxScrollExtent - metrics.pixels < 90;
      _rememberPosition(metrics);
      if (_atBottom) {
        _below.value = -1;
      } else if (_below.value < 0) {
        _below.value = 0;
      }
    }
    return false;
  }

  void _goToBottom() {
    _atBottom = true;
    widget.client.dmReadingPositions.remove(widget.member.deviceId);
    _below.value = -1;
    _jumpToEnd();
  }

  RoomTheme get _roomTheme => widget.client.joined
      ? RoomTheme.fromSettings(widget.client.roomSettings, isRoomActive: true)
      : const RoomTheme();

  @override
  void initState() {
    super.initState();
    _shownNoticeSeq = widget.client.dmNoticeSeq;
    widget.client.addListener(_onChange);
    chatOldTextDesign.addListener(_onBoldChange);
    roohChatBold.addListener(_onBoldChange);
    _lastSignature = _dmSignature();
    unawaited(_loadDmTextSize());
    RoomKeyboardHeight.i.ensureStarted();
    _seenMessages = widget.client.dms[widget.member.deviceId]?.length ?? 0;
    final thread = widget.client.dms[widget.member.deviceId];
    _lastDmTail = thread?.lastOrNull;
    final saved = widget.client.dmReadingPositions[widget.member.deviceId];
    if (saved != null && thread != null && identical(thread.firstOrNull, saved.$1)) {
      _anchor = saved.$1;
      _restoredOffset = saved.$2;
    } else {
      _anchor = thread?.firstOrNull;
    }
    if (_restoredOffset != null) {
      _atBottom = false;
      _below.value = widget.client.dmUnread[widget.member.deviceId] ?? 0;
    } else {
      /* 6.59.84 «طلعت للعام ورجعت للخاص — يرجعني للنص مو لآخر المحادثة»:
       * القائمة صارت تبدي من فوق (6.59.80)، فلازم ننزل لآخر رسالة أول ما
       * تنفتح — وبعدين مرة ثانية لمن الصور والرسائل الطويلة تكمل قياسها. */
      _openingAtEnd = true;
      void settle() {
        if (!mounted || !_atBottom || _userDragging) return;
        _jumpToEnd(animate: false);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        settle();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          settle();
          if (mounted && _openingAtEnd) setState(() => _openingAtEnd = false);
        });
      });
      Future<void>.delayed(const Duration(milliseconds: 250), settle);
      Future<void>.delayed(const Duration(milliseconds: 700), settle);
    }
    widget.client.openDm(widget.member.deviceId, readOnly: widget.departed);
    if (roohDesktop) {
      _desktopTarget = DesktopDmTarget(
        send: _sendDesktop,
        // زر ❝ ▾: «رفع صورة» و«التقاط صورة» للخاص المفتوح.
        image: (camera) => unawaited(
          _pickDmImage(
            source: camera ? ImageSource.camera : ImageSource.gallery,
          ),
        ),
        blockedReason: _desktopBlockedReason,
      );
      desktopDmTargets[widget.member.deviceId] = _desktopTarget!;
    }
  }

  /// الحاسبة: هذا الخاص ينكتب له من مربع الكتابة اللي تحت (نفس العام).
  DesktopDmTarget? _desktopTarget;

  bool _sendDesktop(String text) {
    if (_peerLeft || widget.client.stoppedDm) return false;
    final value = text.trim();
    if (value.isEmpty) return false;
    widget.client.sendDm(widget.member.deviceId, value);
    return true;
  }

  String? _desktopBlockedReason() {
    if (_peerLeft) return 'المستخدم غادر الغرفة';
    if (widget.client.stoppedDm) return 'تم ايقافك من الخاص';
    return null;
  }

  @override
  void dispose() {
    if (_desktopTarget != null &&
        identical(desktopDmTargets[widget.member.deviceId], _desktopTarget)) {
      desktopDmTargets.remove(widget.member.deviceId);
    }
    widget.client.removeListener(_onChange);
    chatOldTextDesign.removeListener(_onBoldChange);
    roohChatBold.removeListener(_onBoldChange);
    if (widget.client.dmOpenWith == widget.member.deviceId) {
      widget.client.closeDm();
    }
    dismissRefKeepFocusPopup();
    _emojiRetireTimer?.cancel();
    _bottomSettleTimer?.cancel();
    _controller.dispose();
    _scroll.dispose();
    _focus.dispose();
    _below.dispose();
    super.dispose();
  }

  /* ═══ «الخاص دحسة وتمرير ثكيل … سوي نفس العام سرعة» ═══
   * السبب: VoiceClient يبلّغ هواية مرات بالثانية (عدّاد المايك كل ثانية،
   * مين ديحجي، الحاضرين…)، وصفحة الخاص جانت تنبني كلها مع كل تبليغ —
   * الرسائل ومربع الكتابة — فالكتابة والتمرير يثكلون.
   * هسه: شريط الغرفة (المايك والحاضرين) يتحدّث لحاله، وباقي الصفحة
   * تنبني بس إذا تغيّر شي يخص المحادثة نفسها. */
  String _lastSignature = '';

  static String _memberStyleKey(Member? m) => m == null
      ? ''
      : '${m.deviceId}|${m.name}|${m.role}|${m.registered}|'
            '${m.registeredProfileType}|${m.support}|${m.avatar}|'
            '${memberNameColor(m).hashCode}';

  Member? _selfMember() {
    final client = widget.client;
    return client.memberByDevice(client.selfDeviceId);
  }

  String _dmSignature() {
    final client = widget.client;
    final list = client.dms[widget.member.deviceId];
    final last = (list == null || list.isEmpty) ? null : list.last;
    final peer = client.memberByDevice(widget.member.deviceId);
    return [
      identityHashCode(list),
      list?.length ?? 0,
      last?['pending'],
      if (last != null)
        '${last['from']}|${last['at']}|${last['kind']}|'
            '${(last['text'] ?? '').hashCode}|${last['system']}',
      _peerLeft,
      _contactName(),
      client.myName,
      client.selfAvatar,
      client.profileTextColor,
      _memberStyleKey(peer),
      _memberStyleKey(_selfMember()),
      identityHashCode(client.roomSettings),
      client.joined,
      // الإيقاف يغيّر شكل مربع الكتابة والمايك (مثل العام).
      client.stoppedDm,
      client.stoppedTalk,
      client.canTalkByPolicy,
    ].join('§');
  }

  /// آخر نافذة رفض طلعت (ما نعيدها، وما نطلّع القديمة لمن تنفتح الصفحة).
  int _shownNoticeSeq = 0;

  void _onChange() {
    if (!mounted) return;
    final client = widget.client;
    if (client.dmNoticeSeq != _shownNoticeSeq) {
      _shownNoticeSeq = client.dmNoticeSeq;
      final notice = client.dmNotice;
      if (notice.isNotEmpty && client.dmNoticePeer == widget.member.deviceId) {
        // «لمن ارسلة تظهر علامة منبثقة المستخدم لا يستقبل الرسائل الخاصة».
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ModalRoute.of(context)?.isCurrent == true) {
            unawaited(showRefNotice(context, notice));
          }
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      }
    }
    final signature = _dmSignature();
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    setState(() {});
    final list = widget.client.dms[widget.member.deviceId];
    final count = list?.length ?? 0;
    final tail = list?.lastOrNull;
    if (count != _seenMessages || !identical(tail, _lastDmTail)) {
      final added = count - _seenMessages;
      final grew = added > 0 || (added == 0 && tail != null &&
          !identical(tail, _lastDmTail) && _lastDmTail?['pending'] != true);
      _lastDmTail = tail;
      _seenMessages = count;
      // رسالتي أنا تنزلني للآخر دائماً؛ رسالة الثاني بس إذا جنت بالآخر.
      final mine =
          grew &&
          list != null &&
          list.isNotEmpty &&
          (list.last['from'] ?? '').toString() == widget.client.selfDeviceId;
      if (mine) {
        _atBottom = true;
        _below.value = -1;
      }
      if (_atBottom && !_followQueued) {
        _followQueued = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _followQueued = false;
          if (mounted && _atBottom && !_userDragging) _jumpToEnd(animate: false);
        });
      } else if (!_atBottom && grew) {
        // صاعد يقرا: ما نسحبه، نعدّ الجديد على زر النزول (مثل العام).
        _below.value = (_below.value < 0 ? 0 : _below.value) + (added > 0 ? added : 1);
      }
    }
  }

  void _onBoldChange() {
    if (mounted) setState(() {});
  }

  /* الرسائل اللي انبنت تبقى محفوظة (مثل العام): مع أي إعادة بناء، الرسالة
   * القديمة ترجع نفس الويدجت بلا ما تنحسب من جديد — بس الجديدة تنبني.
   * تتصفّر إذا تغيّر الخط/العريض/الصورة/اللون. */
  Expando<Widget> _bubbleCache = Expando<Widget>('dmBubble');
  String _bubbleStyleKey = '';

  Widget _cachedBubble(Map<String, dynamic> m, bool mine) {
    final cached = _bubbleCache[m];
    if (cached != null) return cached;
    final built = _bubble(m, mine);
    _bubbleCache[m] = built;
    return built;
  }

  /* 6.59.80 «الخاص سوي نفس العام — الكلام يبدي من فوق مو من الأسفل»: قبل
   * جانت القائمة لازگة بالأسفل (الرسائل القليلة تطلع تحت). هسه قائمة عادية
   * مثل العام: تبدي من فوق، ولمن تتعبى تنزل لآخر رسالة. مكان القراءة
   * ينحفظ كمسافة من أول رسالة (الرسائل الجديدة تنضاف تحت فما تحرّكه). */
  Widget _messageList(List<Map<String, dynamic>> messages, String me) {
    _anchor = messages.first;
    Widget row(int index) {
      final message = messages[index];
      return KeyedSubtree(key: ObjectKey(message),
          child: _cachedBubble(message, me == message['from']));
    }
    return Opacity(
      opacity: _openingAtEnd ? 0 : 1,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverList(delegate: SliverChildBuilderDelegate(
            (_, i) => row(i), childCount: messages.length, addAutomaticKeepAlives: false)),
        ],
      ),
    );
  }

  void _jumpToEnd({bool animate = true}) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target = position.maxScrollExtent;
    final gap = target - position.pixels;
    if (gap.abs() >= 1) {
      if (!animate || gap.abs() > 500) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      }
    }
    // الصور والرسائل الطويلة تكمل قياسها بالإطار اللي بعده — نتأكد إنه وصل
    // للآخر (إذا ما سحبت بإصبعك).
    _bottomSettleTimer?.cancel();
    _bottomSettleTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted || !_scroll.hasClients || _userDragging || !_atBottom) {
        return;
      }
      final end = _scroll.position.maxScrollExtent;
      if (end - _scroll.position.pixels > 2) _scroll.jumpTo(end);
    });
  }

  /// صاحب المحادثة طلع من الغرفة (أو انقطع): سطر «هذا المستخدم غادر
  /// الغرفة» ومربع الكتابة رمادي ما يكتب (مثل المرجع).
  bool get _peerLeft => widget.departed || !widget.client.dmPeerPresent(widget.member.deviceId);

  /// اللي جنت كاتبه لمن انقطع — يرجع للمربع إذا رجع خلال المهلة.
  String _draftWhilePeerAway = '';

  final GlobalKey _composerKey = GlobalKey();

  /* ═══ «...» بالخاص: نفس نافذة العام (ارسال صورة / كاميرا…) ═══
   * قبل: الزر ما جان يسوي شي، فما تكدر تدز صورة بالخاص. والنافذة ما تسد
   * الكيبورد. */
  Future<void> _openMorePopup() async {
    if (_peerLeft) return;
    final composerContext = _composerKey.currentContext;
    final composerRect = composerContext == null
        ? null
        : refGlobalRectOf(composerContext);
    final overlayBox =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    Rect anchor;
    if (composerRect != null && overlayBox != null) {
      final topLeft = overlayBox.globalToLocal(composerRect.topLeft);
      anchor = Rect.fromLTWH(
        topLeft.dx + 10,
        topLeft.dy,
        composerRect.width - 20,
        composerRect.height,
      );
    } else {
      final size = MediaQuery.sizeOf(context);
      anchor = Rect.fromLTWH(10, size.height - 60, size.width - 20, 60);
    }
    final client = widget.client;
    final showPhoneAudio = client.supportsDeviceShare;
    final picked = await showRefPopupKeepingFocus<String>(
      context: context,
      anchor: anchor,
      align: RefMenuAlign.start,
      preferAbove: true,
      gap: 6.5,
      fadeIn: const Duration(milliseconds: 150),
      fadeOut: const Duration(milliseconds: 200),
      builder: (menuContext, close) => roomAttachMenuCard(
        onPick: close,
        cameraOn: client.camera.isOn,
        imagesEnabled: client.roomSettings['allowImages'] != false,
        showPhoneAudio: showPhoneAudio,
        phoneAudioSharing: client.phoneAudioSharing,
        // «خلي الصور المؤقتة اكدر ادزة بالخاص» — نفس قائمة العام بالضبط.
        showEphemeral: true,
      ),
    );
    if (!mounted || picked == null) return;
    switch (picked) {
      case 'image':
        unawaited(_pickDmImage());
      case 'ephemeral':
        unawaited(_pickDmImage(ephemeral: true));
      case 'snapshot':
        unawaited(_pickDmImage(source: ImageSource.camera));
      case 'camera':
        unawaited(_toggleCamera());
      case 'phone-audio':
        unawaited(_togglePhoneAudio());
      case 'console':
        FocusManager.instance.primaryFocus?.unfocus();
        unawaited(
          Navigator.of(context).push(
            roohPageRoute<void>(
              builder: (_) => const ControlConsoleScreen(),
            ),
          ),
        );
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  bool get _canSendMedia =>
      widget.client.joined &&
      widget.client.members.any(
        (member) =>
            member.registered &&
            (member.id == widget.client.selfId ||
                member.deviceId == widget.client.selfDeviceId),
      );

  /// صورة بالخاص — نفس صورة العام (للأسماء المسجلة، أقل من 400KB).
  /// [ephemeral]: صورة مؤقتة (تدمير ذاتي) — أول شي المدة وبعدين الصورة.
  Future<void> _pickDmImage({
    ImageSource source = ImageSource.gallery,
    bool ephemeral = false,
  }) async {
    if (_peerLeft) return;
    if (!_canSendMedia) {
      await showRefNotice(context, 'متاح للأسماء المسجلة فقط');
      return;
    }
    var ephemeralSeconds = 0;
    if (ephemeral) {
      if (!widget.client.serverDmEphemeral) {
        // السيرفر القديم يدزها صورة عادية — فما ندزها أبداً.
        await showRefNotice(
          context,
          'الصورة المؤقتة بالخاص تشتغل بعد تحديث السيرفر',
        );
        return;
      }
      final seconds = await pickEphemeralSeconds(context);
      if (seconds == null || !mounted) return;
      ephemeralSeconds = seconds;
    }
    if (!mounted) return;
    try {
      // «التقاط صورة» بالحاسبة: نافذة الكامرة مالتنا (نفس العام).
      final picked = await pickChatImage(context, source: source);
      if (picked == null) return;
      final bytes = picked.bytes;
      if (bytes.isEmpty || bytes.length > 400 * 1024) {
        _snack('الصورة كبيرة؛ اختار صورة متوسطة أقل من 400KB');
        return;
      }
      final mime = picked.mime;
      if (!mounted || _peerLeft) return;
      // تنرفع بطلب لحاله (الصوت ما يوكف)؛ الفقاعة تبين «معلّقة» لحد ما توصل.
      final sent = await widget.client.sendDmImage(
        widget.member.deviceId,
        media: base64Encode(bytes),
        mime: mime,
        ephemeralSeconds: ephemeralSeconds,
      );
      if (!sent && mounted) _snack('تعذر إرسال الصورة');
    } catch (_) {
      _snack('تعذر اختيار أو إرسال الصورة');
    }
  }

  Future<void> _toggleCamera() async {
    final cam = widget.client.camera;
    if (cam.isOn) {
      await cam.stop();
      if (mounted) setState(() {});
      return;
    }
    final denial = widget.client.cameraStartDenial;
    if (denial != null) {
      await showRefNotice(context, denial);
      return;
    }
    final ok = await cam.start();
    if (mounted) setState(() {});
    if (!ok) _snack(cam.lastError ?? 'تعذّر فتح الكامرة');
  }

  Future<void> _togglePhoneAudio() async {
    final client = widget.client;
    if (!client.micOn || !client.microphoneReady) {
      _snack('شغّل المايك أولاً حتى تشارك صوت الجهاز');
      return;
    }
    final wasSharing = client.phoneAudioSharing;
    final started = await client.togglePhoneAudioSharing();
    final what = 'صوت الجهاز';
    _snack(
      wasSharing
          ? 'تم إيقاف مشاركة $what'
          : started
          ? 'تم بدء مشاركة $what'
          : client.phoneAudioError != null || kIsWeb || defaultTargetPlatform != TargetPlatform.android
          ? (client.phoneAudioError ??
                'تعذّرت المشاركة؛ اختار تبويب أو شاشة وفعّل «مشاركة الصوت»')
          : 'تعذّرت المشاركة؛ تحتاج Android 10 أو أحدث وموافقة النظام.',
    );
  }

  /// الضغط على صورة بالخاص: تنفتح كبيرة (تكبير بالأصابع) وتنسد من X.
  void _openDmImage(String cacheKey, String media) {
    final bytes = roomChatImageBytes(cacheKey, media);
    if (bytes.isEmpty) return;
    unawaited(openChatImageViewer(context, bytes));
  }

  /// سطر «هذا المستخدم غادر الغرفة» بآخر المحادثة (نفس المرجع).
  Widget _leftNotice(Map<String, dynamic> m) {
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: const BoxDecoration(
        color: Color(0xFFFBE7EA),
        border: Border(
          left: BorderSide(color: Color(0xFF9E9E9E), width: 3),
          bottom: BorderSide(color: Color(0xFFD6D6D6), width: 0.9),
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        (m['text'] ?? 'هذا المستخدم غادر الغرفة').toString(),
        textAlign: TextAlign.center,
        textDirection: TextDirection.rtl,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1A1A1A),
        ),
      ),
    );
  }

  void _send() {
    if (_peerLeft || widget.client.stoppedDm) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    widget.client.sendDm(widget.member.deviceId, text);
    _controller.clear();
    // لوحة السمايلات مفتوحة: نبقى عليها (ما نطلّع الكيبورد فوكها).
    if (!_emojiOpen && !_emojiRetiring) _focus.requestFocus();
  }

  /// يتأكد إن الموضع مو بنص حرف إيموجي (زوج UTF-16).
  static int _safeTextOffset(String text, int offset) {
    if (offset <= 0) return 0;
    if (offset >= text.length) return text.length;
    final unit = text.codeUnitAt(offset);
    final before = text.codeUnitAt(offset - 1);
    final splitsPair = unit >= 0xDC00 && unit <= 0xDFFF &&
        before >= 0xD800 && before <= 0xDBFF;
    return splitsPair ? offset + 1 : offset;
  }

  /// نفس العام: السمايل ينحط مكان المؤشر (أو بدل المحدد) — وبلا setState
  /// حتى صفحة الخاص كلها ما تنبني مع كل سمايل.
  void _insertEmoji(String emoji) {
    final value = _controller.value;
    final text = value.text;
    final selection = value.selection;
    var start = selection.isValid ? selection.start : text.length;
    var end = selection.isValid ? selection.end : text.length;
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    start = _safeTextOffset(text, start);
    end = _safeTextOffset(text, end);
    final next = text.replaceRange(start, end, emoji);
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
      composing: TextRange.empty,
    );
  }

  /* ═══ لوحة السمايلات بالخاص = نفس العام بالضبط ═══
   * تطلع مكان الكيبورد تحت مربع «اكتب رسالة» (المربع وزر السمايل والإرسال
   * يبقون ظاهرين)، وزر السمايل يصير زر كيبورد يرجّع الكتابة. */
  bool _emojiOpen = false;

  /// رجعنا من السمايلات للكيبورد: اللوحة تبقى ماسكة المكان وتصغر بقدر
  /// ما يطلع الكيبورد (مثل العام) — بلا قفزة.
  bool _emojiRetiring = false;
  Timer? _emojiRetireTimer;

  void _finishEmojiRetire() {
    _emojiRetireTimer?.cancel();
    _emojiRetireTimer = null;
    if (!_emojiRetiring) return;
    if (mounted) {
      setState(() => _emojiRetiring = false);
    } else {
      _emojiRetiring = false;
    }
  }

  void _switchEmojiToKeyboard() {
    if (!_emojiOpen) return;
    _emojiRetireTimer?.cancel();
    setState(() {
      _emojiOpen = false;
      _emojiRetiring = true;
    });
    _emojiRetireTimer = Timer(
      const Duration(milliseconds: 650),
      _finishEmojiRetire,
    );
  }

  void _showEmojiPicker() {
    if (_peerLeft) return;
    if (_emojiOpen) {
      _switchEmojiToKeyboard();
      _focus.requestFocus();
      return;
    }
    _finishEmojiRetire();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _emojiOpen = true);
  }



  Future<void> _deleteThisChat() async {
    final ok = await _confirmDeleteDm(context, widget.member.name, _roomTheme);
    if (ok != true) return;
    deleteDmCompletely(widget.client, widget.member.deviceId);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  String _contactName() {
    final live = widget.client.memberName(widget.member.deviceId);
    if (live != 'عضو' && live.trim().isNotEmpty) return live;
    final saved = widget.member.name.trim();
    if (saved.isNotEmpty && saved != 'انت' && saved != 'أنت') return saved;
    return 'محادثة خاصة';
  }

  void _returnToGeneral() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _returnToMembers() {
    _returnToGeneral();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      roohMembersOpen.value = true;
    });
  }

  Widget _roomHeader() {
    final client = widget.client;
    final roomTheme = _roomTheme;
    final micCardMaxWidth = MediaQuery.sizeOf(context).width - 132;
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      color: roomTheme.interfaceColor,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            _micCard(client, micCardMaxWidth),
            const Spacer(),
            IconButton(
              tooltip: 'الأعضاء',
              onPressed: _returnToMembers,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 48),
              icon: RoomMembersIcon(count: widget.client.members.length),
            ),
            IconButton(
              tooltip: 'صندوق الخاص',
              onPressed: () => unawaited(showDmInbox(context, client)),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 48),
              // رسالة خاص جديدة (من غير هالمحادثة) = pvt2 بالنقطة الحمرة.
              icon: client.dmUnreadTotal > 0
                  ? Image.asset(
                      'assets/reference_icons/pvt2.png',
                      width: roomHeaderActionIconSize,
                      height: roomHeaderActionIconSize,
                      fit: BoxFit.contain,
                    )
                  : const _DmPngIcon(
                      'private_chat',
                      size: roomHeaderActionIconSize,
                    ),
            ),
            _DmRefMenuButton(
              width: 40,
              entries: const [
                RefMenuEntry('room', 'العودة للغرفة'),
                RefMenuEntry('delete', 'حذف المحادثة'),
              ],
              onSelected: (value) {
                if (value == 'delete') unawaited(_deleteThisChat());
                if (value == 'room') _returnToGeneral();
              },
            ),
          ],
        ),
      ),
    );
  }

  /// شريط اسم صاحب المحادثة تحت شريط الغرفة: لون الغرفة بدرجة أفتح مثل
  /// المرجع، سهم الرجوع يسار، الاسم بالنص عريض، وحذف المحادثة يمين.
  Widget _contactBar() {
    final strip = _roomTheme.dmNameStripColor;
    final ink = _roomTheme.textColorOnSurface(strip);
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: strip,
        border: const Border(
          bottom: BorderSide(color: Color(0x22000000), width: 1),
        ),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            IconButton(
              tooltip: 'رجوع',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
              color: ink,
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: Text(
                _contactName(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'حذف المحادثة',
              onPressed: _deleteThisChat,
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              color: ink,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final client = widget.client;
    final me = client.selfDeviceId;
    final messages =
        client.dms[widget.member.deviceId] ?? const <Map<String, dynamic>>[];
    final styleKey = [
      chatOldTextDesign.value,
      _dmTextSize,
      roohChatBold.value,
      MediaQuery.textScalerOf(context).scale(17),
      client.myName,
      client.selfAvatar,
      client.profileTextColor,
      _memberStyleKey(_selfMember()),
      _memberStyleKey(client.memberByDevice(widget.member.deviceId) ?? widget.member),
      identityHashCode(activeRoomTheme),
      roohLanguage.value,
    ].join('§');
    if (styleKey != _bubbleStyleKey) {
      _bubbleStyleKey = styleKey;
      _bubbleCache = Expando<Widget>('dmBubble');
    }
    if (_peerLeft &&
        (_emojiOpen ||
            _emojiRetiring ||
            _focus.hasFocus ||
            _controller.text.isNotEmpty)) {
      // غادر: نسد السمايلات والكيبورد (المربع صار رمادي ومكتوب بيه
      // «المستخدم غادر الغرفة»).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_peerLeft) return;
        _focus.unfocus();
        if (_controller.text.isNotEmpty) {
          // الكلام اللي كاتبه ما يضيع: إذا رجع (انقطاع قصير) يرجع بالمربع.
          _draftWhilePeerAway = _controller.text;
          _controller.clear();
        }
        dismissRefKeepFocusPopup();
        if (_emojiOpen || _emojiRetiring) {
          _emojiRetireTimer?.cancel();
          setState(() {
            _emojiOpen = false;
            _emojiRetiring = false;
          });
        }
      });
    } else if (!_peerLeft && _draftWhilePeerAway.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _peerLeft || _draftWhilePeerAway.isEmpty) return;
        final draft = _draftWhilePeerAway;
        _draftWhilePeerAway = '';
        if (_controller.text.isNotEmpty) return;
        _controller.value = TextEditingValue(
          text: draft,
          selection: TextSelection.collapsed(offset: draft.length),
        );
      });
    }

    // ⚠️ ما نقرا ارتفاع الكيبورد هنا: لو نقراه الصفحة كلها تنبني بكل إطار
    // من حركة الكيبورد (ثكل). RoomEmojiSlot يتكفل بيه.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeRoomTheme.systemOverlayStyle,
      child: PopScope(
        canPop: !_emojiOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (dismissRefKeepFocusPopup()) return;
          if (_emojiOpen) setState(() => _emojiOpen = false);
        },
        child: Scaffold(
        backgroundColor: activeRoomTheme.chatColor,
        // مثل العام: الكيبورد/السمايلات مكانهم ثابت بـRoomEmojiSlot.
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          top: true,
          bottom: false,
          child: Column(
            children: [
              // الحاسبة (الصورة 31): التبويب بيه الرسائل بس — بلا شريط الغرفة
              // وشريط الاسم ومربع الكتابة (مربع الكتابة اللي تحت يرسل للخاص).
              if (!roohDesktop)
              // شريط الغرفة يتحدّث لحاله (المايك، الحاضرين) بلا ما يعيد
              // بناء الرسائل ومربع الكتابة.
              ListenableBuilder(
                listenable: widget.client,
                builder: (_, _) => _roomHeader(),
              ),
              if (!roohDesktop) _contactBar(),
              Expanded(
                child: roomChatBackground(
                  context, !chatOldTextDesign.value, roohDesktop ? activeRoomTheme.chatColor : Colors.white,
                  messages.isEmpty
                      ? _emptyState()
                      : Stack(
                          children: [
                            Positioned.fill(
                              child: NotificationListener<ScrollNotification>(
                                onNotification: _onListScroll,
                                child: _messageList(messages, me),
                              ),
                            ),
                            Positioned(
                              right: 6,
                              bottom: 8,
                              child: ValueListenableBuilder<int>(
                                valueListenable: _below,
                                builder: (_, below, _) => below < 0
                                    ? const SizedBox.shrink()
                                    : _bottomButton(below),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (!roohDesktop) _composer(),
              // نفس العام بالضبط: بنفس ارتفاع الكيبورد، وتصغر بقدر ما يطلع
              // وقت الرجوع للكيبورد، فمربع الكتابة ما ينط.
              if (!roohDesktop)
              TextFieldTapRegion(
                child: RoomEmojiSlot(
                  open: _emojiOpen,
                  retiring: _emojiRetiring,
                  onRetired: _finishEmojiRetire,
                  reserveKeyboard: true,
                  inputFocus: _focus,
                  bottomColor: roohSystemNavigationBarColor,
                  panel: (height) =>
                      RoomEmojiKeyboard(height: height, onPick: _insertEmoji),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// زر النزول لآخر رسالة — نفس زر العام (السهم وعدد الجديد).
  Widget _bottomButton(int below) {
    return GestureDetector(
      onTap: _goToBottom,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF5FD0C0),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF3FA596)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Colors.white,
              size: 28,
            ),
            if (below > 0) ...[
              const SizedBox(width: 2),
              Text(
                '$below',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// «ولا تكتب ماكو رسائل بعد … اريدها من ادخل فارغة شون العام»: محادثة
  /// بلا رسائل = صفحة فارغة بس (مثل العام بعد مسح النص).
  Widget _emptyState() => const SizedBox.expand();

  /// رسالة الخاص بنفس شكل رسالة العام بالضبط — نفس القياسات ونفس الخط:
  /// خط الرتبة النحيف المتصل، شريط الاسم الرمادي (يكبر وية خط الجهاز حتى
  /// الاسم ما ينقص)، الاسم بنص الشريط والوقت بأقصى اليمين، الصورة
  /// الدائرية، علامة الملكي (p.png) أو العادي (r.png)، والكلام بخط طبيعي
  /// بلون المرسل — عريض بس إذا المرسل مفعّل «عريض» (مثل العام).
  Widget _bubble(Map<String, dynamic> m, bool mine) {
    if (m['system'] == 'left') return _leftNotice(m);
    final messageText = (m['text'] ?? '').toString();
    final isImage = (m['kind'] ?? '').toString() == 'image';
    // صورة مؤقتة بالخاص: فقاعة «اضغط للفتح» — تنفتح مرة وحدة وتتدمر.
    final isEphemeral = (m['kind'] ?? '').toString() == 'ephemeral';
    final media = (m['media'] ?? '').toString();
    // السيرفر الجديد: صورة الخاص رابط تنسحب منه بطلب لحاله (مو بسوكت الصوت).
    final mediaRef = (m['mediaRef'] ?? '').toString();
    final imageKey = 'dm:${m['from']}:${m['at']}';
    final at = (m['at'] as num?)?.toInt() ?? 0;
    final time = at == 0
        ? ''
        : roomClockWithSeconds(DateTime.fromMillisecondsSinceEpoch(at));
    final fromName = (m['fromName'] ?? '').toString().trim();
    final who = mine
        ? widget.client.myName
        : (fromName.isNotEmpty ? fromName : widget.member.name);
    final actualMember = mine
        ? widget.client.memberByDevice(widget.client.selfDeviceId)
        : widget.client.memberByDevice(widget.member.deviceId) ?? widget.member;
    final role = actualMember?.role ?? (m['fromRole'] as num?)?.toInt() ?? 0;
    final railColor = actualMember != null && actualMember.role == role
        ? memberNameColor(actualMember)
        : rankColorFor(role, support: actualMember?.support ?? false);
    final avatar = mine
        ? (widget.client.selfAvatar.isNotEmpty
              ? widget.client.selfAvatar
              : 'avatar:0')
        : ((m['fromAvatar'] ?? widget.member.avatar).toString().isNotEmpty
              ? (m['fromAvatar'] ?? widget.member.avatar).toString()
              : 'avatar:0');
    final verified = m['verified'] == true || actualMember?.registered == true;
    final memberProfileType = actualMember?.registeredProfileType ?? '';
    final profileType = memberProfileType.isNotEmpty
        ? memberProfileType
        : (m['profileType'] ?? '').toString();
    final markAsset = hasRoyalCard(profileType)
        ? 'assets/reference_icons/p.png'
        : 'assets/reference_icons/r.png';
    final textColor = activeRoomTheme.messageTextColor(
      int.tryParse('${m['textColor'] ?? ''}') ??
          (mine ? widget.client.profileTextColor : 0xFF111827),
    );
    // نفس حجم خط العام (اللي أكبّره/أصغّره من الغرفة) ونفس حدوده.
    final fontSize = _dmTextSize.clamp(12.0, roomChatMaxTextSize).toDouble();
    final Widget content;
    if (isEphemeral) {
      content = EphemeralChatBubble(
        client: widget.client,
        mine: mine,
        messageId: (m['ephemeralId'] ?? '').toString(),
        seconds: (m['ephemeralSeconds'] as num?)?.toInt() ?? 0,
        expired: m['expired'] == true,
        pending: m['pending'] == true,
      );
    } else if (isImage) {
      content = media.isEmpty && mediaRef.isNotEmpty
          ? RoomChatRemoteImage(
              client: widget.client,
              messageId: imageKey,
              mediaRef: mediaRef,
            )
          : media.isEmpty
          ? const Text(
              'انتهت صلاحية الصورة',
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF8A8A8A),
              ),
            )
          : GestureDetector(
              onTap: () => _openDmImage(imageKey, media),
              // نفس مربع العام: ياخذ عرض الصورة وطولها (v6.59.61).
              child: roomChatImageThumb(roomChatImageBytes(imageKey, media)),
            );
    } else {
      content = roomChatText(fontSize, textColor,
          roomEmojiInlineSpans(messageText, emojiSize: kRoomChatEmojiSize));
    }
    return RefPressableRow(
      onTap: (rect, position) => unawaited(
        _messageMenu(
          rect,
          position,
          who,
          messageText,
          canCopy: !isImage && !isEphemeral,
        ),
      ),
      child: roomChatMessageLayout(
        context, who: who, avatar: avatar, isVerified: verified,
        nameColor: railColor, profileMarkAsset: actualMember!=null && actualMember.badge.isNotEmpty ? '${widget.client.httpBase}${actualMember.badge}' : markAsset, time: at == 0 ? '' :
          roomClock(DateTime.fromMillisecondsSinceEpoch(at)),
        clockWithSeconds: time, bubble: !chatOldTextDesign.value,
        backgroundColor: roohDesktop ? activeRoomTheme.chatColor : Colors.white, content: content,
        textSize: fontSize,
      ),
    );
  }

  Future<void> _messageMenu(
    Rect? rect,
    Offset? position,
    String who,
    String text, {
    bool canCopy = true,
  }) async {
    final picked = await showDarkChoiceMenu(
      context,
      [if (canCopy) ('copy', 'نسخ'), ('clear', 'مسح النص')],
      anchor: position,
      anchorRect: rect,
    );
    if (!mounted || picked == null) return;
    if (picked == 'copy') {
      await Clipboard.setData(ClipboardData(text: '($who) $text'));
    } else if (picked == 'clear') {
      // مسح النص عندي بس (مثل «مسح النص» بالعام) — المحادثة تبقى بالسيرفر.
      setState(() {
        widget.client.dms[widget.member.deviceId] = <Map<String, dynamic>>[];
      });
    }
  }

  /// شريط الكتابة بالخاص = نفس شريط العام بالضبط: نفس الأيقونات والقياسات،
  /// المربع بنفس التدرّج والإطار والظل ويكبر لحد 8 أسطر، والسمايل يصير
  /// كيبورد لمن تنفتح اللوحة.
  static const ColorFilter _greyscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  /// نفس شكل العام للموقوف: رمادي وشفاف شوية وما ينضغط.
  Widget _stoppedLook(bool stopped, Widget child) => stopped
      ? IgnorePointer(
          child: Opacity(
            opacity: 0.5,
            child: ColorFiltered(colorFilter: _greyscale, child: child),
          ),
        )
      : child;

  bool _micBusy = false;

  /// نفس زر مايك العام: ضغطة وحدة لحد ما تخلص، وإذا فشل يطلع تنبيه.
  Future<void> _toggleMic() async {
    if (_micBusy) return;
    _micBusy = true;
    try {
      await widget.client.toggleMic().timeout(const Duration(seconds: 40));
    } catch (_) {
      widget.client.noteExternalError('تعذّر تشغيل المايك — جرّب مرة ثانية');
    } finally {
      _micBusy = false;
    }
  }

  Widget _composer() {
    final roomTheme = _roomTheme;
    // غادر الغرفة: المربع رمادي ومكتوب «المستخدم غادر الغرفة» (مثل المرجع).
    final left = _peerLeft;
    /* «وقفت شخص كامل وطبيت على خاص … المربع الرمادي والمايك من رمادي
     * تتحول عادي … يضل نفس العام من يتوقف»: الموقوف من الخاص (أو إيقاف
     * كلي) مربع الكتابة يصير «تم ايقافك» والسمايل والإرسال رمادي، والمايك
     * رمادي إذا موقوف من التحدث — بالضبط مثل العام. */
    final client = widget.client;
    final stopped = client.stoppedDm;
    final locked = left || stopped;
    if (stopped && _emojiOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _emojiOpen) setState(() => _emojiOpen = false);
      });
    }
    if (stopped && _focus.hasFocus) _focus.unfocus();
    /* نفس أزرار العام بالضبط (RoomPressFx): تصغر ومربع فاتح وقت الضغط،
     * والمايك يبقى مربعه الفاتح ثابت لمن يكون شغّال. */
    Widget control(Widget child, VoidCallback? onTap, {bool active = false}) {
      final box = SizedBox(
        width: roomComposerControlWidth,
        height: roomComposerControlHeight,
        child: Center(child: child),
      );
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: onTap == null ? box : RoomPressFx(active: active, child: box),
      );
    }
    return Container(
      key: _composerKey,
      decoration: BoxDecoration(
        color: roomTheme.barColor,
        border: Border(
          top: BorderSide(
            color: roomTheme.barTextColor.withValues(alpha: 0.16),
            width: 1,
          ),
        ),
      ),
      child: TextFieldTapRegion(
        child: SafeArea(
          top: false,
          // شريط أزرار النظام/الكيبورد تحت بـRoomEmojiSlot.
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  /* «اني صاعد وطبيت خاص مديظهر التأثير مال اني صاعد على
                   * المايك»: زر المايك يتحدث لحاله (بلا ما تنبني الصفحة)
                   * ويبين شغّال مثل العام بالضبط. */
                  ListenableBuilder(
                    listenable: client,
                    builder: (context, _) {
                      final talkStopped =
                          client.stoppedTalk || !client.canTalkByPolicy;
                      // مضغوط إذا المايك شغّال عندي، أو السيرفر صعّدني
                      // (بالدور/مشترك) — نفس شرط العام.
                      final on = (client.micOn && client.microphoneReady) ||
                          client.onMicByServer;
                      return _stoppedLook(
                        talkStopped,
                        control(
                          Tooltip(
                            message: on ? 'كتم المايك' : 'تشغيل المايك',
                            child: Image.asset(
                              'assets/reference_icons/talkx.png',
                              width: roomComposerActionIconSize,
                              height: roomComposerActionIconSize,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                          _toggleMic,
                          active: on && !talkStopped,
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 5),
                  _stoppedLook(
                    stopped,
                    control(
                      const _DmPngIcon(
                        'more',
                        size: roomComposerActionIconSize,
                      ),
                      locked ? null : () => unawaited(_openMorePopup()),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: roomComposerFieldHeight,
                        maxHeight: 178,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: left ? const Color(0xFFE3E3E3) : null,
                        gradient: left
                            ? null
                            : const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xFFE9E9E9),
                                  Colors.white,
                                  Colors.white,
                                ],
                                stops: [0, 0.32, 1],
                              ),
                        borderRadius: BorderRadius.circular(
                          roomComposerFieldRadius,
                        ),
                        border: Border.all(
                          color: const Color(0xFFB8B8B8),
                          width: roomComposerFieldBorderWidth,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1F000000),
                            blurRadius: 2.5,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        enabled: !locked,
                        readOnly: stopped,
                        inputFormatters: [RoomEmojiCodeFormatter()],
                        onTap: () {
                          // الكيبورد ياخذ مكان السمايلات بلا قفزة.
                          if (_emojiOpen) _switchEmojiToKeyboard();
                        },
                        textDirection: TextDirection.rtl,
                        // نسخة الويب: «انتر» يرسل (مثل العام).
                        keyboardType: kIsWeb
                            ? TextInputType.text
                            : TextInputType.multiline,
                        textInputAction: kIsWeb
                            ? TextInputAction.send
                            : TextInputAction.newline,
                        onEditingComplete: kIsWeb ? _send : null,
                        minLines: 1,
                        maxLines: 8,
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 16, color: Color(client.profileTextColor)),
                        decoration: InputDecoration(
                          hintText: left
                              ? 'المستخدم غادر الغرفة'
                              : stopped
                              ? 'تم ايقافك'
                              : 'اكتب رسالة',
                          hintMaxLines: 1,
                          hintStyle: left
                              ? const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFBDBDBD),
                                )
                              : const TextStyle(fontSize: 16, color: _kFaint),
                          filled: false,
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _stoppedLook(
                    stopped,
                    control(
                      _emojiOpen
                          ? Image.asset(
                              'assets/reference_icons/keyb.png',
                              width: roomComposerActionIconSize,
                              height: roomComposerActionIconSize,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                            )
                          : const _DmPngIcon(
                              'emoji',
                              size: roomComposerActionIconSize,
                            ),
                      locked ? null : _showEmojiPicker,
                    ),
                  ),
                  const SizedBox(width: 4),
                  _stoppedLook(
                    stopped,
                    control(
                      const _DmPngIcon(
                        'send',
                        size: roomComposerActionIconSize,
                      ),
                      locked ? null : _send,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DmPngIcon extends StatelessWidget {
  const _DmPngIcon(this.name, {this.size = 32});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/room_icons/$name.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => Icon(Icons.circle, size: size),
  );
}

/// زر الثلاث شخطات بصفحات الخاص — نفس قائمة المرجع الداكنة (تتلاشى).
class _DmRefMenuButton extends StatelessWidget {
  const _DmRefMenuButton({
    required this.entries,
    required this.onSelected,
    this.width = 40,
  });

  final List<RefMenuEntry<String>> entries;
  final ValueChanged<String> onSelected;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'القائمة',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          final picked = await showRefMenu<String>(
            context,
            entries: entries,
            anchorRect: refGlobalRectOf(context),
            align: RefMenuAlign.end,
          );
          if (picked != null) onSelected(picked);
        },
        child: SizedBox(
          width: width,
          height: 48,
          child: const Center(
            child: _DmPngIcon('menu', size: roomHeaderActionIconSize),
          ),
        ),
      ),
    );
  }
}

/* ═══════════════════════ قائمة العضو (الداكنة) ═══════════════════════ */

Future<void> showMemberReferenceMenu(
  BuildContext context,
  Member member, {
  required VoiceClient client,
  required bool canModerate,
  Offset? anchor,
  Rect? anchorRect,
  ValueChanged<Member>? onMention,
  bool isSelf = false,
  Future<void> Function()? onEditProfile,
  bool fromChat = false,
  String copyText = '',
  bool departed = false,
  VoidCallback? onChangeIcon,
}) async {
  final isIgnored = isRoomMemberIgnored(member);
  final hasMicPermission =
      client.roomPermission('mic', legacyFallback: client.canModerate);
  final targetQueued = client.micQueue.contains(member.deviceId);
  // «تحويل المايك لي» بس إذا آني رافع إيدي (بالدور).
  final canMicSelf =
      isSelf &&
      hasMicPermission &&
      targetQueued &&
      client.micHolder != member.deviceId &&
      !client.micShared.contains(member.deviceId);
  // «اعطاء المايك» بس للي عنده صلاحية المايك (بخيارات المشرف). صاحب الدور
  // العادي ما يكدر يعطيه للي تحته.
  // اسمي وآني بالدور وأكو أحد على المايك: «تحدث مشترك» وياه.
  final canSelfShare = client.canGrantSharedMic && isSelf &&
      client.micQueue.contains(member.deviceId) &&
      client.micHolder.isNotEmpty &&
      client.micHolder != member.deviceId;
  // اسمي وآني على المايك: «كتم صوتي» (الأغنية/مشاركة الصوت تبقى).
  final onMicSelf = isSelf &&
      (client.micHolder == member.deviceId ||
          client.micShared.contains(member.deviceId));

  // الترتيب مثل فيديو المرجع. من قائمة الأعضاء: محادثة خاصة، (مشاهدة
  // الكاميرا)، مشاهدة الملف الشخصي، الاسم، تجاهل، تبليغ. من النص العام:
  // خاص، نسخ، مسح النص، (الملف)، الاسم، تجاهل.
  final entries = departed
      ? <(String, String)>[
          if (copyText.trim().isNotEmpty) ('copy', 'نسخ'),
          ('clear', 'مسح النص'),
          if (client.canModerate &&
              client.roomPermission('clear', legacyFallback: true))
            ('clear_all', 'مسح النص للجميع'),
          ('mention', '${member.name},'),
          ('ignore', isIgnored ? 'إلغاء التجاهل' : 'تجاهل'),
        ]
      : <(String, String)>[
    if (!isSelf) ('dm', 'محادثة خاصة'),
    // الحاسبة (الصورة 28): «مشاهدة الكاميرا» دائماً، رمادية إذا ما متاحة.
    if (!fromChat &&
        ((roohDesktop && !isSelf) ||
            canOfferCameraWatch(
              cameraOn: member.cameraOn,
              isSelf: isSelf,
              deviceId: member.deviceId,
            )))
      ('watch_camera', 'مشاهدة الكاميرا'),
    if (fromChat && copyText.trim().isNotEmpty) ('copy', 'نسخ'),
    // مثل المرجع: «رسالة عامة» بعد «نسخ» ومباشرة فوك «مسح النص».
    if (fromChat && client.canModerate) ('broadcast', 'رسالة عامة'),
    if (fromChat) ('clear', 'مسح النص'),
    // تحت «مسح النص»: «مسح النص للجميع» للمشرف (يطلع سطر أصفر باسمه).
    if (fromChat &&
        client.canModerate &&
        client.roomPermission('clear', legacyFallback: true))
      ('clear_all', 'مسح النص للجميع'),
    if (member.registered) ('profile', 'مشاهدة الملف الشخصي'),
    ('mention', '${member.name},'),
    if (isSelf && member.registered && onEditProfile != null)
      ('edit_profile', 'تعديل الملف'),
    // اسمي بقائمة الأعضاء: تغيير الأيقونة اللي بصف اسمي (فوراً).
    if (isSelf && onChangeIcon != null) ('change_icon', 'تغيير الايقونة'),
    // المشرف يحوّل المايك لنفسه حتى لو مو على المايك.
    if (canSelfShare) ('self_share', 'تحدث مشترك'),
    if (canMicSelf) ('take_mic', 'تحويل المايك لي'),
    if (onMicSelf)
      client.selfVoiceMuted
          ? ('voice_unmute', 'الغاء كتم صوتي')
          : ('voice_mute', 'كتم صوتي'),
    if (!isSelf) ('ignore', isIgnored ? 'إلغاء التجاهل' : 'تجاهل'),
    if (!isSelf && !fromChat) ('report', 'تبليغ'),
    // المشرف الأقل رتبة يشوف «خيارات المشرف» هم، بس جوه بيها
    // «معلومات المستخدم» فقط (مثل المرجع).
    if ((canModerate || client.canModerate) && !isSelf)
      ('moderate', 'خيارات المشرف ◄'),
    // «خيارات السيرفر» برّا خيارات المشرف وتحتها مباشرة (طلب المستخدم):
    // ايقافات كامل البرنامج وحظر السيرفر — للدعم الفني وصاحب البرنامج.
    if (!isSelf && _canOfferServerOptions(client, member))
      ('server', 'خيارات السيرفر ◄'),
  ];
  // القائمة تطلع تحت الصف المضغوط وبنصّه، وتتلاشى بس (مثل المرجع).
  final cameraAvailable = canOfferCameraWatch(
    cameraOn: member.cameraOn,
    isSelf: isSelf,
    deviceId: member.deviceId,
  );
  final menuEntries = <RefMenuEntry<String>>[
    for (var i = 0; i < entries.length; i++)
      if (roohDesktop && entries[i].$1 == 'moderate')
        RefMenuEntry<String>(
          'moderate',
          entries[i].$2,
          submenu: _desktopModerationEntries(client, member, canModerate),
        )
      else if (roohDesktop && entries[i].$1 == 'server')
        RefMenuEntry<String>(
          'server',
          entries[i].$2,
          submenu: [
            for (final (value, label) in _memberServerEntries(client, member))
              RefMenuEntry<String>('srv:$value', label),
          ],
        )
      else
        RefMenuEntry<String>(
          entries[i].$1,
          entries[i].$2,
          enabled: !(roohDesktop &&
              entries[i].$1 == 'watch_camera' &&
              !cameraAvailable),
          // الصورة 28: خط تحت «محادثة خاصة».
          dividerBefore: roohDesktop && i > 0 && entries[i - 1].$1 == 'dm',
        ),
  ];
  final action = await showRefMenu<String>(
    context,
    entries: menuEntries,
    anchorRect: anchorRect,
    anchorPoint: anchor,
  );

  if (!context.mounted) return;
  if (action != null && action.startsWith('mod:')) {
    await _runMemberModerationAction(
      context,
      client,
      member,
      action.substring(4),
      anchor: anchor,
      anchorRect: anchorRect,
    );
    return;
  }
  if (action != null && action.startsWith('srv:')) {
    await _runMemberServerAction(context, client, member, action.substring(4));
    return;
  }
  switch (action) {
    case 'mention':
      onMention?.call(member);
      break;
    case 'copy':
      await Clipboard.setData(ClipboardData(text: copyText));
      break;
    case 'clear':
      client.clearRoomChat();
      break;
    case 'clear_all':
      client.clearRoomChatForAll();
      break;
    case 'broadcast':
      final composed = await showRefComposeDialog(
        context,
        title: 'رسالة عامة',
        checkboxLabel: 'ارسال للمشرفين فقط',
      );
      if (composed != null) {
        client.sendBroadcast(composed.$1, moderatorsOnly: composed.$2);
      }
      break;
    case 'change_icon':
      onChangeIcon?.call();
      break;
    case 'take_mic':
      client.micAdmin('transfer', target: member.deviceId);
      break;
    case 'self_share':
      client.micAdmin('share', target: member.deviceId);
      break;
    case 'voice_mute':
      client.setSelfVoiceMuted(true);
      break;
    case 'voice_unmute':
      client.setSelfVoiceMuted(false);
      break;
    case 'dm':
      if (context.mounted) await showDmChat(context, member, client);
      break;
    case 'ignore':
      final ignored = await toggleRoomMemberIgnored(member);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.block, color: activeRoomTheme.actionTextColor),
                const SizedBox(width: 8),
                Text(ignored ? 'تم تطبيق التجاهل' : 'تم إلغاء التجاهل'),
              ],
            ),
            backgroundColor: activeRoomTheme.notificationSurfaceColor,
          ),
        );
      }
      break;
    case 'report':
      await _showMemberReportDialog(context, client, member);
      break;
    case 'profile':
      if (member.registered && context.mounted) {
        await _showRegisteredProfileCard(
          context,
          member,
          client,
          isOwner: isSelf,
        );
      }
      break;
    case 'watch_camera':
      if (context.mounted &&
          canOfferCameraWatch(
            cameraOn: member.cameraOn,
            isSelf: isSelf,
            deviceId: member.deviceId,
          )) {
        await requestAndOpenCameraWatch(
          context: context,
          client: client,
          deviceId: member.deviceId,
          name: member.name,
        );
      }
      break;
    case 'edit_profile':
      if (isSelf && member.registered && context.mounted) {
        await onEditProfile?.call();
      }
      break;
    case 'moderate':
      await _showMemberModerationMenu(
        context,
        client,
        member,
        canModerate,
        anchor: anchor,
        anchorRect: anchorRect,
      );
      break;
    case 'server':
      await _showMemberServerMenu(
        context,
        client,
        member,
        anchor: anchor,
        anchorRect: anchorRect,
      );
      break;
  }
}

bool _canOfferServerOptions(VoiceClient client, Member member) {
  final target = member.deviceId;
  // الاسم الوهمي ما عنده جهاز حقيقي — ماكو شي ينحظر على مستوى السيرفر.
  if (target.isEmpty || target.startsWith('fake-')) return false;
  return client.myRank >= 8 && client.myRank > member.role;
}

/// «خيارات السيرفر»: ايقاف الخاص/المستخدم/الكاميرا بكامل البرنامج وحظر
/// السيرفر. كانت جوّه «خيارات المشرف» وصارت قائمة مستقلة.
/// خيارات السيرفر (ايقافات البرنامج وحظر السيرفر).
List<(String, String)> _memberServerEntries(VoiceClient client, Member member) {
  final target = member.deviceId;
  final known = client.globalStopsByDevice[target];
  final dmOff = known?.dm ?? false;
  final camOff = known?.camera ?? false;
  final allOff = known?.all ?? false;
  return [
    ('dm', dmOff ? 'الغاء ايقاف الخاص' : 'ايقاف الخاص بكامل البرنامج'),
    ('all', allOff ? 'الغاء ايقاف المستخدم' : 'ايقاف المستخدم بكامل البرنامج'),
    ('camera', camOff ? 'الغاء ايقاف الكاميرا' : 'ايقاف الكاميرا بكامل البرنامج'),
    if (canOfferServerBanAction(
      actorRank: client.myRank,
      actorDeviceId: client.myDeviceId,
      targetDeviceId: target,
    ))
      ...[
        ('server_ban', 'حظر من البرنامج (معرّف التثبيت وعنوان الشبكة)'),
      ],
  ];
}

Future<void> _showMemberServerMenu(
  BuildContext context,
  VoiceClient client,
  Member member, {
  Offset? anchor,
  Rect? anchorRect,
}) async {
  final picked = await _darkChoiceMenu(
    context,
    _memberServerEntries(client, member),
    anchor: anchor,
    anchorRect: anchorRect,
  );
  if (picked == null || !context.mounted) return;
  await _runMemberServerAction(context, client, member, picked);
}

Future<void> _runMemberServerAction(
  BuildContext context,
  VoiceClient client,
  Member member,
  String picked,
) async {
  final target = member.deviceId;
  final known = client.globalStopsByDevice[target];
  final dmOff = known?.dm ?? false;
  final camOff = known?.camera ?? false;
  final allOff = known?.all ?? false;
  switch (picked) {
    case 'dm':
      client.supportStop(target, 'dm', on: !dmOff);
    case 'all':
      client.supportStop(target, 'all', on: !allOff);
    case 'camera':
      client.supportStop(target, 'camera', on: !camOff);
    case 'server_ban':
      await _confirmServerBan(context, client, member);
  }
}

/// «الصور» بنافذة «أنا» بالحاسبة (v6.59.61): ملفي على تبويب «الصور» —
/// اضافة صور وحذفها.
Future<void> showOwnRegisteredProfilePhotos(
  BuildContext context,
  Member member,
  VoiceClient client,
) => _showRegisteredProfileCard(
  context,
  member,
  client,
  isOwner: true,
  initialTab: 2,
);

Future<void> _showRegisteredProfileCard(
  BuildContext context,
  Member member,
  VoiceClient client, {
  required bool isOwner,
  int initialTab = 0,
}) async {
  final imageUrl = registeredProfileImageUrl(
    member.registeredProfileImage,
    client.httpBase,
  );
  // مثل فيديو المرجع: نافذة «تحميل الملف الشخصي» لحد ما توصل بيانات الملف،
  // وبعدها الصفحة تنزلق من اليسار وبيها النقاط الوردية لحد ما تجهز.
  final response = await showRefLoadingDialog<Map<String, dynamic>>(
    context,
    'تحميل الملف الشخصي',
    client.fetchRegisteredProfile(member.id),
  );
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    roohPageRoute<void>(
      desktopSize: const Size(410, 600),
      builder: (_) => _RegisteredProfileViewPage(
        member: member,
        client: client,
        profileImageUrl: imageUrl,
        isOwner: isOwner,
        initialTab: initialTab,
        initialResponse: response,
      ),
    ),
  );
}

class _RegisteredProfileViewPage extends StatefulWidget {
  const _RegisteredProfileViewPage({
    required this.member,
    required this.client,
    required this.profileImageUrl,
    required this.isOwner,
    required this.initialTab,
    this.initialResponse,
  });

  final Member member;
  final VoiceClient client;
  final String profileImageUrl;
  final bool isOwner;
  final int initialTab;

  /// رد السيرفر اللي وصل وقت نافذة «تحميل الملف الشخصي» (إذا موجود).
  final Map<String, dynamic>? initialResponse;

  @override
  State<_RegisteredProfileViewPage> createState() =>
      _RegisteredProfileViewPageState();
}

class _RegisteredProfileViewPageState extends State<_RegisteredProfileViewPage>
    with SingleTickerProviderStateMixin {
  final ImagePicker _imagePicker = ImagePicker();
  Map<String, dynamic> _profile = <String, dynamic>{};
  int _tab = 0;
  int _infoIndex = 0;
  bool _loading = true;
  bool _savingPhoto = false;
  String _loadError = '';

  /// مثل المرجع: الصفحة تبقى فاضية بالنقاط الوردية لحد ما يجهز الملف
  /// (البيانات + الصورة)، وبعدها يطلع كلشي مرة وحدة والبطاقات تنقلب وحدة ورا
  /// الثانية و«رسائلي» تصعد من جوه.
  bool _revealed = false;
  final Completer<void> _profileReady = Completer<void>();
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );

  List<_RegisteredProfileInfoField> get _infoFields {
    final birthday = formatRegisteredBirthday(
      _value('birthday', widget.member.registeredProfileBirthday),
    );
    // ألوان البطاقات مأخوذة من فيديو المرجع.
    return <_RegisteredProfileInfoField>[
      _RegisteredProfileInfoField(
        _ProfileInfoKind.name,
        'الاسم',
        _value('realName', widget.member.registeredProfileRealName),
        const Color(0xFF1B4B7C),
      ),
      _RegisteredProfileInfoField(
        _ProfileInfoKind.gender,
        'الجنس',
        _value('gender', widget.member.registeredProfileGender),
        const Color(0xFFAD6FCC),
      ),
      _RegisteredProfileInfoField(
        _ProfileInfoKind.birthday,
        'تاريخ الميلاد',
        birthday,
        const Color(0xFFC9B8E3),
      ),
      _RegisteredProfileInfoField(
        _ProfileInfoKind.nationality,
        'الجنسية',
        _value('country', widget.member.registeredProfileCountry),
        const Color(0xFF9D99A1),
      ),
      _RegisteredProfileInfoField(
        _ProfileInfoKind.residence,
        'مكان الاقامة',
        _value('city', widget.member.registeredProfileCity),
        const Color(0xFF9EC3CC),
      ),
      _RegisteredProfileInfoField(
        _ProfileInfoKind.social,
        'الحالة الاجتماعية',
        _value('socialStatus', widget.member.registeredProfileSocialStatus),
        const Color(0xFF525252),
      ),
      _RegisteredProfileInfoField(
        _ProfileInfoKind.work,
        'العمل',
        _value('work', widget.member.registeredProfileWork),
        const Color(0xFF8D6E63),
      ),
    ];
  }

  bool get _canManageGallery => widget.isOwner && _profile['isOwner'] == true;

  String _value(String key, String fallback) {
    final value = normalizeRegisteredProfileDisplayText(_profile[key]);
    return value.isEmpty
        ? normalizeRegisteredProfileDisplayText(fallback)
        : value;
  }

  String get _profileImagePath => _value(
    'profileImage',
    normalizeRegisteredProfileImagePath(widget.member.registeredProfileImage),
  );

  String get _coverImageUrl => _profileImagePath.isNotEmpty
      ? registeredProfileImageUrl(_profileImagePath, widget.client.httpBase)
      : widget.profileImageUrl;

  List<String> get _galleryPaths {
    final raw = _profile['gallery'];
    if (raw is! List) return const <String>[];
    return raw
        .map(normalizeRegisteredProfileImagePath)
        .where((path) => path.isNotEmpty)
        .toSet()
        .take(_galleryMax)
        .toList(growable: false);
  }

  /// الحد الأعلى لصور الملف — السيرفر يرسله (هسه 60). قبل جان 12 ثابت،
  /// فبعد الصورة 12 يختفي زر «إضافة صورة» وما يبقى شي تنزل له الصفحة.
  /// سيرفر قديم ما يرسله: نبقى على 12.
  int get _galleryMax {
    final raw = _profile['galleryMax'];
    final max = raw is num ? raw.toInt() : 12;
    return max.clamp(1, 200).toInt();
  }

  int get _viewCount {
    final user = (_profile['user'] ?? widget.member.name)
        .toString()
        .trim()
        .toLowerCase();
    return widget.client.registeredProfileViewCounts[user] ??
        ((_profile['viewCount'] as num?)?.toInt() ?? 0);
  }

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2).toInt();
    widget.client.addListener(_onClientChanged);
    final initial = widget.initialResponse;
    if (initial != null) {
      _applyLoadResponse(initial);
    } else {
      unawaited(_loadProfile());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_prepareReveal());
    });
  }

  void _onClientChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.client.removeListener(_onClientChanged);
    _reveal.dispose();
    super.dispose();
  }

  void _markProfileReady() {
    if (!_profileReady.isCompleted) _profileReady.complete();
  }

  void _applyLoadResponse(Map<String, dynamic> response) {
    final profile = response['profile'];
    if (response['ok'] == true && profile is Map) {
      _profile = Map<String, dynamic>.from(profile);
      _loading = false;
      _loadError = '';
    } else {
      _loading = false;
      _loadError = (response['message'] ?? 'تعذر تحميل الملف').toString();
    }
    _markProfileReady();
  }

  Future<void> _loadProfile() async {
    try {
      final response = await widget.client.fetchRegisteredProfile(
        widget.member.id,
      );
      if (!mounted) return;
      setState(() => _applyLoadResponse(response));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'تعذر الاتصال بالخادم لقراءة الملف';
      });
      _markProfileReady();
    }
  }

  /// النقاط الوردية لحد ما توصل البيانات وتتحمل صورة الملف (أقصاها ثواني
  /// قليلة)، وبعدها يطلع المحتوى بالحركة.
  Future<void> _prepareReveal() async {
    final started = DateTime.now();
    try {
      await _profileReady.future.timeout(const Duration(seconds: 8));
    } catch (_) {}
    if (!mounted) return;
    final url = _coverImageUrl;
    if (url.isNotEmpty) {
      try {
        await precacheImage(
          NetworkImage(url),
          context,
        ).timeout(const Duration(milliseconds: 2500));
      } catch (_) {}
    }
    const minimum = Duration(milliseconds: 450);
    final elapsed = DateTime.now().difference(started);
    if (elapsed < minimum) await Future<void>.delayed(minimum - elapsed);
    if (!mounted) return;
    setState(() => _revealed = true);
    unawaited(_reveal.forward(from: 0));
  }

  void _showMessage(String message) {
    if (!mounted || message.trim().isEmpty) return;
    showRefToast(context, message);
  }

  void _applyProfileResponse(Map<String, dynamic> response) {
    final profile = response['profile'];
    if (response['ok'] == true && profile is Map) {
      setState(() => _profile = Map<String, dynamic>.from(profile));
    } else {
      _showMessage((response['message'] ?? 'تعذر حفظ التغيير').toString());
    }
  }

  Future<void> _addPhoto() async {
    if (!_canManageGallery ||
        _savingPhoto ||
        _galleryPaths.length >= _galleryMax) {
      return;
    }
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        // صور الملف أوضح: دقة وجودة أعلى (الحد صار 768KB).
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 88,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty || bytes.length > registeredProfileImageMaxBytes) {
        _showMessage('حجم الصورة أكبر من 768 كيلوبايت؛ اختار صورة أصغر');
        return;
      }
      setState(() => _savingPhoto = true);
      final response = await widget.client.addRegisteredProfilePhoto(bytes);
      if (!mounted) return;
      _applyProfileResponse(response);
    } catch (_) {
      _showMessage('تعذر اختيار أو رفع الصورة');
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  Future<void> _removePhoto(String imagePath) async {
    final confirm = await showRefConfirm(
      context,
      'هل تريد حذف هذه الصورة من ملفك ؟',
    );
    if (!confirm || !mounted || !_canManageGallery) return;
    setState(() => _savingPhoto = true);
    try {
      final response = await widget.client.removeRegisteredProfilePhoto(
        imagePath,
      );
      if (mounted) _applyProfileResponse(response);
    } catch (_) {
      _showMessage('تعذر حذف الصورة');
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  // شاشة «Preview» مثل المرجع: الصورة، التاريخ، والتعليقات.
  Future<void> _showPhoto(String path) async {
    final url = registeredProfileImageUrl(path, widget.client.httpBase);
    if (url.isEmpty) return;
    await Navigator.of(context).push<void>(
      roohPageRoute<void>(
        builder: (_) => PhotoPreviewPage(
          client: widget.client,
          imagePath: path,
          ownerDeviceId: _isSelfProfile ? '' : widget.member.deviceId,
        ),
      ),
    );
  }

  /// بلا صورة: الأيقونة تملي الدائرة كاملة (ما يبين فراغ حولها).
  Widget _heroFallback(String avatar) => FittedBox(
    fit: BoxFit.cover,
    clipBehavior: Clip.hardEdge,
    child: SizedBox(
      width: 124,
      height: 124,
      child: _profileAvatarFallback(avatar),
    ),
  );

  Widget _profileAvatarFallback(String avatar) {
    if (avatar.trim().isNotEmpty) {
      return avatarVisual(avatar, size: 124, fit: BoxFit.cover);
    }
    return Image.asset(
      'assets/room_icons/member_default.png',
      fit: BoxFit.cover,
    );
  }

  // شريط الملف بلون الغرفة (مثل المرجع)، وشريط الإشعارات يتلوّن من الإطار.
  Color get _profileBarColor => activeRoomTheme.interfaceColor;
  static const Color _profileTabDark = Color(0xFF444444);
  static const Color _profilePageColor = Color(0xFFFAFAFA);
  static const Color _profileLoadingColor = Color(0xFFEEEEEE);
  static const Color _profileCardBorder = Color(0xFFDDDDDD);

  bool get _isSelfProfile =>
      widget.member.id == widget.client.selfId ||
      (widget.member.deviceId.isNotEmpty &&
          widget.member.deviceId == widget.client.selfDeviceId);

  int _statInt(String key) => (_profile[key] as num?)?.toInt() ?? 0;

  String get _presenceText {
    final value = (_profile['presencePercent'] as num?)?.toDouble() ?? 0;
    final clamped = value < 0 ? 0.0 : (value > 100 ? 100.0 : value);
    return clamped == clamped.roundToDouble()
        ? '${clamped.round()}%'
        : '${clamped.toStringAsFixed(1)}%';
  }

  Future<void> _reportProfile() async {
    final confirmed = await showRefReportDialog(
      context,
      'هل تريد التبليغ عن هذا الملف ؟',
    );
    if (!confirmed || !mounted) return;
    widget.client.reportMember(widget.member.deviceId, 'تبليغ عن الملف الشخصي');
    _showMessage('تم التبليغ');
  }

  /// سمك الحلقة البيضاء حول صورة الملف (خفيفة مثل المرجع).
  static const double _profileRingWidth = 3;

  Widget _hero() {
    final liveMember = widget.client.members.where((m) => m.id == widget.member.id).firstOrNull ?? widget.member;
    final glow = liveMember.storyIds.isNotEmpty &&
        liveMember.storyIds.any((id) => !widget.client.seenStories.contains(id));
    final imageUrl = _coverImageUrl;
    final avatar = _value('avatar', widget.member.avatar);
    final statusText = _value(
      'statusText',
      widget.member.registeredProfileStatusText,
    );
    // القياسات من صورة المرجع الجديدة (1080px ÷ 2.75): الغلاف 320، الصورة
    // 153 تبدي من 41، والإطار الأبيض من 105.5 لحد 28.7 قبل آخر الغلاف و29.5
    // من كل جهة — خط الإطار الفوكاني يمر ورا الصورة فيبين «داير مدار»
    // الصورة (الحلقة البيضاء تكمّل الخط). نفس الشكل لملفي وملف غيري.
    const double heroHeight = 320;
    const double avatarSize = 153;
    const double avatarTop = 41;
    const double boxTop = 105.5;
    const double boxBottom = 28.7;
    const double boxSide = 29.5;
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        height: heroHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl.isNotEmpty)
              ClipRect(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: 28,
                    sigmaY: 28,
                    tileMode: TileMode.clamp,
                  ),
                  child: Image.network(
                    imageUrl,
                    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _heroGradient(),
                  ),
                ),
              )
            else
              _heroGradient(),
            // الخلفية المغبشة فاتحة شوية وتذوب بلون الصفحة من جوّه.
            Container(color: Colors.white.withValues(alpha: .12)),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 34,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      _profilePageColor.withValues(alpha: 0),
                      _profilePageColor,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: boxTop,
              left: boxSide,
              right: boxSide,
              bottom: boxBottom,
              child: Container(
                decoration: BoxDecoration(
                  // غامق شوية فوك الخلفية المغبشة (مثل المرجع)، بإطار أبيض
                  // ٢ وزوايا مدورة شوية.
                  color: const Color(0x33000000),
                  borderRadius: BorderRadius.circular(3.5),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1F000000), blurRadius: 6),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10.5),
                alignment: Alignment.bottomCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // الاسم بحجمه الثابت — ما يتصغّر. إذا طويل ينزل سطر ثاني.
                    Text(
                      widget.member.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 32,
                        height: 1.2,
                        shadows: [Shadow(color: Colors.black38, blurRadius: 5)],
                      ),
                    ),
                    if (statusText.isNotEmpty) ...[
                      const SizedBox(height: 9),
                      Text(
                        statusText,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 18.5,
                          height: 1.25,
                          shadows: [
                            Shadow(color: Colors.black45, blurRadius: 4),
                          ],
                        ),
                      ),
                    ] else
                      const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
            Positioned(
              top: avatarTop,
              left: 0,
              right: 0,
              child: Center(
                /* «الايطار يصير على الصورة مو هذا المربع الدائري … الصورة
                 * عبالك مقطوعة»: الصورة تملي الدائرة كاملة، والحلقة البيضاء
                 * الخفيفة (3) تنرسم **فوك** حافة الصورة (foreground) — مو
                 * دائرة بيضاء ورا الصورة والصورة أصغر جوّاها. نفس الشي على
                 * الموبايل والحاسبة والمتصفح. */
                child: GestureDetector(onTap:liveMember.storyIds.isEmpty?null:
                    ()=>showProfileStories(context,widget.client,liveMember), child: Stack(clipBehavior:Clip.none,children:[Container(
                  width: avatarSize,
                  height: avatarSize,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFDADADA),
                    boxShadow: [
                      BoxShadow(color: Color(0x40000000), blurRadius: 9),
                    ],
                  ),
                  foregroundDecoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white,
                      width: _profileRingWidth,
                    ),
                  ),
                  child: ClipOval(
                    child: SizedBox.expand(
                      child: imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, progress) =>
                              progress == null
                              ? child
                              : const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFF8C8C8C),
                                  ),
                                ),
                          errorBuilder: (_, _, _) => _heroFallback(avatar),
                        )
                      : _heroFallback(avatar),
                    ),
                  ),
                ), if(glow) const Positioned.fill(child:StoryGlow(circle:true))])),
              ),
            ),
            if (!_isSelfProfile && widget.member.deviceId.isNotEmpty)
              Positioned(
                top: 6.5,
                right: 11,
                child: Material(
                  color: const Color(0xFFE8394F),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => unawaited(_reportProfile()),
                    child: const SizedBox(
                      width: 23,
                      height: 23,
                      child: Center(
                        child: Text(
                          '!',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_loading)
              const Positioned(
                bottom: 40,
                left: 0,
                right: 0,
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // بلا صورة: رمادي متوسط حتى الإطار الأبيض والاسم الأبيض يبينون (قبل جان
  // فاتح كلش فالإطار ما يبين).
  Widget _heroGradient() => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFB9B9B9), Color(0xFFA2A2A2), Color(0xFF8E8E8E)],
      ),
    ),
  );

  Widget _tabs() {
    const names = <String>['الملف', 'معلومات', 'الصور'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 2, 5, 0),
      child: Container(
        height: 57,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _profileTabDark, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 6,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Directionality(
          textDirection: roohUiDirection,
          child: Row(
            children: List<Widget>.generate(names.length, (index) {
              final selected = _tab == index;
              return Expanded(
                child: Material(
                  color: selected ? _profileTabDark : Colors.white,
                  child: InkWell(
                    onTap: () => setState(() {
                      _tab = index;
                      _infoIndex = 0;
                    }),
                    child: Center(
                      child: Text(
                        names[index],
                        style: TextStyle(
                          color: selected ? Colors.white : _profileTabDark,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  // بطاقات الإحصاء بنفس أيقونات المرجع (الوسام ١ و٣، الدرع، إشارة النت).
  // تطلع وحدة ورا الثانية تنقلب (مثل فيديو المرجع).
  Widget _metricCard(String title, String value, String asset, int index) =>
      Expanded(
        child: _flipIn(
          index,
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 2.5),
        padding: const EdgeInsets.fromLTRB(2, 11, 2, 16),
        decoration: BoxDecoration(
          color: const Color(0xFFF9F9F9),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: _profileCardBorder),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 41,
              child: Center(
                child: Image.asset(
                  'assets/profile_icons/$asset.png',
                  height: 41,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                style: const TextStyle(color: Color(0xFF555555), fontSize: 15),
              ),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  color: Color(0xFF555555),
                  fontSize: 20,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
        ),
      );

  /// البطاقة تنقلب من الجنب وتبين (مثل المرجع لما يطلع المحتوى).
  Widget _flipIn(int index, Widget child) {
    final start = (0.04 + index * 0.11).clamp(0.0, 0.9).toDouble();
    final end = (start + 0.42).clamp(0.0, 1.0).toDouble();
    // drive بدل CurvedAnimation حتى ما تنضاف مستمعات جديدة بكل بناء.
    final animation = _reveal.drive(
      CurveTween(curve: Interval(start, end, curve: Curves.easeOutCubic)),
    );
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value;
        if (t >= 1) return child!;
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.translationValues(26 * (1 - t), 0, 0)
              ..setEntry(3, 2, 0.0015)
              ..rotateY((1 - t) * math.pi / 2),
            child: child,
          ),
        );
      },
    );
  }

  /// «رسائلي» ومربعها يصعدون من جوه ويبينون.
  Widget _revealUp(Widget child) {
    final animation = _reveal.drive(
      CurveTween(
        curve: const Interval(0.28, 0.85, curve: Curves.easeOutCubic),
      ),
    );
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value;
        if (t >= 1) return child!;
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(0, 70 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }

  Widget _profileTabContent() {
    final bio = _value('bio', widget.member.registeredProfileBio);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Directionality(
            textDirection: roohUiDirection,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _metricCard('مشاهدات', '$_viewCount', 'stat_views', 0),
                _metricCard('التواجد', _presenceText, 'stat_presence', 1),
                _metricCard(
                  'التحدث',
                  '${_statInt('talkCount')}',
                  'stat_talk',
                  2,
                ),
                _metricCard('الحظر', '${_statInt('banCount')}', 'stat_ban', 3),
              ],
            ),
          ),
          _revealUp(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 22),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Text(
                      'رسالتي',
                      style: TextStyle(color: Color(0xFF666666), fontSize: 21),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 108),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F0F0),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _profileCardBorder),
                  ),
                  child: Text(
                    bio,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF555555),
                      fontSize: 20,
                      height: 1.6,
                    ),
                  ),
                ),
                // روابط التواصل تطلع بتبويب «الملف» تحت «رسالتي» (مثل المرجع).
                if (_socialLinksRow() case final social?) ...[
                  const SizedBox(height: 30),
                  social,
                ],
                if (_loadError.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    _loadError,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: _kDim),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _goToInfo(int index, int count) {
    if (count == 0) return;
    final next = (index % count + count) % count;
    if (next == _infoIndex) return;
    setState(() => _infoIndex = next);
  }

  // أسهم المرجع: دوائر رمادية فاتحة وبيها «<» «>» بيض، بمستوى العنوان.
  Widget _infoArrow(String label, VoidCallback onTap) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      width: 31,
      height: 31,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xCCD0D0D0),
        shape: BoxShape.circle,
      ),
      child: Text(
        label,
        textDirection: TextDirection.ltr,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    ),
  );

  /// «معلومات» مثل فيديو المرجع: بطاقة ملوّنة وحدة، أيقونة كبيرة وعنوان
  /// وقيمة، أسهم يمين ويسار، وصف أيقونات تحت بخط تحت الحالية. التبديل
  /// يتلاشى (~280ms) بالأسهم أو الأيقونات أو السحب.
  Widget _infoTabContent() {
    final fields = _infoFields;
    if (_infoIndex >= fields.length) _infoIndex = 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(15.5, 32, 15.5, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
        height: 311,
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity.abs() < 150) return;
            _goToInfo(_infoIndex + (velocity > 0 ? 1 : -1), fields.length);
          },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, ?current],
            ),
            child: KeyedSubtree(
              key: ValueKey<int>(_infoIndex),
              child: _infoCardFace(fields[_infoIndex], fields),
            ),
          ),
        ),
          ),
        ],
      ),
    );
  }

  /// روابط التواصل (من تبويب «اجتماعي» بتعديل الملف) مثل المرجع: مربعات
  /// مدوّرة بألوان كل موقع بصف واحد تحت «رسالتي». الضغط ينسخ الرابط.
  Widget? _socialLinksRow() {
    final raw = _profile['social'];
    if (raw is! Map || raw.isEmpty) return null;
    const sites = <String>['facebook', 'youtube', 'instagram', 'x', 'tiktok'];
    final buttons = <Widget>[
      for (final site in sites)
        if ((raw[site] ?? '').toString().isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: GestureDetector(
              onTap: () async {
                await Clipboard.setData(
                  ClipboardData(text: raw[site].toString()),
                );
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم نسخ الرابط')),
                );
              },
              child: _SocialTile(site),
            ),
          ),
    ];
    if (buttons.isEmpty) return null;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: buttons,
      ),
    );
  }

  Widget _infoCardFace(
    _RegisteredProfileInfoField field,
    List<_RegisteredProfileInfoField> fields,
  ) {
    final value = field.value.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: field.color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Column(
              children: [
                const SizedBox(height: 34),
                SizedBox(
                  height: 80,
                  child: Center(child: _ProfileInfoIcon(field.kind, size: 78)),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 38,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 52),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          field.label,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 22.5,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // القيمة (سطر أو سطرين) بالمساحة اللي بين العنوان والأيقونات.
                Expanded(
                  child: Align(
                    alignment: const Alignment(0, -0.15),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: Text(
                        value.isEmpty ? '—' : value,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 27,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
                _infoIconsRow(fields),
                const SizedBox(height: 12),
              ],
            ),
          ),
          Positioned(
            left: 10,
            top: 127,
            child: _infoArrow(
              '<',
              () => _goToInfo(_infoIndex + 1, fields.length),
            ),
          ),
          Positioned(
            right: 10,
            top: 127,
            child: _infoArrow(
              '>',
              () => _goToInfo(_infoIndex - 1, fields.length),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoIconsRow(List<_RegisteredProfileInfoField> fields) {
    return Directionality(
      textDirection: roohUiDirection,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List<Widget>.generate(fields.length, (index) {
          final selected = index == _infoIndex;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _goToInfo(index, fields.length),
            child: SizedBox(
              width: 46,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 24,
                    child: Center(
                      child: _ProfileInfoIcon(fields[index].kind, size: 22),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 37,
                    height: 2.5,
                    color: selected ? Colors.white : Colors.transparent,
                  ),
                ],
              ),
            ),
          );
        }),
        ),
      ),
    );
  }

  Widget _photoTile(String imagePath) {
    final url = registeredProfileImageUrl(imagePath, widget.client.httpBase);
    return ClipRRect(
      borderRadius: BorderRadius.zero,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Material(
            color: activeRoomTheme.barColor.withValues(alpha: .12),
            child: InkWell(
              onTap: () => unawaited(_showPhoto(imagePath)),
              child: url.isEmpty
                  ? const Icon(Icons.broken_image_outlined, color: _kFaint)
                  : Image.network(
                      url,
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: _kFaint,
                        ),
                      ),
                    ),
            ),
          ),
          if (_canManageGallery)
            Positioned(
              top: 2,
              right: 2,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: _savingPhoto
                      ? null
                      : () => unawaited(_removePhoto(imagePath)),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// «الصور»: شبكة ٣ أعمدة، وإذا ما بيها صور «لا يوجد صور» بالنص فوق
  /// (مثل المرجع).
  List<Widget> _photosSlivers() {
    final photos = _galleryPaths;
    final showAdd = _canManageGallery && photos.length < _galleryMax;
    if (photos.isEmpty && !showAdd) {
      return const <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 34, bottom: 24),
            child: Center(
              child: Text(
                'لا يوجد صور',
                textDirection: TextDirection.rtl,
                style: TextStyle(color: Color(0xFF555555), fontSize: 18),
              ),
            ),
          ),
        ),
      ];
    }
    // شبكة مثل المرجع: ٣ صور مربعة بزوايا حادة وفراغ أبيض بينها.
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(15, 30, 15, 15),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 20,
            mainAxisSpacing: 11,
            childAspectRatio: 1,
          ),
          delegate: SliverChildBuilderDelegate(
          (context, index) {
            if (showAdd && index == photos.length) {
              return Material(
                color: activeRoomTheme.barColor.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: _savingPhoto ? null : _addPhoto,
                  borderRadius: BorderRadius.circular(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _savingPhoto
                            ? Icons.hourglass_top
                            : Icons.add_a_photo_outlined,
                        color: activeRoomTheme.barColor,
                        size: 30,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _savingPhoto ? 'جاري الرفع' : 'إضافة صورة',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: activeRoomTheme.barColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return _photoTile(photos[index]);
          },
            childCount: photos.length + (showAdd ? 1 : 0),
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final title = widget.member.name;
    final barText = activeRoomTheme.barTextColor;
    // كل صفحة الملف بقياس ثابت (ما تتأثر بخط الجهاز المكبّر) حتى تطلع
    // مضبوطة مثل المرجع وما تحتاج سحب.
    return MediaQuery.withNoTextScaling(child: _profileScaffold(title, barText));
  }

  Widget _profileScaffold(String title, Color barText) {
    return Scaffold(
      // وقت التحميل الصفحة رمادية فاتحة بس وبنصها النقاط الوردية (مثل المرجع).
      backgroundColor: _revealed ? _profilePageColor : _profileLoadingColor,
      // الحاسبة (الصور 35–43): شريط «الملف الشخصي» الأبيض بالـX الأحمر، وتحت
      // شريط بلون الغرفة بيه «موافق».
      bottomNavigationBar: roohDesktop
          ? DesktopWindowFooter(
              buttons: [('موافق', () => Navigator.of(context).maybePop())],
            )
          : null,
      // شريط مثل المرجع: سهم الرجوع يسار وبعده فاصل، والاسم بالنص.
      appBar: roohDesktop
          ? const DesktopWindowTitleBar(title: 'الملف الشخصي')
          : PreferredSize(
        preferredSize: const Size.fromHeight(50),
        child: Material(
          color: _profileBarColor,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 50,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: SizedBox(
                        width: 54,
                        height: 46,
                        child: Center(
                          child: Image.asset(
                            'assets/reference_icons/back.png',
                            width: 32,
                            height: 32,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: barText.withValues(alpha: 0.35),
                    ),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              color: barText,
                              fontWeight: FontWeight.w800,
                              fontSize: 19,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: barText.withValues(alpha: 0.35),
                    ),
                    const SizedBox(width: 54),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      // الصفحة كلها تنسحب (الغلاف يطلع لفوك) وشريط «الملف/معلومات/الصور»
      // يلزق تحت الشريط الفوكاني — مثل المرجع.
      body: !_revealed
          ? const Center(child: _ProfileDotsLoader())
          : CustomScrollView(
              physics: const ClampingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _hero()),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _PinnedBoxHeader(
                    height: 59,
                    child: ColoredBox(color: _profilePageColor, child: _tabs()),
                  ),
                ),
                if (_tab == 0)
                  SliverToBoxAdapter(child: _profileTabContent())
                else if (_tab == 1)
                  SliverToBoxAdapter(child: _infoTabContent())
                else
                  ..._photosSlivers(),
              ],
            ),
    );
  }
}

enum _ProfileInfoKind {
  name,
  gender,
  birthday,
  nationality,
  residence,
  social,
  work,
}

class _RegisteredProfileInfoField {
  const _RegisteredProfileInfoField(
    this.kind,
    this.label,
    this.value,
    this.color,
  );

  final _ProfileInfoKind kind;
  final String label;
  final String value;
  final Color color;
}

/// أيقونات بطاقات «معلومات» قريبة من رسوم المرجع (بطاقة هوية، رمز الجنس،
/// كيكة، علم، كرة أرضية بدبوس، قلب، حقيبة).
class _ProfileInfoIcon extends StatelessWidget {
  const _ProfileInfoIcon(this.kind, {required this.size});

  final _ProfileInfoKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    switch (kind) {
      case _ProfileInfoKind.name:
        return CustomPaint(
          size: Size(size * 1.6, size),
          painter: const _IdCardIconPainter(),
        );
      case _ProfileInfoKind.gender:
        return Image.asset(
          'assets/reference_icons/pfm.png',
          width: size,
          height: size,
          color: const Color(0xFF3FC1E4),
          colorBlendMode: BlendMode.srcIn,
          filterQuality: FilterQuality.medium,
        );
      case _ProfileInfoKind.birthday:
        return Image.asset(
          roomEmojiAsset(118),
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
        );
      case _ProfileInfoKind.nationality:
        return Icon(Icons.flag, color: const Color(0xFFE53935), size: size);
      case _ProfileInfoKind.residence:
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Icon(
                  Icons.public,
                  color: const Color(0xFFF1F1F1),
                  size: size * 0.92,
                ),
              ),
              Positioned(
                right: -size * 0.04,
                top: -size * 0.06,
                child: Icon(
                  Icons.location_on,
                  color: const Color(0xFFE53935),
                  size: size * 0.52,
                ),
              ),
            ],
          ),
        );
      case _ProfileInfoKind.social:
        return Image.asset(
          roomEmojiAsset(97),
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
        );
      case _ProfileInfoKind.work:
        return Icon(Icons.work, color: const Color(0xFFC6D45A), size: size);
    }
  }
}

/// بطاقة هوية مرسومة: مربع أبيض، صورة شخص برتقالية يسار، وخطوط زرقاء يمين.
class _IdCardIconPainter extends CustomPainter {
  const _IdCardIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final card = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(h * 0.1),
    );
    canvas.drawRRect(card, Paint()..color = Colors.white);
    final photo = Rect.fromLTWH(w * 0.05, h * 0.12, w * 0.3, h * 0.76);
    canvas.drawRect(photo, Paint()..color = const Color(0xFFF39237));
    canvas.save();
    canvas.clipRect(photo);
    final person = Paint()..color = const Color(0xFF1F4E79);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(photo.center.dx, photo.bottom + photo.height * 0.12),
        width: photo.width * 0.95,
        height: photo.height * 0.7,
      ),
      person,
    );
    canvas.drawCircle(
      Offset(photo.center.dx, photo.top + photo.height * 0.4),
      photo.width * 0.27,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(photo.center.dx, photo.top + photo.height * 0.4),
      photo.width * 0.21,
      person,
    );
    canvas.restore();
    final orange = Paint()
      ..color = const Color(0xFFF39237)
      ..strokeWidth = h * 0.045;
    final blue = Paint()
      ..color = const Color(0xFF1F4E79)
      ..strokeWidth = h * 0.045;
    final left = w * 0.42;
    final right = w * 0.93;
    canvas.drawLine(
      Offset(left, h * 0.2),
      Offset(left + (right - left) * 0.45, h * 0.2),
      orange,
    );
    for (var i = 0; i < 6; i++) {
      final y = h * (0.33 + i * 0.105);
      canvas.drawLine(
        Offset(left, y),
        Offset(left + w * 0.04, y),
        orange,
      );
      canvas.drawLine(Offset(left + w * 0.07, y), Offset(right, y), blue);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// النقاط الوردية الثلاث مثل المرجع (تكبر وتصغر وحدة ورا الثانية).
class _ProfileDotsLoader extends StatefulWidget {
  const _ProfileDotsLoader();

  static const Color color = Color(0xFF3A8182);

  @override
  State<_ProfileDotsLoader> createState() => _ProfileDotsLoaderState();
}

class _ProfileDotsLoaderState extends State<_ProfileDotsLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _scaleFor(int index) {
    final t = (_controller.value - index * 0.16) % 1.0;
    final double wave;
    if (t < 0.4) {
      wave = Curves.easeInOut.transform(t / 0.4);
    } else if (t < 0.8) {
      wave = 1 - Curves.easeInOut.transform((t - 0.4) / 0.4);
    } else {
      wave = 0;
    }
    return 0.2 + 0.8 * wave;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3.5),
              child: Transform.scale(
                scale: _scaleFor(i),
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: const BoxDecoration(
                    color: _ProfileDotsLoader.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// رأس ثابت (يلزق فوق) بارتفاع محدد.
class _PinnedBoxHeader extends SliverPersistentHeaderDelegate {
  _PinnedBoxHeader({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SizedBox(height: height, child: child);

  @override
  bool shouldRebuild(covariant _PinnedBoxHeader oldDelegate) => true;
}

Widget _darkMenuItem(String label, VoidCallback onTap, {bool isTitle = false}) {
  return InkWell(
    onTap: onTap,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      child: Text(
        label,
        textAlign: TextAlign.right,
        style: TextStyle(
          color: isTitle
              ? _roomActionText.withValues(alpha: .72)
              : _roomActionText,
          fontSize: isTitle ? 15 : 16,
          fontWeight: isTitle ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    ),
  );
}

Widget _darkDivider() =>
    Divider(height: 1, thickness: 1, color: _roomActionDivider);

/// حالة الشخص بالنسبة للمايك وصلاحياتي عليه (للقائمتين: الهاتف والحاسبة).
({
  bool isHolder,
  bool inQueue,
  bool isShared,
  bool timed,
  bool onMic,
  bool canMic,
  bool canPunish,
  bool outranks,
})
_moderationFlags(VoiceClient client, Member member, bool canModerate) {
  final target = member.deviceId;
  final isHolder = client.micHolder.isNotEmpty && client.micHolder == target;
  final inQueue = client.micQueue.contains(target);
  final isShared = client.micShared.contains(target);
  final timed = client.micMode == 'timed';
  final onMic = isHolder || isShared || (!timed && !member.muted);
  // صلاحية المايك ما تعتمد على رتبة الشخص المضغوط عليه: خيارات المايك
  // تطلع على الكل (أعلى أو أقل رتبة).
  // v6.59.67: «إذا انحذفت الصلاحيات الخيارات ما تختفي — تضل، وبس يكله لا
  // تتوفر لديك صلاحية». الخيار يطلع لكل مشرف، والصلاحية تنفحص بالضغط.
  final canMic = canModerate || client.canModerate;
  // طرد/حظر/ايقاف/تحذير لمن رتبته أقل فقط، مثل المرجع.
  // داخل الغرفة الماستر الرئيسي (6) فوك الروت (7): يكدر يطرده/يحظره/يوقفه.
  bool beats(int mine, int theirs) {
    if (mine == 6 && theirs == 7) return true;
    if (mine == 7 && theirs == 6) return false;
    return mine > theirs;
  }

  final outranks = beats(client.myRank, member.role);
  return (
    isHolder: isHolder,
    inQueue: inQueue,
    isShared: isShared,
    timed: timed,
    onMic: onMic,
    canMic: canMic,
    canPunish: canModerate && outranks,
    outranks: outranks,
  );
}

/// خيارات المشرف بالهاتف (الترتيب نفس الصور المرجعية للهاتف).
List<(String, String)> _memberModerationEntries(
  VoiceClient client,
  Member member,
  bool canModerate,
) {
  final f = _moderationFlags(client, member, canModerate);
  // إذا رتبتي أقل أو نفس رتبة الشخص (مثلاً هو روت أو ماستر): بس
  // «معلومات المستخدم» وخيارات المايك. السيرفر هو اللي يقرر بالأخير.
  return <(String, String)>[
    ('info', 'معلومات المستخدم'),
    if (f.outranks && f.canPunish) ...[
      ('kick', 'طرد'),
      ('ban', 'حظر'),
      ('stop', member.stopped ? 'الغاء الايقاف' : 'ايقاف'),
      ('warn', 'ارسال تحذير'),
    ],
    if (f.canMic) ...[
      // «سحب المايك»: من اللي على المايك (هو وحده) أو شيله من الدور.
      if (f.onMic || f.inQueue) ('pull', 'سحب المايك'),
      if (f.isHolder && f.timed) ('renew', 'تحديث وقت التكلم'),
      if (f.isHolder && f.timed) ('unlimited', 'وقت تكلم مفتوح'),
      if (f.onMic) ('only', 'سحب المايك من الجميع الا هذا'),
      // «اعطاء المايك» بس للي رافع إيده (بالدور).
      if (!f.onMic && f.inQueue) ('give', 'اعطاء المايك'),
      if (client.canGrantSharedMic && !f.onMic && f.inQueue)
        ('share', 'تحدث مشترك'),
      if (f.isShared) ('unshare', 'الغاء التحدث المشترك'),
    ],
  ];
}

/* ═══ «خيارات المشرف ▸» بالحاسبة (الصور 64 و67) ═══
 * قائمة فرعية يمين قائمة العضو، بمجموعات وخطوط مثل الصور: حظر/ايقاف/طرد،
 * بعدها المايك، بعدها تحذير/مسح النص/معلومات المستخدم/رسالة عامة، وآخر
 * شي لوحة التحكم. القيم تبدي بـ«mod:». */
List<RefMenuEntry<String>> _desktopModerationEntries(
  VoiceClient client,
  Member member,
  bool canModerate,
) {
  final f = _moderationFlags(client, member, canModerate);
  final punish = f.outranks && f.canPunish;
  final canClear = client.canModerate;
  final canPanel = client.canModerate;
  final items = <RefMenuEntry<String>>[];
  var newGroup = false;
  void add(String value, String label) {
    items.add(
      RefMenuEntry<String>(
        'mod:$value',
        label,
        dividerBefore: newGroup && items.isNotEmpty,
      ),
    );
    newGroup = false;
  }

  void group() => newGroup = true;

  if (punish) {
    add('ban', 'حظر');
    add('stop', member.stopped ? 'الغاء الايقاف' : 'ايقاف');
    add('kick', 'طرد');
  }
  group();
  if (f.canMic) {
    if (f.isHolder && f.timed) {
      add('renew', 'تحديث وقت التحدث');
      add('unlimited', 'وقت تحدث مفتوح');
    }
    if (f.onMic || f.inQueue) add('pull', 'سحب المايك');
    if (f.onMic) add('only', 'سحب المايك من الجميع الا هذا المستخدم');
    if (!f.onMic && f.inQueue) add('give', 'اعطاء المايك');
    if (client.canGrantSharedMic && !f.onMic && f.inQueue) {
      add('share', 'تحدث مشترك');
    }
    if (f.isShared) add('unshare', 'الغاء التحدث المشترك');
  }
  group();
  if (punish) add('warn', 'ارسال تحذير');
  if (canClear) add('clear_all', 'مسح النص للجميع');
  add('info', 'معلومات المستخدم');
  if (client.canModerate) add('broadcast', 'رسالة عامة');
  group();
  if (canPanel) add('panel', 'لوحة التحكم');
  return items;
}

Future<void> _showMemberModerationMenu(
  BuildContext context,
  VoiceClient client,
  Member member,
  bool canModerate, {
  Offset? anchor,
  Rect? anchorRect,
}) async {
  final entries = _memberModerationEntries(client, member, canModerate);
  final action = await showRefMenu<String>(
    context,
    entries: [for (final (value, label) in entries) RefMenuEntry(value, label)],
    anchorRect: anchorRect,
    anchorPoint: anchor,
  );
  if (action == null || !context.mounted) return;
  await _runMemberModerationAction(
    context,
    client,
    member,
    action,
    anchor: anchor,
    anchorRect: anchorRect,
  );
}

/// ينفّذ خيار المشرف المختار (من قائمة الهاتف أو القائمة الفرعية بالحاسبة).
Future<void> _runMemberModerationAction(
  BuildContext context,
  VoiceClient client,
  Member member,
  String action, {
  Offset? anchor,
  Rect? anchorRect,
}) async {
  final target = member.deviceId;
  final isHolder = client.micHolder.isNotEmpty && client.micHolder == target;
  final inQueue = client.micQueue.contains(target);
  final isShared = client.micShared.contains(target);
  // الصلاحية المطلوبة لكل خيار — إذا انشالت: «لا تتوفر لديك صلاحية».
  final permissionKey = switch (action) {
    'kick' => 'kick',
    'ban' => 'ban',
    'stop' || 'warn' => 'stop',
    'pull' || 'renew' || 'unlimited' || 'only' || 'give' || 'share' ||
    'unshare' => 'mic',
    'clear_all' => 'clear',
    'broadcast' => 'public',
    _ => '',
  };
  final allowed = switch (permissionKey) {
    '' => true,
    'clear' => client.roomPermission('clear', legacyFallback: true),
    'public' => client.roomPermission('public', legacyFallback: true),
    'mic' => client.roomPermission('mic', legacyFallback: client.canModerate),
    _ => client.roomPermission(permissionKey, legacyFallback: client.canModerate),
  };
  final panelDenied = action == 'panel' &&
      !(client.myRank == 3 || client.canManageRoomSettings ||
          client.roomPermission('logs', legacyFallback: false) ||
          client.roomPermission('accounts', legacyFallback: false));
  if (!allowed || panelDenied) {
    if (context.mounted) await showRefNotice(context, 'لا تتوفر لديك صلاحية');
    return;
  }
  switch (action) {
    case 'clear_all':
      client.clearRoomChatForAll();
      break;
    case 'broadcast':
      final broadcastDraft = await showRefComposeDialog(
        context,
        title: 'رسالة عامة',
        checkboxLabel: 'ارسال للمشرفين فقط',
      );
      if (broadcastDraft != null) {
        client.sendBroadcast(
          broadcastDraft.$1,
          moderatorsOnly: broadcastDraft.$2,
        );
      }
      break;
    case 'panel':
      if (context.mounted) await showRoomSettings(context);
      break;
    case 'info':
      // السيرفر هو اللي يقرر الصلاحية ويرجّع السبب — قبل كان التطبيق
      // يرفض من عنده («صلاحيتك غير كافية») حتى على الأسماء الوهمية.
      await _showMemberDetailsDialog(context, client, member);
      break;
    case 'kick':
      client.kick(target);
      break;
    case 'ban':
      client.ban(target);
      break;
    case 'stop':
      if (member.stopped) {
        client.unstopMember(target);
        break;
      }
      // الحاسبة (Capture23): نافذة وحدة بيها الأنواع والمدة.
      if (roohDesktop) {
        final stopPick = await _showDesktopStopDialog(context, member);
        if (stopPick == null) break;
        final stopScopes = stopPick.$1;
        final stopMinutes = stopPick.$2;
        if (stopScopes.length == 4) {
          client.stopMember(target, minutes: stopMinutes, scope: 'all');
        } else {
          // السيرفر يجمع الأنواع (إيقاف ثاني يضيف على الأول).
          for (final scope in stopScopes) {
            client.stopMember(target, minutes: stopMinutes, scope: scope);
          }
        }
        break;
      }
      // أول شي نوع الإيقاف (مثل المرجع)، وبعدها المدة.
      final stopScope = await _darkChoiceMenu(
        context,
        const [
          ('all', 'ايقاف كلي'),
          ('chat', 'الرسائل العامة'),
          ('talk', 'التحدث'),
          ('dm', 'الرسائل الخاصة'),
          ('camera', 'الكاميرا'),
        ],
        anchor: anchor,
        anchorRect: anchorRect,
      );
      if (stopScope == null || !context.mounted) break;
      // مدة الإيقاف مثل المرجع («المدة: 15 دقيقة»).
      final pickedMinutes = await showRefMenu<int>(
        context,
        entries: const [
          RefMenuEntry(5, '5 دقائق'),
          RefMenuEntry(15, '15 دقيقة'),
          RefMenuEntry(30, '30 دقيقة'),
          RefMenuEntry(60, 'ساعة'),
          RefMenuEntry(0, 'بدون مدة'),
        ],
        anchorRect: anchorRect,
        anchorPoint: anchor,
      );
      if (pickedMinutes == null) break;
      client.stopMember(target, minutes: pickedMinutes, scope: stopScope);
      break;
    case 'warn':
      // نفس مربع «رسالة عامة» (مثل المرجع).
      final composed = await showRefComposeDialog(
        context,
        title: 'ارسال تحذير',
        hint: 'اكتب رسالة',
      );
      if (composed != null) client.warnMember(target, composed.$1);
      break;
    case 'pull':
      // السيرفر يسحب هذا الشخص بس (المشتركين الباقين يبقون).
      if (isHolder || isShared || !inQueue) {
        client.micAdmin('pull', target: target);
      } else {
        client.micAdmin('dequeue', target: target);
      }
      break;
    case 'renew':
      client.micAdmin('renew', target: target);
      break;
    case 'unlimited':
      client.micAdmin('unlimited', target: target);
      break;
    case 'only':
      client.micAdmin('only', target: target);
      break;
    case 'give':
      // «اعطاء المايك» = تحويل، يشتغل حتى لو المايك فاضي.
      client.micAdmin('transfer', target: target);
      break;
    case 'share':
      client.micAdmin('share', target: target);
      break;
    case 'unshare':
      client.micAdmin('unshare', target: target);
      break;
  }
}

/* ═══ نافذة «ايقاف» بالحاسبة (Capture23) ═══
 * شريط بلون الغرفة (سماعة، «ايقاف»، X أحمر)، صورة واسم الشخص، أربع مربعات
 * (النص، الرسائل الخاصة، التحدث، الكاميرا) كلها مأشرة، و«المدة :» بقائمة
 * منسدلة، وتحت «ايقاف» و«الغاء». المدة أكثرها يوم (حد السيرفر) أو دائم. */
Future<(List<String>, int)?> _showDesktopStopDialog(
  BuildContext context,
  Member member,
) {
  const scopes = <(String, String)>[
    ('chat', 'النص'),
    ('dm', 'الرسائل الخاصة'),
    ('talk', 'التحدث'),
    ('camera', 'الكاميرا'),
  ];
  const durations = <(int, String)>[
    (15, '15 دقيقة'),
    (60, '1 ساعة'),
    (360, '6 ساعات'),
    (1440, '1 يوم'),
    (0, 'دائم'),
  ];
  final chosen = <String>{for (final (value, _) in scopes) value};
  var minutes = 0;
  final bar = activeRoomTheme.interfaceColor;
  final barText = activeRoomTheme.actionTextColor;
  return showGeneralDialog<(List<String>, int)>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق',
    barrierColor: const Color(0x14000000),
    transitionDuration: const Duration(milliseconds: 100),
    pageBuilder: (dialogContext, _, _) => StatefulBuilder(
      builder: (dialogContext, setLocal) {
        Widget check(String value, String label) => InkWell(
          onTap: () => setLocal(() {
            if (!chosen.remove(value)) chosen.add(value);
          }),
          child: SizedBox(
            width: 150,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  Icon(
                    chosen.contains(value)
                        ? Icons.check_box
                        : Icons.check_box_outline_blank,
                    size: 18,
                    color: const Color(0xFF333333),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
                  ),
                ],
              ),
            ),
          ),
        );
        return Center(
          // النافذة تنسحب من شريط عنوانها (مثل نوافذ Lgana).
          child: DesktopMovableWindow(
          child: Material(
            color: bar,
            elevation: 10,
            child: Container(
              width: 340,
              decoration: BoxDecoration(
                border: Border.all(color: Color.lerp(bar, Colors.black, 0.3)!),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 30,
                    padding: const EdgeInsets.only(left: 6, right: 4),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        Expanded(
                          child: DesktopWindowDragArea(
                            child: Row(
                              textDirection: TextDirection.ltr,
                              children: [
                                Icon(Icons.headphones, size: 18, color: barText),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'ايقاف',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 12.5, color: barText),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        DesktopRedCloseButton(
                          onTap: () => Navigator.of(dialogContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    color: Colors.white,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 26,
                                height: 26,
                                child: avatarVisual(member.avatar, size: 26),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  member.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF111111),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 12),
                          Wrap(
                            children: [
                              for (final (value, label) in scopes)
                                check(value, label),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Text(
                                'المدة :',
                                textDirection: TextDirection.rtl,
                                style: TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Container(
                                  height: 26,
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: const Color(0xFFBDBDBD)),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<int>(
                                      value: minutes,
                                      isExpanded: true,
                                      isDense: true,
                                      iconSize: 18,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Color(0xFF111111),
                                      ),
                                      items: [
                                        for (final (value, label) in durations)
                                          DropdownMenuItem<int>(
                                            value: value,
                                            child: Text(
                                              label,
                                              textDirection: TextDirection.rtl,
                                            ),
                                          ),
                                      ],
                                      onChanged: (value) =>
                                          setLocal(() => minutes = value ?? 0),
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
                  DesktopWindowFooter(
                    buttons: [
                      (
                        'ايقاف',
                        chosen.isEmpty
                            ? null
                            : () => Navigator.of(dialogContext).pop((
                                [
                                  for (final (value, _) in scopes)
                                    if (chosen.contains(value)) value,
                                ],
                                minutes,
                              )),
                      ),
                      ('الغاء', () => Navigator.of(dialogContext).pop()),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ),
        );
      },
    ),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

/// نسخة عامة من القائمة الداكنة (للاستعمال من الشاشات الثانية).
Future<String?> showDarkChoiceMenu(
  BuildContext context,
  List<(String, String)> entries, {
  Offset? anchor,
  Rect? anchorRect,
  double? width,
}) => _darkChoiceMenu(
  context,
  entries,
  anchor: anchor,
  anchorRect: anchorRect,
  width: width,
);

/// قائمة داكنة بالنص (مثل قوائم المرجع) — ترجع القيمة المختارة.
Future<String?> _darkChoiceMenu(
  BuildContext context,
  List<(String, String)> entries, {
  Offset? anchor,
  Rect? anchorRect,
  double? width,
}) {
  return showRefMenu<String>(
    context,
    entries: [for (final (value, label) in entries) RefMenuEntry(value, label)],
    anchorRect: anchorRect,
    anchorPoint: anchor,
    width: width,
  );
}

Future<void> _confirmServerBan(
  BuildContext context,
  VoiceClient client,
  Member member,
) async {
  final reasonController = TextEditingController();
  try {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: roohUiDirection,
        child: AlertDialog(
          title: const Text('حظر من البرنامج'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'راح ينمنع ${member.name} من البرنامج كله باستخدام معرّف التثبيت الحالي وملخص عنوان الشبكة ضمن مدة الحظر المحددة.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                maxLength: 120,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'سبب الحظر (اختياري)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _kRed),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('حظر سيرفر'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    if (!canOfferServerBanAction(
      actorRank: client.myRank,
      actorDeviceId: client.myDeviceId,
      targetDeviceId: member.deviceId,
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('صلاحيتك غير كافية لحظر السيرفر')),
      );
      return;
    }
    client.banServer(
      member.deviceId,
      reason: reasonController.text.trim(),
    );
  } finally {
    _disposeAfterDialog(reasonController);
  }
}

/// حقل النافذة يبقى مرسوم لحد ما تخلص حركة السدّ — نتخلص منه بعدها حتى ما
/// يطلع «TextEditingController was used after being disposed».
void _disposeAfterDialog(TextEditingController controller) {
  Future<void>.delayed(const Duration(milliseconds: 600), controller.dispose);
}

Future<void> _showMemberReportDialog(
  BuildContext context,
  VoiceClient client,
  Member member,
) async {
  final controller = TextEditingController();
  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final screen = MediaQuery.sizeOf(dialogContext);
        final width = (screen.width * 0.78).clamp(250.0, 360.0).toDouble();
        return Dialog(
          backgroundColor: _roomActionSurface,
          constraints: BoxConstraints(minWidth: 0, maxWidth: width),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(color: _roomActionDivider, width: 1),
          ),
          child: SizedBox(
            width: width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 47,
                  child: Center(
                    child: Text(
                      'تبليغ',
                      style: TextStyle(
                        color: _roomActionText,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                _darkDivider(),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: controller,
                    autofocus: true,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 500,
                    style: TextStyle(color: _roomActionText, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'اكتب سبب التبليغ عن ${member.name}',
                      hintStyle: TextStyle(
                        color: _roomActionText.withValues(alpha: .56),
                      ),
                      counterStyle: TextStyle(
                        color: _roomActionText.withValues(alpha: .56),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: _roomActionDivider),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: _roomActionText.withValues(alpha: .72),
                        ),
                      ),
                    ),
                  ),
                ),
                _darkDivider(),
                _darkMenuItem('إلغاء', () => Navigator.pop(dialogContext)),
                _darkDivider(),
                InkWell(
                  onTap: () {
                    final reason = controller.text.trim();
                    if (reason.isEmpty) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(content: Text('اكتب سبب التبليغ أولاً')),
                      );
                      return;
                    }
                    Navigator.of(dialogContext).pop();
                    client.reportMember(member.deviceId, reason);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم إرسال التبليغ للمخولين'),
                        ),
                      );
                    }
                  },
                  child: const SizedBox(
                    height: 48,
                    child: Center(
                      child: Text(
                        'إرسال التبليغ',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  } finally {
    _disposeAfterDialog(controller);
  }
}

/// ═══════════ معلومات المستخدم — مثل الصورة ═══════════
/// نافذة بيضاء بعرض الشاشة: اسم المستخدم، معرف الاتصال، الدولة، المدة،
/// وزر «موافق» وردي بالشريط الرمادي جوه.
/// «معلومات المستخدم» (لأدوات المشرف بالحاسبة).
Future<void> showMemberDetails(
  BuildContext context,
  VoiceClient client,
  Member member,
) => _showMemberDetailsDialog(context, client, member);

Future<void> _showMemberDetailsDialog(
  BuildContext context,
  VoiceClient client,
  Member member,
) async {
  final info = await client.requestModeratorMemberInfo(member.deviceId);
  if (!context.mounted) return;
  final error = info['error']?.trim() ?? '';
  if (error.isNotEmpty) {
    await showRefNotice(context, error);
    return;
  }
  final name = (info['name'] ?? '').trim().isNotEmpty
      ? info['name']!.trim()
      : member.name;
  var connection = (info['connectionId'] ?? '').trim();
  if (connection.isEmpty) {
    final fp = (info['ipFingerprint'] ?? '').trim();
    connection = fp.length >= 8 ? fp.substring(0, 8).toUpperCase() : fp;
  }
  final country = (info['memberCountry'] ?? '').trim().isNotEmpty
      ? info['memberCountry']!.trim()
      : (info['country'] ?? '').trim();
  final minutes = int.tryParse((info['minutes'] ?? '').trim()) ?? 0;
  final device = deviceTypeLabel(
    (info['platform'] ?? '').trim().isNotEmpty
        ? info['platform']!.trim()
        : member.platform,
  );
  final lines = roohDesktop
      // الحاسبة (الصورة 66): «معلومات المستخدم» عريض وتحته السطور.
      ? <String>[
          'معلومات المستخدم',
          'الاسم : $name',
          'الدولة : ${country.isEmpty ? '-' : country}',
          'نوع الجهاز : $device',
          'IP : ${connection.isEmpty ? '-' : connection}',
          'Duration : $minutes mins',
        ]
      : <String>[
          'آسم المستخدم : $name',
          'معرف الاتصال : ${connection.isEmpty ? '-' : connection}',
          'الدولة : ${country.isEmpty ? '-' : country}',
          'نوع الجهاز : $device',
          'المدة : $minutes mins',
        ];
  await showRefDialog<bool>(
    context,
    message: lines.join('\n'),
    actions: const [RefDialogAction<bool>('موافق', true)],
    desktopIcon: const Icon(
      Icons.person_search,
      size: 40,
      color: Color(0xFF3F6F1F),
    ),
    desktopLtrLines: true,
  );
}

/* ═══════════════════════ نافذة الطرد/الحظر ═══════════════════════ */

Future<void> showRemovedDialog(
  BuildContext context, {
  required String title,
  required String message,
  required bool permanent,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final theme = activeRoomTheme;
      final surface = theme.isRoomActive
          ? theme.notificationSurfaceColor
          : Colors.white;
      final foreground = theme.textColorOnSurface(surface);
      return AlertDialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              permanent ? Icons.block_rounded : Icons.exit_to_app_rounded,
              color: foreground,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(
            fontSize: 14,
            height: 1.8,
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.lightActionSurfaceColor,
              foregroundColor: theme.actionTextColor,
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('رجوع لقائمة الغرف'),
          ),
        ],
      );
    },
  );
}

/* ═══════════════════════ مكتبة سمايلات DM ═══════════════════════ */

class DmEmojiCategory {
  final String name;
  final IconData icon;
  final List<String> emojis;
  const DmEmojiCategory(this.name, this.icon, this.emojis);
}

final List<DmEmojiCategory> dmEmojiCategories = [
  DmEmojiCategory('وجوه', Icons.emoji_emotions_rounded, [
    '😀',
    '😃',
    '😄',
    '😁',
    '😆',
    '😅',
    '😂',
    '🤣',
    '🥲',
    '☺️',
    '😊',
    '😇',
    '🙂',
    '🙃',
    '😉',
    '😌',
    '😍',
    '🥰',
    '😘',
    '😗',
    '😙',
    '😚',
    '😋',
    '😛',
    '😝',
    '😜',
    '🤪',
    '🤨',
    '🧐',
    '🤓',
    '😎',
    '🥸',
    '🤩',
    '🥳',
    '😏',
    '😒',
    '😞',
    '😔',
    '😟',
    '😕',
    '🙁',
    '☹️',
    '😣',
    '😖',
    '😫',
    '😩',
    '🥺',
    '😢',
    '😭',
    '😤',
    '😠',
    '😡',
    '🤬',
    '🤯',
    '😳',
    '🥵',
    '🥶',
    '😱',
    '😨',
    '😰',
    '😥',
    '😓',
    '🤗',
    '🤔',
    '🤭',
    '🤫',
    '🤥',
    '😶',
    '😐',
    '😑',
    '😬',
    '🙄',
    '😯',
    '😦',
    '😧',
    '😮',
    '😲',
    '🥱',
    '😴',
    '🤤',
    '😪',
    '😵',
    '🤐',
    '🥴',
    '🤢',
    '🤮',
    '🤧',
    '😷',
    '🤒',
    '🤕',
    '🤑',
    '🤠',
    '😈',
    '👿',
    '👹',
    '👺',
    '🤡',
    '💩',
    '👻',
    '💀',
    '☠️',
    '👽',
    '👾',
    '🤖',
    '🎃',
    '😺',
    '😸',
    '😹',
    '😻',
    '😼',
    '😽',
    '🙀',
    '😿',
    '😾',
  ]),
  DmEmojiCategory('إيدين', Icons.back_hand_rounded, [
    '👋',
    '🤚',
    '🖐️',
    '✋',
    '🖖',
    '👌',
    '🤌',
    '🤏',
    '✌️',
    '🤞',
    '🤟',
    '🤘',
    '🤙',
    '👈',
    '👉',
    '👆',
    '🖕',
    '👇',
    '☝️',
    '👍',
    '👎',
    '✊',
    '👊',
    '🤛',
    '🤜',
    '👏',
    '🙌',
    '👐',
    '🤲',
    '🤝',
    '🙏',
    '✍️',
    '💅',
    '🤳',
    '💪',
    '🦾',
    '🦵',
    '🦶',
    '👂',
    '🦻',
    '👃',
    '🧠',
    '🫀',
    '🫁',
    '🦷',
    '🦴',
    '👀',
    '👁️',
    '👅',
    '👄',
    '💋',
    '🫦',
  ]),
  DmEmojiCategory('قلوب', Icons.favorite_rounded, [
    '❤️',
    '🧡',
    '💛',
    '💚',
    '💙',
    '💜',
    '🖤',
    '🤍',
    '🤎',
    '💔',
    '❣️',
    '💕',
    '💞',
    '💓',
    '💗',
    '💖',
    '💘',
    '💝',
    '💟',
    '♥️',
    '💌',
    '💋',
    '💍',
    '💎',
    '🌹',
    '🥀',
    '🌺',
    '🌸',
    '🌼',
    '🌻',
    '🌷',
    '🌱',
    '🌿',
    '🍀',
    '🌾',
    '🌵',
    '🌴',
    '🌳',
    '🌲',
    '🍁',
    '🍂',
    '🍃',
  ]),
  DmEmojiCategory('حيوانات', Icons.pets_rounded, [
    '🐶',
    '🐱',
    '🐭',
    '🐹',
    '🐰',
    '🦊',
    '🐻',
    '🐼',
    '🐨',
    '🐯',
    '🦁',
    '🐮',
    '🐷',
    '🐸',
    '🐵',
    '🙈',
    '🙉',
    '🙊',
    '🐒',
    '🐔',
    '🐧',
    '🐦',
    '🐤',
    '🐣',
    '🐥',
    '🦆',
    '🦅',
    '🦉',
    '🦇',
    '🐺',
    '🐗',
    '🐴',
    '🦄',
    '🐝',
    '🐛',
    '🦋',
    '🐌',
    '🐞',
    '🐜',
    '🦟',
    '🦗',
    '🕷️',
    '🦂',
    '🐢',
    '🐍',
    '🦎',
    '🦖',
    '🦕',
    '🐙',
    '🦑',
    '🦐',
    '🦞',
    '🦀',
    '🐡',
    '🐠',
    '🐟',
    '🐬',
    '🐳',
    '🐋',
    '🦈',
  ]),
  DmEmojiCategory('طعام', Icons.restaurant_rounded, [
    '🍎',
    '🍐',
    '🍊',
    '🍋',
    '🍌',
    '🍉',
    '🍇',
    '🍓',
    '🫐',
    '🍈',
    '🍒',
    '🍑',
    '🥭',
    '🍍',
    '🥥',
    '🥝',
    '🍅',
    '🍆',
    '🥑',
    '🥦',
    '🥬',
    '🥒',
    '🌶️',
    '🫑',
    '🌽',
    '🥕',
    '🫒',
    '🧄',
    '🧅',
    '🥔',
    '🍠',
    '🥐',
    '🥯',
    '🍞',
    '🥖',
    '🥨',
    '🧀',
    '🥚',
    '🍳',
    '🧈',
    '🥞',
    '🧇',
    '🥓',
    '🥩',
    '🍗',
    '🍖',
    '🦴',
    '🌭',
    '🍔',
    '🍟',
    '🍕',
    '🥪',
    '🥙',
    '🧆',
    '🌮',
    '🌯',
    '🫔',
    '🥗',
    '🥘',
    '🫕',
    '🍝',
    '🍜',
    '🍲',
    '🍛',
    '🍣',
    '🍱',
    '🥟',
    '🍤',
    '🍙',
    '🍚',
    '🍘',
    '🍥',
    '🥠',
    '🥮',
    '🍢',
    '🍡',
    '🍧',
    '🍨',
    '🍦',
    '🥧',
  ]),
  DmEmojiCategory('رموز', Icons.star_rounded, [
    '⭐',
    '🌟',
    '✨',
    '⚡',
    '🔥',
    '💥',
    '💫',
    '💦',
    '💨',
    '🕳️',
    '💣',
    '💬',
    '👁️‍🗨️',
    '🗨️',
    '🗯️',
    '💭',
    '💤',
    '🎉',
    '🎊',
    '🎈',
    '🎁',
    '🎀',
    '🪄',
    '🎩',
    '👑',
    '💄',
    '💍',
    '👓',
    '🕶️',
    '🥽',
    '🎯',
    '🎲',
    '🎰',
    '🧩',
    '🎮',
    '🕹️',
    '🏆',
    '🥇',
    '🥈',
    '🥉',
    '🏅',
    '🎖️',
    '🏵️',
    '🎗️',
    '🎫',
    '🎟️',
    '🎪',
    '🎭',
    '🎨',
    '🎬',
    '🎤',
    '🎧',
    '🎼',
    '🎵',
    '🎶',
    '🥁',
    '🎷',
    '🎸',
    '🎹',
    '🎺',
    '🎻',
  ]),
];

class DmEmojiSheet extends StatefulWidget {
  const DmEmojiSheet({
    super.key,
    required this.onPick,
    required this.onClose,
    this.accent = defaultRoomBarColor,
    this.surfaceColor = defaultRoomChatColor,
  });
  final ValueChanged<String> onPick;
  final VoidCallback onClose;
  final Color accent;
  final Color surfaceColor;

  @override
  State<DmEmojiSheet> createState() => _DmEmojiSheetState();
}

class _DmEmojiSheetState extends State<DmEmojiSheet> {
  int _cat = 0;

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final cat = dmEmojiCategories[_cat];
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.45,
      decoration: BoxDecoration(
        color: widget.surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.emoji_emotions_rounded,
                  color: Color(0xFFFFC107),
                  size: 22,
                ),
                const SizedBox(width: 8),
                const Text(
                  'السمايلات',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: _kText,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.keyboard_rounded, color: _kDim),
                  tooltip: 'رجوع للكتابة',
                ),
                IconButton(
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded, color: _kDim),
                  tooltip: 'إغلاق',
                ),
              ],
            ),
          ),
          Container(
            height: 44,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: widget.accent.withValues(alpha: 0.22)),
                bottom: BorderSide(
                  color: widget.accent.withValues(alpha: 0.22),
                ),
              ),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              itemCount: dmEmojiCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 4),
              itemBuilder: (context, i) {
                final on = i == _cat;
                final c = dmEmojiCategories[i];
                return GestureDetector(
                  onTap: () => setState(() => _cat = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: on
                          ? widget.accent.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: on ? widget.accent : _kLine,
                        width: on ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          c.icon,
                          size: 16,
                          color: on ? widget.accent : _kDim,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          c.name,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: on ? widget.accent : _kDim,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
              ),
              itemCount: cat.emojis.length,
              itemBuilder: (context, i) {
                final e = cat.emojis[i];
                return InkWell(
                  onTap: () => widget.onPick(e),
                  borderRadius: BorderRadius.circular(8),
                  child: Center(
                    child: Text(e, style: const TextStyle(fontSize: 26)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}


/// مربع موقع تواصل بملف الشخص (مثل المرجع): خلفية بلون الموقع وشعار أبيض.
class _SocialTile extends StatelessWidget {
  const _SocialTile(this.site);

  final String site;

  @override
  Widget build(BuildContext context) {
    const size = 50.0;
    final Gradient background = switch (site) {
      'facebook' => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF4F86DC), Color(0xFF2D5BB5)],
      ),
      'youtube' => const LinearGradient(
        colors: [Color(0xFFE5392D), Color(0xFFD12A20)],
      ),
      'instagram' => const LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [
          Color(0xFFFFC83D),
          Color(0xFFF2563A),
          Color(0xFFD62A7E),
          Color(0xFF8A3AB9),
        ],
      ),
      'x' => const LinearGradient(
        colors: [Color(0xFF55ACEE), Color(0xFF3B94D9)],
      ),
      _ => const LinearGradient(
        colors: [Color(0xFF111111), Color(0xFF000000)],
      ),
    };
    final Widget glyph = switch (site) {
      'facebook' => const Text(
        'f',
        style: TextStyle(
          color: Colors.white,
          fontSize: 38,
          fontWeight: FontWeight.w900,
          height: 1.15,
        ),
      ),
      'youtube' => Container(
        width: 30,
        height: 21,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Icon(
          Icons.play_arrow_rounded,
          color: Color(0xFFD12A20),
          size: 19,
        ),
      ),
      'instagram' => const Icon(
        Icons.camera_alt_outlined,
        color: Colors.white,
        size: 30,
      ),
      'x' => const Text(
        'X',
        style: TextStyle(
          color: Colors.white,
          fontSize: 28,
          fontWeight: FontWeight.w900,
        ),
      ),
      _ => const Icon(
        Icons.music_note_rounded,
        color: Colors.white,
        size: 32,
        shadows: [
          Shadow(color: Color(0xFF25F4EE), offset: Offset(-1.5, -1)),
          Shadow(color: Color(0xFFFE2C55), offset: Offset(1.5, 1)),
        ],
      ),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: background,
        borderRadius: BorderRadius.circular(9),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: glyph,
    );
  }
}
