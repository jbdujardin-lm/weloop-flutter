import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart'
    show WebViewPlatform;
import 'package:weloop_flutter/src/weloop.dart' show answerTimeout;
import 'package:weloop_flutter/weloop_flutter.dart';

import 'fake_webview.dart';

void main() {
  late FakeWebViewPlatform platform;
  late Weloop weloop;
  late List<WeloopEvent> events;
  late List<Object> errors;

  setUp(() {
    platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
    events = [];
    errors = [];
    weloop = Weloop(projectId: 'p', tokenProvider: () async => 'token');
    weloop.events.listen(events.add, onError: errors.add);
  });

  tearDown(() => weloop.dispose());

  Iterable<WeloopEvent> surveys() =>
      events.where((event) => event.name == 'survey');

  group('a due survey', () {
    testWidgets('comes as an event, with its ID and kind', (tester) async {
      await weloop.start();
      platform.controller.deliverSurvey('s1', kind: 'csat');
      await tester.pump();
      expect(surveys(), const [
        WeloopEvent('survey', {'id': 's1', 'kind': 'csat'}),
      ]);
    });

    testWidgets('comes again when the page reloads on its own', (tester) async {
      await weloop.start();
      platform.controller
        ..restart()
        ..post('ready');
      await tester.pump();
      platform.controller.deliverSurvey('s1');
      await tester.pump();
      expect(surveys(), hasLength(1));
    });

    testWidgets('is lost on a page that refuses the script, not the sign-in', (
      tester,
    ) async {
      final started = weloop.start();
      platform.controller.surveyScriptError = StateError('ResizeObserver');
      await started;
      await tester.pump(); // Delivers the stream's error.
      expect(errors, [isA<StateError>()]);
      expect(platform.controller.calls('identify'), hasLength(1));
    });
  });

  group('a page out of the window', () {
    const iOS = TargetPlatformVariant({TargetPlatform.iOS});

    testWidgets('hears a late answer to a trigger on iOS', (tester) async {
      await weloop.start();
      await tester.pump(const Duration(minutes: 2));
      platform.controller.sleeps = true;
      await weloop.triggerSurvey('order');
      await tester.pump(const Duration(seconds: 25));
      platform.controller.deliverSurvey('s1');
      await tester.pump();
      expect(surveys(), hasLength(1));
      await tester.pump(const Duration(minutes: 2)); // Lets the timers end.
    }, variant: iOS);

    testWidgets('hears a late answer to the sign-in on iOS', (tester) async {
      final started = weloop.start();
      platform.controller.sleeps = true;
      await started;
      await tester.pump(const Duration(seconds: 25));
      platform.controller.post('unread', {'count': 2});
      await tester.pump();
      expect(weloop.unreadCount.value, 2);
      await tester.pump(const Duration(minutes: 2)); // Lets the timers end.
    }, variant: iOS);

    testWidgets('is left to sleep once no answer can come', (tester) async {
      await weloop.start();
      await weloop.triggerSurvey('order');
      await tester.pump(answerTimeout + const Duration(seconds: 1));
      final calls = platform.controller.scripts.length;
      await tester.pump(const Duration(minutes: 2));
      expect(platform.controller.scripts, hasLength(calls));
    }, variant: iOS);

    testWidgets('is left alone after reset', (tester) async {
      await weloop.start();
      await weloop.triggerSurvey('order');
      await weloop.reset();
      final calls = platform.controller.received;
      await tester.pump(const Duration(minutes: 2));
      expect(platform.controller.received, calls);
    }, variant: iOS);

    testWidgets('reports nothing once it is gone', (tester) async {
      await weloop.start();
      platform.controller.scriptError = StateError('The WebView is gone');
      await tester.pump(const Duration(minutes: 2));
      expect(tester.takeException(), isNull);
      expect(errors, isEmpty);
    }, variant: iOS);

    testWidgets('needs no call on Android, where it does not sleep', (
      tester,
    ) async {
      await weloop.start();
      await weloop.triggerSurvey('order');
      final calls = platform.controller.scripts.length;
      await tester.pump(const Duration(minutes: 2));
      expect(platform.controller.scripts, hasLength(calls));
    });
  });
}
