import 'dart:convert';

import 'package:clevertap_plugin/clevertap_plugin.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Verifies the Dart -> native contract for the push registration, notification
/// rendering and notification channel methods: the exact native method name and
/// argument map sent over the channel. Native code is not exercised; the channel
/// is mocked.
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
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// Asserts exactly one call was made with the given method and arguments.
  void expectCall(String method, dynamic arguments) {
    expect(calls, hasLength(1), reason: 'expected exactly one native call');
    expect(calls.single.method, method);
    expect(calls.single.arguments, arguments);
  }

  group('notification channels', () {
    test('createNotificationChannel sends all five fields', () async {
      await CleverTapPlugin.createNotificationChannel(
          'ch1', 'Offers', 'Offer alerts', 3, true);
      expectCall('createNotificationChannel', {
        'channelId': 'ch1',
        'channelName': 'Offers',
        'channelDescription': 'Offer alerts',
        'importance': 3,
        'showBadge': true,
      });
    });

    test('createNotificationChannel keeps showBadge false (not defaulted)',
        () async {
      await CleverTapPlugin.createNotificationChannel(
          'ch1', 'Offers', 'Offer alerts', 1, false);
      expect(calls.single.arguments['showBadge'], false);
      expect(calls.single.arguments['importance'], 1);
    });

    test('createNotificationChannelWithSound adds the sound file name',
        () async {
      await CleverTapPlugin.createNotificationChannelWithSound(
          'ch2', 'Alerts', 'Loud alerts', 4, true, 'ding.mp3');
      expectCall('createNotificationChannelWithSound', {
        'channelId': 'ch2',
        'channelName': 'Alerts',
        'channelDescription': 'Loud alerts',
        'importance': 4,
        'showBadge': true,
        'sound': 'ding.mp3',
      });
    });

    test('createNotificationChannelWithGroupId adds the group id', () async {
      await CleverTapPlugin.createNotificationChannelWithGroupId(
          'ch3', 'News', 'News updates', 2, 'group1', false);
      expectCall('createNotificationChannelWithGroupId', {
        'channelId': 'ch3',
        'channelName': 'News',
        'channelDescription': 'News updates',
        'importance': 2,
        'groupId': 'group1',
        'showBadge': false,
      });
    });

    test('createNotificationChannelGroup sends group id and name', () async {
      await CleverTapPlugin.createNotificationChannelGroup(
          'group1', 'Marketing');
      expectCall('createNotificationChannelGroup',
          {'groupId': 'group1', 'groupName': 'Marketing'});
    });

    test('deleteNotificationChannel sends only the channel id', () async {
      await CleverTapPlugin.deleteNotificationChannel('ch1');
      expectCall('deleteNotificationChannel', {'channelId': 'ch1'});
    });

    test('deleteNotificationChannelGroup sends only the group id', () async {
      await CleverTapPlugin.deleteNotificationChannelGroup('group1');
      expectCall('deleteNotificationChannelGroup', {'groupId': 'group1'});
    });
  });

  group('push registration and rendering', () {
    test('registerForPush sends no arguments', () async {
      await CleverTapPlugin.registerForPush();
      expectCall('registerForPush', {});
    });

    // createNotification takes a JSON string; processPushNotification takes a Map.
    // Android reads "extras" of createNotification as a String and a Map throws a
    // ClassCastException there, so the push would never be shown.
    test('createNotification sends the JSON string under "extras"', () async {
      final payload =
          jsonEncode({'wzrk_pn': 'true', 'nm': 'Hello', 'nt': 'Title'});
      await CleverTapPlugin.createNotification(payload);
      expectCall('createNotification', {'extras': payload});
      expect(calls.single.arguments['extras'], isA<String>());
    });

    test('processPushNotification sends the Map under "extras"', () async {
      final payload = {'wzrk_pn': 'true', 'wzrk_pid': '42'};
      await CleverTapPlugin.processPushNotification(payload);
      expectCall('processPushNotification', {'extras': payload});
      expect(calls.single.arguments['extras'], isA<Map>());
    });

    test('createNotification and processPushNotification are different calls',
        () async {
      await CleverTapPlugin.createNotification(jsonEncode({'a': 1}));
      await CleverTapPlugin.processPushNotification({'a': 1});
      expect(calls.map((c) => c.method),
          ['createNotification', 'processPushNotification']);
    });
  });
}
