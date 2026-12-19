import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'room_theme.dart';

/// يتابع الصفحات المفتوحة بالـNavigator الرئيسي، حتى نعرف أي صفحة مخفية
/// تحت صفحة كاملة (غير شفافة) فوكها.
///
/// ⚠️ ما نعتمد على secondaryAnimation مال الصفحة: صفحة الغرفة
/// (MaterialPageRoute) ما تتحرك ويه صفحة RefInstantPageRoute فوكها (مثل
/// الخاص)، فـsecondaryAnimation تبقى «dismissed» وكأن ماكو شي فوكها.
class RouteCoverObserver extends NavigatorObserver {
  final List<Route<dynamic>> _routes = <Route<dynamic>>[];

  /// يتغيّر كل ما تنفتح أو تنسد صفحة.
  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// [route] مخفية: أكو صفحة كاملة (opaque) فوكها. النوافذ المنبثقة
  /// (حوارات، قوائم) شفافة فما تحسب.
  bool covers(Route<dynamic> route) {
    final index = _routes.indexOf(route);
    if (index < 0) return false;
    for (var i = index + 1; i < _routes.length; i++) {
      final above = _routes[i];
      if (above is TransitionRoute && above.opaque) return true;
    }
    return false;
  }

  void _changed() => changes.value++;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _changed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (newRoute != null) {
      if (index >= 0) {
        _routes[index] = newRoute;
      } else {
        _routes.add(newRoute);
      }
    } else if (index >= 0) {
      _routes.removeAt(index);
    }
    _changed();
  }
}

/// ينادي [action] هسه، أو بعد الإطار إذا احنا بنص البناء (حتى setState
/// ما ينادى وقت البناء).
void runOutsideBuild(VoidCallback action) {
  final binding = SchedulerBinding.instance;
  if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
    binding.addPostFrameCallback((_) => action());
  } else {
    action();
  }
}

/// متابع الـNavigator الرئيسي — ينحط بـMaterialApp.navigatorObservers.
final RouteCoverObserver roohRouteCover = RouteCoverObserver();

/// نفس القائمة دائماً (حتى الـNavigator ما يعيد ربط المتابع بكل بناء).
final List<NavigatorObserver> roohNavigatorObservers =
    List<NavigatorObserver>.unmodifiable(<NavigatorObserver>[
      roohRouteCover,
      // تعتيم شريط الإشعارات وشريط الرجوع ويا النوافذ (room_theme.dart).
      roohSystemBarsDimObserver,
    ]);

/// صفحة مغطّاة بصفحة كاملة ثانية فوكها (الخاص، صندوق الخاص، الملف…).
///
/// **ليش؟** المستخدم: «من اكتب او ظهر كيبورد بالخاص … ديعلك». الغرفة
/// (العام والقائمة والأعضاء) جانت تنبني من جديد مع كل تحديث من السيرفر
/// (مين ديحجي، الحاضرين، المايك…) حتى وهي مخفية تحت الخاص — شغل على
/// الفاضي ياخذ من سرعة الخاص وانت تكتب. هسه التحديث يتأجل لحد ما ترجع
/// الغرفة تبين، وتنبني مرة وحدة بآخر حالة (بنفس اللحظة اللي ترجع بيها).
///
/// إذا الـNavigator ما بيه [RouteCoverObserver] الصفحة تتحدث عادي (مثل قبل).
mixin RouteCoverAwareState<T extends StatefulWidget> on State<T> {
  ModalRoute<dynamic>? _route;
  RouteCoverObserver? _observer;
  bool _staleWhileCovered = false;

  /// صفحة كاملة فوك هاي الصفحة (ما تبين).
  bool get routeCovered {
    final route = _route;
    final observer = _observer;
    return route != null && observer != null && observer.covers(route);
  }

  /// بدال `setState(() {})` للتحديثات الجاية من السيرفر: إذا الصفحة مخفية
  /// نأجلها لحد ما ترجع تبين.
  void refreshUnlessCovered() {
    if (!mounted) return;
    if (routeCovered) {
      _staleWhileCovered = true;
      return;
    }
    setState(() {});
  }

  /// ينادى بعد ما ترجع الصفحة تبين وتنبني بآخر حالة (إذا جان أكو تحديث
  /// متأجل).
  void didUncoverStale() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    RouteCoverObserver? observer;
    final navigator = Navigator.maybeOf(context);
    if (navigator != null) {
      for (final candidate in navigator.widget.observers) {
        if (candidate is RouteCoverObserver) {
          observer = candidate;
          break;
        }
      }
    }
    if (identical(observer, _observer)) return;
    _observer?.changes.removeListener(_onRoutesChanged);
    _observer = observer;
    _observer?.changes.addListener(_onRoutesChanged);
  }

  void _onRoutesChanged() {
    if (!_staleWhileCovered || routeCovered) return;
    _catchUp();
  }

  void _catchUp() {
    if (!mounted || !_staleWhileCovered) return;
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) => _catchUp());
      return;
    }
    _staleWhileCovered = false;
    setState(() {});
    didUncoverStale();
  }

  @override
  void dispose() {
    _observer?.changes.removeListener(_onRoutesChanged);
    _observer = null;
    super.dispose();
  }
}
