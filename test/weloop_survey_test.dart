import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart'
    show WebViewPlatform;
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
}
