import 'package:flutter/foundation.dart' show ChangeNotifier, ValueNotifier;

import 'voice_client.dart' show Member;

export 'desktop_chrome.dart';
export 'desktop_flag.dart';
export 'desktop_window.dart';

/* ═══ نسخة الحاسبة (لابتوب) ═══
 * «أريد نسخة لابتوب بهذا الشكل… بس كلشي نفس الهاتف، والهاتف ما يتغير».
 * نفس السورس ونفس الكود: بس على ويندوز/لينكس/ماك الواجهة تنرسم بشكل
 * الحاسبة (الأعضاء يسار، الخاص تبويبات، كلك يمين…). الهاتف والويب يبقون
 * مثل ما هم بالضبط. */

/// العضو المختار بقائمة الأعضاء (كلك عليه) — أدوات المشرف (طرد، حظر،
/// معلومات المستخدم) تشتغل عليه، وصفّه يتلوّن.
final ValueNotifier<Member?> desktopSelectedMember = ValueNotifier<Member?>(null);

/// تبويب الخاص بالحاسبة ما بيه مربع كتابة خاص بيه (مثل الصورة 31): مربع
/// الكتابة اللي تحت هو نفسه، ولمن يكون تبويب خاص مختار يرسل لهذا الخاص.
class DesktopDmTarget {
  const DesktopDmTarget({
    required this.send,
    required this.image,
    required this.blockedReason,
  });

  /// يرسل النص؛ يرجع false إذا ما انرسل (غادر، موقوف…).
  final bool Function(String text) send;

  /// «رفع صورة» (false) أو «التقاط صورة» (true) للخاص — من زر ❝ ▾.
  final void Function(bool camera) image;

  /// سبب المنع (يطلع بمربع الكتابة) أو null إذا يكدر يرسل.
  final String? Function() blockedReason;
}

/// الخاص المفتوح بكل تبويب (بـdeviceId).
final Map<String, DesktopDmTarget> desktopDmTargets = <String, DesktopDmTarget>{};

/// تبويب خاص مفتوح بنسخة الحاسبة.
class DesktopDmTab {
  DesktopDmTab(this.member, {this.departed = false});
  Member member;
  bool departed;
}

/// تبويبات الخاص فوك العام («الجميع» + تبويب لكل محادثة خاصة).
class DesktopDmTabs extends ChangeNotifier {
  DesktopDmTabs._();
  static final DesktopDmTabs i = DesktopDmTabs._();

  /// الغرفة بشكل الحاسبة معروضة هسه — فالخاص ينفتح تبويب مو صفحة.
  bool attached = false;

  final List<DesktopDmTab> tabs = <DesktopDmTab>[];

  /// '' = «الجميع» (العام)، وإلا رقم جهاز صاحب المحادثة.
  String selected = '';

  DesktopDmTab? tabFor(String deviceId) {
    for (final tab in tabs) {
      if (tab.member.deviceId == deviceId) return tab;
    }
    return null;
  }

  void open(Member member, {bool departed = false, bool select = true}) {
    final id = member.deviceId;
    if (id.isEmpty) return;
    final existing = tabFor(id);
    if (existing == null) {
      tabs.add(DesktopDmTab(member, departed: departed));
    } else {
      existing
        ..member = member
        ..departed = departed;
    }
    if (select) selected = id;
    notifyListeners();
  }

  void select(String deviceId) {
    if (selected == deviceId) return;
    selected = deviceId;
    notifyListeners();
  }

  void close(String deviceId) {
    final index = tabs.indexWhere((t) => t.member.deviceId == deviceId);
    if (index < 0) return;
    tabs.removeAt(index);
    if (selected == deviceId) {
      selected = tabs.isEmpty
          ? ''
          : tabs[index.clamp(0, tabs.length - 1)].member.deviceId;
    }
    notifyListeners();
  }

  void reset() {
    if (tabs.isEmpty && selected.isEmpty) return;
    tabs.clear();
    selected = '';
    notifyListeners();
  }
}
