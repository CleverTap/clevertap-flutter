import 'package:clevertap_plugin/clevertap_plugin.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android has two separate handlers for creating a channel inside a group:
/// one without a sound and one with a sound. Each Dart method must call its own
/// handler, otherwise the sound is silently ignored.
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

  test(
      'createNotificationChannelWithGroupId calls its own handler without sound',
      () async {
    await CleverTapPlugin.createNotificationChannelWithGroupId(
        'ch1', 'Offers', 'Offer alerts', 3, 'group1', true);

    expect(calls, hasLength(1));
    expect(calls.single.method, 'createNotificationChannelWithGroupId');
    expect(calls.single.arguments, {
      'channelId': 'ch1',
      'channelName': 'Offers',
      'channelDescription': 'Offer alerts',
      'importance': 3,
      'groupId': 'group1',
      'showBadge': true,
    });
  });

  test(
      'createNotificationChannelWithGroupIdAndSound calls the AndSound handler '
      'with the sound', () async {
    await CleverTapPlugin.createNotificationChannelWithGroupIdAndSound(
        'ch1', 'Offers', 'Offer alerts', 3, 'group1', true, 'ding.mp3');

    expect(calls, hasLength(1));
    expect(calls.single.method, 'createNotificationChannelWithGroupIdAndSound');
    expect(calls.single.arguments, {
      'channelId': 'ch1',
      'channelName': 'Offers',
      'channelDescription': 'Offer alerts',
      'importance': 3,
      'groupId': 'group1',
      'showBadge': true,
      'sound': 'ding.mp3',
    });
  });

  test('the two group methods never use the same native method', () async {
    await CleverTapPlugin.createNotificationChannelWithGroupId(
        'ch1', 'Offers', 'Offer alerts', 3, 'group1', true);
    await CleverTapPlugin.createNotificationChannelWithGroupIdAndSound(
        'ch1', 'Offers', 'Offer alerts', 3, 'group1', true, 'ding.mp3');

    expect(calls.map((c) => c.method).toSet(), hasLength(2));
  });
}
