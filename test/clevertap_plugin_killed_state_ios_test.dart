import 'package:clevertap_plugin/clevertap_plugin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The killed-state click handler is Android-only. On iOS it must not call native.
///
/// This case has its own file on purpose. The plugin keeps a static "already
/// registered" flag that is never reset, so if the Android case ran first in the
/// same file, this test would pass because of the flag and not because of the
/// iOS guard. Every test file runs in its own isolate, so here the flag starts
/// fresh and only the guard can keep native from being called.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('clevertap_plugin/dart_to_native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final List<MethodCall> calls = [];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return <String, dynamic>{};
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('on iOS the handler is not registered with native', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    CleverTapPlugin.onKilledStateNotificationClicked(_killedStateHandler);
    CleverTapPlugin.onKilledStateNotificationClicked(_killedStateHandler);
    // The registration is asynchronous; let any pending work finish.
    await pumpEventQueue();

    expect(calls, isEmpty);
  });
}

// PluginUtilities.getCallbackHandle needs a top-level function, not a closure.
Future<void> _killedStateHandler(Map<String, dynamic> _) async {}
