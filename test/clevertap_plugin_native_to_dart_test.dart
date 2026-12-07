import 'dart:async';

import 'package:clevertap_plugin/clevertap_plugin.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the native -> Dart direction: the events the Android and iOS
/// plugins send to Dart on `clevertap_plugin/native_to_dart`.
///
/// Every event here goes through the real [StandardMethodCodec], exactly as it
/// does in an app. That matters: after decoding, a map is a
/// `Map<Object?, Object?>`, not a `Map<String, dynamic>`, and the plugin has to
/// cast it before it calls the app's handler.
///
/// The payloads copy what the native plugins really send
/// (`CleverTapListenerProxy.kt` on Android, `CleverTapPlugin.m` on iOS), and
/// [fromNative] wraps each one in the envelope that native wraps every event in:
/// `{__ctEnvelope: true, accountId, isDefault, payload}`. [fromNativeBare] sends
/// a payload with no envelope, the fallback for a sender that does not wrap.
/// Native code and the native SDKs are not run.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const codec = StandardMethodCodec();
  const nativeToDart = 'clevertap_plugin/native_to_dart';
  const dartToNative = MethodChannel('clevertap_plugin/dart_to_native');

  /// Delivers [method] with [arguments] exactly as given, with no envelope, and
  /// returns what the plugin sends back. Throws a [PlatformException] if the
  /// plugin's handler threw, because the engine reports that to native as an
  /// error.
  Future<dynamic> fromNativeBare(String method, [dynamic arguments]) async {
    final message = codec.encodeMethodCall(MethodCall(method, arguments));
    final reply = Completer<ByteData?>();
    binding.defaultBinaryMessenger.handlePlatformMessage(
      nativeToDart,
      message,
      reply.complete,
    );
    final bytes = await reply.future;
    return bytes == null ? null : codec.decodeEnvelope(bytes);
  }

  /// Delivers [method] the way the native side does: the payload inside the
  /// envelope, for the default account.
  Future<dynamic> fromNative(
    String method, [
    dynamic payload,
    String accountId = 'ACC',
    bool isDefault = true,
  ]) =>
      fromNativeBare(method, {
        '__ctEnvelope': true,
        'accountId': accountId,
        'isDefault': isDefault,
        'payload': payload,
      });

  /// One entry per handler call: which handler, and what it was given.
  final calls = <_Call>[];
  dynamic Function(MethodCall call)? dartToNativeResponder;

  /// Every call the plugin sent to native, in order.
  final nativeCalls = <MethodCall>[];

  void clearVariableHandlers() {
    CleverTapPlugin.cleverTapOnVariablesChangedHandlers.clear();
    CleverTapPlugin.cleverTapOnOneTimeVariablesChangedHandlers.clear();
    CleverTapPlugin.cleverTapOnValueChangedHandlers.clear();
    CleverTapPlugin.cleverTapOnVariablesChangedAndNoDownloadsPendingHandlers
        .clear();
    CleverTapPlugin.cleverTapOnceVariablesChangedAndNoDownloadsPendingHandlers
        .clear();
    CleverTapPlugin.cleverTapOnFileValueChangedHandlers.clear();
  }

  setUp(() {
    calls.clear();
    nativeCalls.clear();
    dartToNativeResponder = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      dartToNative,
      (MethodCall call) async {
        nativeCalls.add(call);
        return dartToNativeResponder?.call(call);
      },
    );
    clearVariableHandlers();

    // Register one handler for every event. Each handler records its own name,
    // so a test can check that an event reached exactly the right handler.
    final plugin = CleverTapPlugin();
    plugin.setCleverTapInAppNotificationDismissedHandler(
      (m) => calls.add(_Call('inAppDismissed', [m])),
    );
    plugin.setCleverTapInAppNotificationShowHandler(
      (m) => calls.add(_Call('inAppShow', [m])),
    );
    plugin.setCleverTapInAppNotificationButtonClickedHandler(
      (m) => calls.add(_Call('inAppButtonClick', [m])),
    );
    plugin.setCleverTapProfileDidInitializeHandler(
      () => calls.add(_Call('profileDidInitialize', [])),
    );
    plugin.setCleverTapProfileSyncHandler(
      (m) => calls.add(_Call('profileSync', [m])),
    );
    plugin.setCleverTapInboxDidInitializeHandler(
      () => calls.add(_Call('inboxDidInitialize', [])),
    );
    plugin.setCleverTapInboxMessagesDidUpdateHandler(
      () => calls.add(_Call('inboxMessagesDidUpdate', [])),
    );
    plugin.setCleverTapInboxNotificationButtonClickedHandler(
      (m) => calls.add(_Call('inboxButtonClick', [m])),
    );
    plugin.setCleverTapInboxNotificationMessageClickedHandler(
      (message, index, buttonIndex) =>
          calls.add(_Call('inboxMessageClick', [message, index, buttonIndex])),
    );
    plugin.setCleverTapDisplayUnitsLoadedHandler(
      (units) => calls.add(_Call('displayUnitsLoaded', [units])),
    );
    plugin.setCleverTapFeatureFlagUpdatedHandler(
      () => calls.add(_Call('featureFlagsUpdated', [])),
    );
    plugin.setCleverTapProductConfigInitializedHandler(
      () => calls.add(_Call('productConfigInitialized', [])),
    );
    plugin.setCleverTapProductConfigFetchedHandler(
      () => calls.add(_Call('productConfigFetched', [])),
    );
    plugin.setCleverTapProductConfigActivatedHandler(
      () => calls.add(_Call('productConfigActivated', [])),
    );
    plugin.setCleverTapPushAmpPayloadReceivedHandler(
      (m) => calls.add(_Call('pushAmpPayload', [m])),
    );
    plugin.setCleverTapPushClickedPayloadReceivedHandler(
      (m) => calls.add(_Call('pushClickedPayload', [m])),
    );
    plugin.setCleverTapPushPermissionResponseReceivedHandler(
      (accepted) => calls.add(_Call('pushPermissionResponse', [accepted])),
    );
    plugin.setCleverTapCustomTemplatePresentHandler(
      (name) => calls.add(_Call('customTemplatePresent', [name])),
    );
    plugin.setCleverTapCustomFunctionPresentHandler(
      (name) => calls.add(_Call('customFunctionPresent', [name])),
    );
    plugin.setCleverTapCustomTemplateCloseHandler(
      (name) => calls.add(_Call('customTemplateClose', [name])),
    );
  });

  tearDown(() {
    clearVariableHandlers();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(dartToNative, null);
  });

  List<String> handlersCalled() => calls.map((c) => c.handler).toList();

  group('events that carry a map reach the right handler, cast for Dart', () {
    final cases = <_MapEvent>[
      _MapEvent(
        'Android in-app shown: the in-app JSON as a map',
        'inAppNotificationShow',
        'inAppShow',
        {
          'wzrk_id': '1700000000_20261126',
          'type': 'interstitial',
          'ti': 1700000000,
          'kv': {'campaign': 'sale', 'discount': 20},
        },
      ),
      _MapEvent(
        'Android in-app dismissed: extras can be null',
        'inAppNotificationDismissed',
        'inAppDismissed',
        {
          'extras': {'wzrk_id': '1700000000_20261126'},
          'actionExtras': null,
        },
      ),
      _MapEvent(
        'iOS in-app dismissed: empty maps instead of null',
        'inAppNotificationDismissed',
        'inAppDismissed',
        {'extras': <String, dynamic>{}, 'actionExtras': <String, dynamic>{}},
      ),
      _MapEvent(
        'in-app button click',
        'onInAppButtonClick',
        'inAppButtonClick',
        {'key1': 'value1', 'key2': 'value2'},
      ),
      _MapEvent(
        'inbox button click',
        'onInboxButtonClick',
        'inboxButtonClick',
        {'url': 'https://example.com', 'type': 'url'},
      ),
      _MapEvent(
        'push amplification payload',
        'pushAmpPayloadReceived',
        'pushAmpPayload',
        {'wzrk_pn': 'true', 'wzrk_id': '1700000000_20261126', 'nm': 'Hello'},
      ),
      _MapEvent(
        'push clicked payload with mixed value types',
        'pushClickedPayloadReceived',
        'pushClickedPayload',
        {
          'wzrk_pn': 'true',
          'wzrk_c2a': 'open',
          'count': 3,
          'amount': 9.5,
          'vip': true,
        },
      ),
      _MapEvent(
        'profile updated: old and new value of each changed property',
        'profileDataUpdated',
        'profileSync',
        {
          'Name': {'oldValue': 'Asha', 'newValue': 'Asha K'},
          'Age': {'oldValue': 29, 'newValue': 30},
        },
      ),
      _MapEvent(
        'Android profile updated: the updates map, profile and events',
        'profileDataUpdated',
        'profileSync',
        {
          'profile': {
            'Name': {'oldValue': 'Asha', 'newValue': 'Asha K'},
          },
          'events': {
            'Added to cart': {'count': 2},
          },
        },
      ),
      _MapEvent(
        'iOS profile updated: the same updates map under "updates"',
        'profileDataUpdated',
        'profileSync',
        {
          'updates': {
            'profile': {
              'Name': {'oldValue': 'Asha', 'newValue': 'Asha K'},
            },
            'events': {
              'Added to cart': {'count': 2},
            },
          },
        },
      ),
      _MapEvent(
        'profile updated: an empty map',
        'profileDataUpdated',
        'profileSync',
        <String, dynamic>{},
      ),
    ];

    for (final c in cases) {
      test(c.description, () async {
        await fromNative(c.event, c.payload);

        expect(
          handlersCalled(),
          [c.handler],
          reason: '${c.event} must reach only the ${c.handler} handler',
        );
        final received = calls.single.args.single;
        expect(
          received,
          isA<Map<String, dynamic>>(),
          reason: 'the app handler is typed Map<String, dynamic>',
        );
        expect(received, c.payload);
      });
    }
  });

  group('profile', () {
    test(
      'profileDidInitialize fires the handler for Android and iOS payloads',
      () async {
        // Android sends the CleverTap ID as a string, iOS sends a map.
        await fromNative('profileDidInitialize', '__g1a2b3c');
        await fromNative('profileDidInitialize', {'CleverTapID': '__g1a2b3c'});

        expect(handlersCalled(), [
          'profileDidInitialize',
          'profileDidInitialize',
        ]);
      },
    );
  });

  group('events with no payload fire exactly their own handler', () {
    const events = <String, String>{
      'inboxDidInitialize': 'inboxDidInitialize',
      'inboxMessagesDidUpdate': 'inboxMessagesDidUpdate',
      'featureFlagsUpdated': 'featureFlagsUpdated',
      'productConfigInitialized': 'productConfigInitialized',
      'productConfigFetched': 'productConfigFetched',
      'productConfigActivated': 'productConfigActivated',
    };

    events.forEach((event, handler) {
      test(event, () async {
        // Android emits these with null params.
        await fromNative(event);

        expect(handlersCalled(), [handler]);
      });
    });
  });

  group('inbox message click', () {
    test('passes the message, content page index and button index', () async {
      // Shape from CleverTapListenerProxy.onInboxItemClicked (Android) and
      // inboxMessageTappedAtIndex (iOS).
      final message = {
        'id': '1700000000_1',
        'isRead': false,
        'msg': {
          'content': [
            {
              'title': {'text': 'Hi'},
            },
          ],
        },
      };

      await fromNative('onInboxMessageClick', {
        'data': message,
        'contentPageIndex': 0,
        'buttonIndex': 2,
      });

      expect(handlersCalled(), ['inboxMessageClick']);
      final args = calls.single.args;
      expect(args[0], isA<Map<String, dynamic>>());
      expect(args[0], message);
      expect(args[1], 0, reason: 'contentPageIndex');
      expect(args[2], 2, reason: 'buttonIndex');
    });

    test('nested maps inside the message can be read and keep their values',
        () async {
      // Only the top-level map is cast to Map<String, dynamic>. The maps inside
      // it stay Map<Object?, Object?> after the codec, so an app must not cast
      // message['msg'] as Map<String, dynamic>; read it as a plain Map instead.
      await fromNative('onInboxMessageClick', {
        'data': {
          'id': 'm1',
          'msg': {
            'content': [
              {
                'title': {'text': 'Hi'},
              },
            ],
          },
        },
        'contentPageIndex': 0,
        'buttonIndex': 1,
      });

      final message = calls.single.args[0] as Map<String, dynamic>;
      final msg = message['msg'] as Map;
      final content = msg['content'] as List;
      expect(((content.single as Map)['title'] as Map)['text'], 'Hi');
    });

    test('keeps -1 as the index for a click on the message itself', () async {
      await fromNative('onInboxMessageClick', {
        'data': <String, dynamic>{'id': 'm1'},
        'contentPageIndex': 0,
        'buttonIndex': -1,
      });

      expect(calls.single.args[2], -1);
    });
  });

  group('display units', () {
    test('passes the list of units', () async {
      final units = [
        {'wzrk_id': 'u1', 'type': 'simple'},
        {'wzrk_id': 'u2', 'type': 'carousel'},
      ];

      await fromNative('onDisplayUnitsLoaded', units);

      expect(handlersCalled(), ['displayUnitsLoaded']);
      expect(calls.single.args.single, units);
    });

    test('passes an empty list when there are no units (what Android sends)',
        () async {
      await fromNative('onDisplayUnitsLoaded', <dynamic>[]);

      expect(handlersCalled(), ['displayUnitsLoaded']);
      final units = calls.single.args.single;
      expect(units, isA<List>());
      expect(units, isEmpty);
    });

    test('passes null through when no units are available', () async {
      // The handler type is List<dynamic>?, so null is a valid payload.
      await fromNative('onDisplayUnitsLoaded');

      expect(handlersCalled(), ['displayUnitsLoaded']);
      expect(calls.single.args.single, isNull);
    });
  });

  group('push permission', () {
    test('passes true and false to the handler as bool', () async {
      await fromNative('pushPermissionResponseReceived', true);
      await fromNative('pushPermissionResponseReceived', false);

      expect(handlersCalled(), [
        'pushPermissionResponse',
        'pushPermissionResponse',
      ]);
      expect(calls.map((c) => c.args.single).toList(), [true, false]);
    });
  });

  group('custom templates', () {
    const events = <String, String>{
      'customTemplatePresent': 'customTemplatePresent',
      'customFunctionPresent': 'customFunctionPresent',
      'customTemplateClose': 'customTemplateClose',
    };

    events.forEach((event, handler) {
      test('$event passes the template name to its own handler', () async {
        await fromNative(event, 'my-template');

        expect(handlersCalled(), [handler]);
        expect(calls.single.args.single, 'my-template');
      });
    });
  });

  group('variables', () {
    // Types that matter: a double, a number above 2^31 (arrives on the Dart
    // side as a 64-bit int), a bool, a string and a nested structure.
    final variables = {
      'price': 9.99,
      'limit': 5000000000,
      'enabled': true,
      'title': 'Sale',
      'theme': {
        'colors': ['red', 'blue'],
      },
    };

    void registerAll() {
      CleverTapPlugin.onVariablesChanged(
        (v) => calls.add(_Call('onVariablesChanged', [v])),
      );
      CleverTapPlugin.onOneTimeVariablesChanged(
        (v) => calls.add(_Call('onOneTimeVariablesChanged', [v])),
      );
      CleverTapPlugin.onValueChanged(
        'price',
        (v) => calls.add(_Call('onValueChanged', [v])),
      );
      CleverTapPlugin.onVariablesChangedAndNoDownloadsPending(
        (v) => calls.add(_Call('onVariablesChangedAndNoDownloadsPending', [v])),
      );
      CleverTapPlugin.onceVariablesChangedAndNoDownloadsPending(
        (v) =>
            calls.add(_Call('onceVariablesChangedAndNoDownloadsPending', [v])),
      );
      CleverTapPlugin.onFileValueChanged(
        'banner',
        (v) => calls.add(_Call('onFileValueChanged', [v])),
      );
    }

    const events = <String>[
      'onVariablesChanged',
      'onOneTimeVariablesChanged',
      'onValueChanged',
      'onVariablesChangedAndNoDownloadsPending',
      'onceVariablesChangedAndNoDownloadsPending',
      'onFileValueChanged',
    ];

    /// The callbackId the plugin gave native when the handler for [method] was
    /// registered. Native sends it back with every event of that registration.
    /// [index] picks one of several registrations of the same method.
    String callbackIdOf(String method, {int index = 0}) {
      final ids = nativeCalls
          .where((c) => c.method == method)
          .map((c) => (c.arguments as Map)['callbackId'] as String)
          .toList();
      expect(ids.length, greaterThan(index),
          reason: 'the plugin did not register $method with native');
      return ids[index];
    }

    /// The payload native sends for a variables event: the registration's
    /// callbackId and the variable values.
    Map<String, dynamic> payloadFor(String callbackId) =>
        {'__ctCallbackId': callbackId, 'values': variables};

    for (final event in events) {
      test('$event reaches only its own handler with values intact', () async {
        registerAll();

        await fromNative(event, payloadFor(callbackIdOf(event)));

        expect(handlersCalled(), [event]);
        final received = calls.single.args.single;
        expect(received, isA<Map<String, dynamic>>());
        expect(received, variables);
        expect(
          received['limit'],
          5000000000,
          reason: 'a number above 2^31 must not be truncated',
        );
      });
    }

    test('each registration runs only its own handler', () async {
      // Every registration gets its own native callback and callbackId. An
      // event for one registration must not run the other handler.
      CleverTapPlugin.onVariablesChanged((v) => calls.add(_Call('first', [v])));
      CleverTapPlugin.onVariablesChanged(
        (v) => calls.add(_Call('second', [v])),
      );
      final first = callbackIdOf('onVariablesChanged');
      final second = callbackIdOf('onVariablesChanged', index: 1);
      expect(first, isNot(second));

      await fromNative('onVariablesChanged', payloadFor(first));
      expect(handlersCalled(), ['first']);

      await fromNative('onVariablesChanged', payloadFor(second));
      expect(handlersCalled(), ['first', 'second']);
    });

    test('a once handler runs only once', () async {
      CleverTapPlugin.onceVariablesChangedAndNoDownloadsPending(
        (v) => calls.add(_Call('once', [v])),
      );
      final id = callbackIdOf('onceVariablesChangedAndNoDownloadsPending');

      await fromNative(
        'onceVariablesChangedAndNoDownloadsPending',
        payloadFor(id),
      );
      await fromNative(
        'onceVariablesChangedAndNoDownloadsPending',
        payloadFor(id),
      );

      expect(handlersCalled(), ['once']);
    });

    test(
      'an event arriving before any listener is registered is ignored',
      () async {
        // Native can emit before the app registers a listener.
        await fromNative('onVariablesChanged', payloadFor('unknown-id'));

        expect(calls, isEmpty);
      },
    );

    test(
      'an unknown callbackId never reaches a live handler',
      () async {
        // The callbackId of an old session (for example after a hot restart), or
        // of another Flutter engine, while a handler IS registered. The event
        // must be dropped, not handed to the registered handler.
        CleverTapPlugin.onVariablesChanged(
          (v) => calls.add(_Call('live', [v])),
        );
        final live = callbackIdOf('onVariablesChanged');

        await fromNative('onVariablesChanged', payloadFor('unknown-id'));
        expect(calls, isEmpty, reason: 'an unknown id must not reach a handler');

        // Control: the same registration still gets an event with its own id.
        await fromNative('onVariablesChanged', payloadFor(live));
        expect(handlersCalled(), ['live']);
      },
    );

    test(
      'an event with no callbackId never reaches a live handler',
      () async {
        CleverTapPlugin.onVariablesChanged(
          (v) => calls.add(_Call('live', [v])),
        );

        await fromNative('onVariablesChanged', {'values': variables});

        expect(calls, isEmpty);
      },
    );
  });

  group('envelope', () {
    test('an event with no envelope is treated as the default account', () async {
      await fromNativeBare('pushClickedPayloadReceived', {'wzrk_pn': 'true'});

      expect(handlersCalled(), ['pushClickedPayload']);
      expect(calls.single.args.single, {'wzrk_pn': 'true'});
    });

    test('the handler gets the payload inside the envelope, not the envelope',
        () async {
      await fromNative('pushClickedPayloadReceived', {'wzrk_pn': 'true'});

      expect(calls.single.args.single, {'wzrk_pn': 'true'});
      expect(
        calls.single.args.single,
        isNot(contains('__ctEnvelope')),
        reason: 'the envelope must be opened before the app handler runs',
      );
    });

    test('an event for another account does not reach the static handlers',
        () async {
      await fromNative(
        'pushClickedPayloadReceived',
        {'wzrk_pn': 'true'},
        'OTHER',
        false,
      );

      expect(calls, isEmpty);
    });
  });

  group('robustness', () {
    test(
      'an event name this plugin version does not know is ignored',
      () async {
        // A newer native plugin can emit an event an older Dart side lacks.
        final result = await fromNative('someFutureEvent', {'a': 1});

        expect(result, isNull);
        expect(calls, isEmpty);
      },
    );
  });

  group('getAppLaunchNotification', () {
    test('app launched from a notification: flag and payload', () async {
      final asked = <String>[];
      dartToNativeResponder = (call) {
        asked.add(call.method);
        return {
          'notificationLaunchedApp': true,
          'notificationPayload': {'wzrk_pn': 'true', 'wzrk_id': '17_1'},
        };
      };

      final result = await CleverTapPlugin.getAppLaunchNotification();

      expect(asked, ['getAppLaunchNotification']);

      expect(result.didNotificationLaunchApp, isTrue);
      expect(result.payload, isA<Map<String, dynamic>>());
      expect(result.payload, {'wzrk_pn': 'true', 'wzrk_id': '17_1'});
    });

    test('app not launched from a notification: no payload', () async {
      final asked = <String>[];
      dartToNativeResponder = (call) {
        asked.add(call.method);
        return {'notificationLaunchedApp': false};
      };

      final result = await CleverTapPlugin.getAppLaunchNotification();

      expect(asked, ['getAppLaunchNotification']);

      expect(result.didNotificationLaunchApp, isFalse);
      expect(result.payload, isNull);
    });
  });
}

class _Call {
  _Call(this.handler, this.args);

  final String handler;
  final List<dynamic> args;
}

class _MapEvent {
  _MapEvent(this.description, this.event, this.handler, this.payload);

  final String description;
  final String event;
  final String handler;
  final Map<String, dynamic> payload;
}
