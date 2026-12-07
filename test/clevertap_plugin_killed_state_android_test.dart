import 'package:clevertap_plugin/clevertap_plugin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// On Android the killed-state click handler is registered with native once.
/// Android reads two keys, `pluginCallbackHandle` and `userCallbackHandle`
/// (`Constants.java`). If Dart renamed one, Android would get null, save nothing,
/// and clicks on a notification while the app is killed would be lost.
///
/// The iOS case is in its own file because of the plugin's static
/// "already registered" flag (see clevertap_plugin_killed_state_ios_test.dart).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('clevertap_plugin/dart_to_native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final List<MethodCall> calls = [];

  setUp(() {
    calls.clear();
    // This call reads a map back, so answer with one.
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return <String, dynamic>{};
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  // One test on purpose: the second registration only does nothing because the
  // first one already happened, so the two steps depend on their order.
  test('on Android the handler is registered with native once', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    CleverTapPlugin.onKilledStateNotificationClicked(_killedStateHandler);
    await pumpEventQueue();

    expect(calls.map((c) => c.method), [
      'registerKilledStateNotificationClickedHandler',
    ]);
    final arguments = calls.single.arguments as Map;
    expect(arguments.keys.toSet(), {
      'pluginCallbackHandle',
      'userCallbackHandle',
    });
    expect(arguments['pluginCallbackHandle'], isA<int>());
    expect(arguments['userCallbackHandle'], isA<int>());
    expect(
      arguments['pluginCallbackHandle'],
      isNot(arguments['userCallbackHandle']),
      reason:
          'the plugin dispatcher and the app handler are different functions',
    );

    // A second handler is not registered again.
    CleverTapPlugin.onKilledStateNotificationClicked(_killedStateHandler);
    await pumpEventQueue();
    expect(calls, hasLength(1));
  });
}

// PluginUtilities.getCallbackHandle needs a top-level function, not a closure.
Future<void> _killedStateHandler(Map<String, dynamic> _) async {}
