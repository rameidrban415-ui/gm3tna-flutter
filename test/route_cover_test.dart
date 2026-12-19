import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/ref_page_transitions.dart';
import 'package:rooh_voice/route_cover.dart';

/* «من اكتب او ظهر كيبورد بالخاص … ديعلك»: الغرفة المخفية تحت الخاص ما
 * تنبني مع كل تحديث من السيرفر؛ تنبني مرة وحدة لمن ترجع تبين. */

class _Source extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _Probe extends StatefulWidget {
  const _Probe({required this.source, required this.log});

  final _Source source;
  final List<String> log;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with RouteCoverAwareState<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.source.addListener(refreshUnlessCovered);
  }

  @override
  void dispose() {
    widget.source.removeListener(refreshUnlessCovered);
    super.dispose();
  }

  @override
  void didUncoverStale() => widget.log.add('uncovered');

  @override
  Widget build(BuildContext context) {
    widget.log.add('build');
    return const SizedBox.expand();
  }
}

void main() {
  testWidgets('a page under another full page skips rebuilds and catches up once', (
    tester,
  ) async {
    final source = _Source();
    final log = <String>[];
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: <NavigatorObserver>[RouteCoverObserver()],
        home: _Probe(source: source, log: log),
      ),
    );
    log.clear();

    // ظاهرة: كل تحديث يبني.
    source.ping();
    await tester.pump();
    expect(log, <String>['build']);

    // صفحة كاملة فوكها (مثل الخاص): ولا بناء مع التحديثات.
    unawaited(
      navigator.currentState!.push(
        RefInstantPageRoute<void>(builder: (_) => const SizedBox.expand()),
      ),
    );
    await tester.pumpAndSettle();
    log.clear();
    for (var i = 0; i < 6; i++) {
      source.ping();
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(log, isEmpty);

    // رجعنا: تنبني مرة وحدة بآخر حالة.
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(log.where((entry) => entry == 'build'), hasLength(1));
    expect(log, contains('uncovered'));

    // وترجع تتحدث عادي.
    log.clear();
    source.ping();
    await tester.pump();
    expect(log, <String>['build']);
  });

  testWidgets('nothing pending while covered means no extra rebuild on return', (
    tester,
  ) async {
    final source = _Source();
    final log = <String>[];
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: <NavigatorObserver>[RouteCoverObserver()],
        home: _Probe(source: source, log: log),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        RefInstantPageRoute<void>(builder: (_) => const SizedBox.expand()),
      ),
    );
    await tester.pumpAndSettle();
    log.clear();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(log, isNot(contains('uncovered')));
  });

  testWidgets('without the observer a covered page still updates (safe fallback)', (
    tester,
  ) async {
    final source = _Source();
    final log = <String>[];
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: _Probe(source: source, log: log),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        RefInstantPageRoute<void>(builder: (_) => const SizedBox.expand()),
      ),
    );
    await tester.pumpAndSettle();
    log.clear();
    source.ping();
    await tester.pump();
    expect(log, <String>['build']);
  });

  testWidgets('a dialog does not hide the page: it keeps updating', (
    tester,
  ) async {
    final source = _Source();
    final log = <String>[];
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: <NavigatorObserver>[RouteCoverObserver()],
        home: _Probe(source: source, log: log),
      ),
    );
    unawaited(
      showDialog<void>(
        context: navigator.currentContext!,
        builder: (_) => const SizedBox(width: 10, height: 10),
      ),
    );
    await tester.pumpAndSettle();
    log.clear();
    source.ping();
    await tester.pump();
    expect(log, <String>['build']);
  });
}
