import 'package:clevertap_plugin/clevertap_plugin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Some public methods only work on Flutter Web. On Android and iOS they must do
/// nothing, and must not call the native side, which has no handler for them.
/// These tests run on the Dart VM (not web), so they verify that guard: no native
/// call is made, and a value-returning method returns null even if a native
/// answer were available.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('clevertap_plugin/dart_to_native');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final List<MethodCall> calls = [];

  setUp(() {
    calls.clear();
    // A non-null answer, so a method that wrongly reached native would return it.
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return 'SHOULD-NOT-BE-RETURNED';
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  group('web-only methods do nothing on mobile', () {
    test('init does not call native', () async {
      await CleverTapPlugin.init(
          'ACCOUNT', 'eu1', 'domain.example', 'TOKEN', {'k': 'v'});
      expect(calls, isEmpty);
    });

    test('setUseIP does not call native', () async {
      await CleverTapPlugin.setUseIP(true);
      expect(calls, isEmpty);
    });

    test('enableWebPush does not call native', () async {
      await CleverTapPlugin.enableWebPush({'serviceWorkerPath': '/sw.js'});
      expect(calls, isEmpty);
    });

    test('renderNotificationViewed does not call native', () async {
      await CleverTapPlugin.renderNotificationViewed({'msgId': '1'});
      expect(calls, isEmpty);
    });

    test('renderNotificationClicked does not call native', () async {
      await CleverTapPlugin.renderNotificationClicked({'msgId': '1'});
      expect(calls, isEmpty);
    });

    test('toggleInbox does not call native', () async {
      await CleverTapPlugin.toggleInbox({'x': 1});
      expect(calls, isEmpty);
    });

    test('markReadAllInboxMessage does not call native', () async {
      await CleverTapPlugin.markReadAllInboxMessage();
      expect(calls, isEmpty);
    });

    test('enableLocalStorageEncryption does not call native', () async {
      await CleverTapPlugin.enableLocalStorageEncryption(true);
      expect(calls, isEmpty);
    });
  });

  group('web-only getters return null on mobile', () {
    test('getAccountID returns null without calling native', () async {
      expect(await CleverTapPlugin.getAccountID(), isNull);
      expect(calls, isEmpty);
    });

    test('getSDKVersion returns null without calling native', () async {
      expect(await CleverTapPlugin.getSDKVersion(), isNull);
      expect(calls, isEmpty);
    });

    test('isLocalStorageEncryptionEnabled returns null without calling native',
        () async {
      expect(await CleverTapPlugin.isLocalStorageEncryptionEnabled(), isNull);
      expect(calls, isEmpty);
    });

    test('getAllQualifiedCampaignDetails returns null without calling native',
        () async {
      expect(await CleverTapPlugin.getAllQualifiedCampaignDetails(), isNull);
      expect(calls, isEmpty);
    });
  });

  group('killed-state notification click handler', () {
    test('on iOS the handler is not registered with native', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      CleverTapPlugin.onKilledStateNotificationClicked((_) async {});
      // The registration is asynchronous; let any pending work finish.
      await pumpEventQueue();
      expect(calls, isEmpty);
    });

    test('on Android the handler is registered with native', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      // This call reads a map back, so answer with one.
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call);
        return <String, dynamic>{};
      });
      CleverTapPlugin.onKilledStateNotificationClicked(_killedStateHandler);
      await pumpEventQueue();
      expect(
        calls.map((c) => c.method),
        ['registerKilledStateNotificationClickedHandler'],
      );
    });
  });
}

// PluginUtilities.getCallbackHandle needs a top-level function, not a closure.
Future<void> _killedStateHandler(Map<String, dynamic> _) async {}
