import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:example/notification_button.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:clevertap_plugin/clevertap_plugin.dart';
import 'package:example/deeplink_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_styled_toast/flutter_styled_toast.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'custom_template.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

const Color ctBlue = Color(0xFF1565C0);
const Color ctBlueDark = Color(0xFF0B3C70);
const Color ctBlueTint = Color(0xFFDCE8F7);
const Color ctSurface = Color(0xFFF4F8FD);
const Color ctInk = Color(0xFF16222E);
// 5.10:1 on white, clearing the WCAG AA 4.5:1 minimum for normal text.
const Color ctInkMuted = Color(0xFF5E7083);

final ThemeData ctTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: ctBlue),
  scaffoldBackgroundColor: ctSurface,
  dividerColor: Colors.transparent,
  appBarTheme: const AppBarTheme(
    backgroundColor: ctBlueDark,
    foregroundColor: Colors.white,
    elevation: 0,
  ),
);

final int TEST_RUN_APP_DELAY = 0;
final int CLEVERTAP_LISTENER_ATTACH_DELAY = 0;
final bool testWithWorkManager = false;

@pragma('vm:entry-point')
void onKilledStateNotificationClickedHandler(Map<String, dynamic> map) async {
  print("onKilledStateNotificationClickedHandler called from headless task!");
  print("Notification Payload received: " + map.toString());
}

Future<void> _firebaseBackgroundMessageHandler(RemoteMessage message) async {
  // This is a dummy firebase integration to test usecases with background isolates
  await Firebase.initializeApp();
  print("_firebaseBackgroundMessageHandler Background");
  // CleverTapPlugin.createNotification(jsonEncode(message.data));
}

/// Handles foreground messages of FCM
void _firebaseForegroundMessageHandler(RemoteMessage remoteMessage) {
  print('_firebaseForegroundMessageHandler called');
  // CleverTapPlugin.createNotification(jsonEncode(remoteMessage.data));
}

void main() async {
  print("CleverTapPlugin main pre ensure");
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && !Platform.isIOS && testWithWorkManager) {
    await Firebase.initializeApp();
    FirebaseMessaging.onMessage.listen(_firebaseForegroundMessageHandler);
    FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundMessageHandler);
  }

  CleverTapPlugin.onKilledStateNotificationClicked(
      onKilledStateNotificationClickedHandler);

  print("CleverTapPlugin main pre runapp");

  Future.delayed(Duration(seconds: TEST_RUN_APP_DELAY), () {
    runApp(MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Home Page',
      theme: ctTheme,
      home: MyApp(),
    ));
    print("CleverTapPlugin main POSTTT runapp");
  });
}

class MyApp extends StatefulWidget {
  @override
  _MyAppState createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late CleverTapPlugin _clevertapPlugin;

  var inboxInitialized = false;
  var offLine = false;
  var firstMsgId = "";

  // Tracks the notification that launched the app from a killed state so the
  // push-click handler doesn't open a second (blank) DeepLink page for it.
  String? _launchNotificationId;

  var enableDeviceNetworkingInfo = false;

  void _handleKilledStateNotificationInteraction() async {
    try {
      CleverTapAppLaunchNotification appLaunchNotification =
          await CleverTapPlugin.getAppLaunchNotification();
      print(
          "_handleKilledStateNotificationInteraction => $appLaunchNotification");

      if (appLaunchNotification.didNotificationLaunchApp) {
        Map<String, dynamic> notificationPayload =
            appLaunchNotification.payload!;
        // Remember this notification so the push-click handler (which also fires
        // on a killed-state launch, but with a blank title/message on iOS) skips
        // opening a duplicate DeepLink page for the same notification.
        _launchNotificationId = notificationPayload["wzrk_id"]?.toString();
        handleDeeplink(notificationPayload);
      }
    } catch (e) {
      print("_handleKilledStateNotificationInteraction => ERROR: $e");
    }
  }

  @override
  void initState() {
    print("CleverTapPlugin initState");
    super.initState();
    initPlatformState();
    Future.delayed(Duration(seconds: CLEVERTAP_LISTENER_ATTACH_DELAY), () {
      activateCleverTapFlutterPluginHandlers();
    });
    CleverTapPlugin.setDebugLevel(3);
    if (kIsWeb) {
      CleverTapPlugin.init("CLEVERTAP_ACCOUNT_ID", "CLEVERTAP_REGION",
          "CLEVERTAP_TARGET_DOMAIN");
      CleverTapPlugin.setDebugLevel(3);
      CleverTapPlugin.addKVDataChangeListener((obj) {
        var kv = obj["kv"];
        print(kv);
      });
      return;
    }
    // Handle notification-launch on both Android and iOS (web already returned above).
    _handleKilledStateNotificationInteraction();
    CleverTapPlugin.createNotificationChannel(
        "fluttertest", "Flutter Test", "Flutter Test", 3, true);
    CleverTapPlugin.initializeInbox();
    CleverTapPlugin.registerForPush(); //only for iOS
    //var initialUrl = CleverTapPlugin.getInitialUrl();
  }

  @override
  void dispose() {
    super.dispose();
    // CleverTapPlugin.unregisterPushPermissionNotificationResponseListener();
  }

  // Platform messages are asynchronous, so we initialize in an async method.
  Future<void> initPlatformState() async {
    if (!mounted) return;
  }

  void activateCleverTapFlutterPluginHandlers() {
    print("activateCleverTapFlutterPluginHandlers()");
    _clevertapPlugin = new CleverTapPlugin();
    _clevertapPlugin
        .setCleverTapProfileDidInitializeHandler(profileDidInitialize);
    _clevertapPlugin.setCleverTapProfileSyncHandler(profileDidUpdate);
    _clevertapPlugin.setCleverTapInAppNotificationDismissedHandler(
        inAppNotificationDismissed);
    //before-show
    _clevertapPlugin
        .setCleverTapInAppNotificationShowHandler(inAppNotificationShow);
    _clevertapPlugin.setCleverTapInboxDidInitializeHandler(inboxDidInitialize);
    _clevertapPlugin
        .setCleverTapInboxMessagesDidUpdateHandler(inboxMessagesDidUpdate);
    _clevertapPlugin.setCleverTapInboxNotificationButtonClickedHandler(
        inboxNotificationButtonClicked);
    _clevertapPlugin.setCleverTapInboxNotificationMessageClickedHandler(
        inboxNotificationMessageClicked);
    _clevertapPlugin
        .setCleverTapDisplayUnitsLoadedHandler(onDisplayUnitsLoaded);

    _clevertapPlugin.setCleverTapPushPermissionResponseReceivedHandler(
        pushPermissionResponseReceived);
    _clevertapPlugin
        .setCleverTapPushAmpPayloadReceivedHandler(pushAmpPayloadReceived);
    //CLEVERTAP_ON_VARIABLES_CHA
    //CLEVERTAP_ON_ONE_TIME_VARI
    //CLEVERTAP_ON_VALUE_CHANGED
    _clevertapPlugin
        .setCleverTapCustomTemplatePresentHandler(presentCustomTemplate);
    _clevertapPlugin
        .setCleverTapCustomTemplateCloseHandler(closeCustomTemplate);
    _clevertapPlugin
        .setCleverTapCustomFunctionPresentHandler(presentCustomFunction);

    _clevertapPlugin.setCleverTapPushClickedPayloadReceivedHandler(
        pushClickedPayloadReceived);
    _clevertapPlugin.setCleverTapInAppNotificationButtonClickedHandler(
        inAppNotificationButtonClicked);
  }

  void presentCustomTemplate(String templateName) async {
    print("presentCustomTemplate dart called for + $templateName");

    var data = await printArgsAsString(templateName);

    showDialog(
      context: navigatorKey.currentContext!,
      builder: (BuildContext context) {
        return CustomTemplateDialog(
          templateName: templateName,
          data: data,
          handleClose: closeCustomTemplate,
          handlePresented: handlePresented,
          handleAction: handleAction,
          handleFile: handleFile,
          printArgument: printArgument,
        );
      },
    );
  }

  void closeCustomTemplate(String templateName) {
    print("closeCustomTemplate dart called for $templateName");
    CleverTapPlugin.customTemplateSetDismissed(templateName);
    print(templateName);
  }

  void presentCustomFunction(String templateName) {
    print("presentCustomFunction dart called for $templateName");
    CleverTapPlugin.customTemplateSetPresented(templateName);
    print(templateName);
  }

  // Start utility for custom code templates

  Future<String> printArgsAsString(String templateName) async {
    StringBuffer buffer = StringBuffer();
    buffer.write('string = ');
    buffer.write(await CleverTapPlugin.customTemplateGetStringArg(
        templateName, "string"));
    buffer.write('\n');
    buffer.write('bool  =');
    buffer.write(await CleverTapPlugin.customTemplateGetBooleanArg(
        templateName, "bool"));
    buffer.write('\n');
    buffer.write('map.int  =');
    buffer.write(await CleverTapPlugin.customTemplateGetNumberArg(
        templateName, "map.int"));
    buffer.write('\n');
    buffer.write('map.string  =');
    buffer.write(await CleverTapPlugin.customTemplateGetStringArg(
        templateName, "map.string"));
    buffer.write('\n');
    buffer.write('file  =');
    buffer.write(
        await CleverTapPlugin.customTemplateGetFileArg(templateName, "file"));
    buffer.write('\n');
    return buffer.toString();
  }

  void handlePresented(String templateName) {
    CleverTapPlugin.customTemplateSetPresented(templateName);
  }

  void handleAction(String templateName, String argumentName) {
    CleverTapPlugin.customTemplateRunAction(templateName, "action");
  }

  void handleFile(String templateName, String argumentName) async {
    var filePath =
        await CleverTapPlugin.customTemplateGetFileArg(templateName, "file");
    showToast(filePath);
  }

  void printArgument(String templateName, String argumentName) {
    printArgsAsString(templateName);
  }

  // End utility for custom code templates

  void inAppNotificationDismissed(Map<String, dynamic> map) {
    this.setState(() {
      print("inAppNotificationDismissed called");
      // Uncomment to print payload.
      // printInAppNotificationDismissedPayload(map);
    });
  }

  void printInAppNotificationDismissedPayload(Map<String, dynamic>? map) {
    if (map != null) {
      var extras = map['extras'];
      var actionExtras = map['actionExtras'];
      print("InApp -> dismissed with extras map: ${extras.toString()}");
      print(
          "InApp -> dismissed with actionExtras map: ${actionExtras.toString()}");
      actionExtras.forEach((key, value) {
        print("Value for key: ${key.toString()} is: ${value.toString()}");
      });
    }
  }

  void inAppNotificationShow(Map<String, dynamic> map) {
    this.setState(() {
      print("inAppNotificationShow called = ${map.toString()}");
    });
  }

  void inAppNotificationButtonClicked(Map<String, dynamic>? map) {
    this.setState(() {
      print("inAppNotificationButtonClicked called = ${map.toString()}");
      // Uncomment to print payload.
      // printInAppButtonClickedPayload(map);
    });
  }

  void printInAppButtonClickedPayload(Map<String, dynamic>? map) {
    if (map != null) {
      print("InApp -> button clicked with map: ${map.toString()}");
      map.forEach((key, value) {
        print("Value for key: ${key.toString()} is: ${value.toString()}");
      });
    }
  }

  void inboxNotificationButtonClicked(Map<String, dynamic>? map) {
    this.setState(() {
      print("inboxNotificationButtonClicked called = ${map.toString()}");
      // Uncomment to print payload.
      // printInboxMessageButtonClickedPayload(map);
    });
  }

  void printInboxMessageButtonClickedPayload(Map<String, dynamic>? map) {
    if (map != null) {
      print("App Inbox -> message button tapped with customExtras key/value:");
      map.forEach((key, value) {
        print("Value for key: ${key.toString()} is: ${value.toString()}");
      });
    }
  }

  void inboxNotificationMessageClicked(
      Map<String, dynamic>? data, int contentPageIndex, int buttonIndex) {
    this.setState(() {
      print("App Inbox -> "
              "inboxNotificationMessageClicked called = InboxItemClicked at page-index "
              "$contentPageIndex with button-index $buttonIndex" +
          data.toString());

      var inboxMessageClicked = data?["msg"];
      if (inboxMessageClicked == null) {
        return;
      }

      //The contentPageIndex corresponds to the page index of the content, which ranges from 0 to the total number of pages for carousel templates. For non-carousel templates, the value is always 0, as they only have one page of content.
      var messageContentObject =
          inboxMessageClicked["content"][contentPageIndex];

      //The buttonIndex corresponds to the CTA button clicked (0, 1, or 2). A value of -1 indicates the app inbox body/message clicked.
      if (buttonIndex != -1) {
        //button is clicked
        var buttonObject = messageContentObject["action"]["links"][buttonIndex];
        var buttonType = buttonObject?["type"];
        switch (buttonType) {
          case "copy":
            //this type copies the associated text to the clipboard
            var copiedText = buttonObject["copyText"]?["text"];
            print("App Inbox -> copied text to Clipboard: $copiedText");
            //dismissAppInbox();
            break;
          case "url":
            //this type fires the deeplink
            var firedDeepLinkUrl = buttonObject["url"]?["android"]?["text"];
            print("App Inbox -> fired deeplink url: $firedDeepLinkUrl");
            //dismissAppInbox();
            break;
          case "kv":
            //this type contains the custom key-value pairs
            var kvPair = buttonObject["kv"];
            print("App Inbox -> custom key-value pair: $kvPair");
            //dismissAppInbox();
            break;
        }
      } else {
        //Item's body is clicked
        print(
            "App Inbox -> type/template of App Inbox item: ${inboxMessageClicked["type"]}");
        //dismissAppInbox();
      }
    });
  }

  void dismissAppInbox() {
    CleverTapPlugin.dismissInbox();
  }

  void profileDidInitialize() {
    this.setState(() {
      print("profileDidInitialize called");
    });
  }

  void profileDidUpdate(Map<String, dynamic>? map) {
    this.setState(() {
      print("profileDidUpdate called");
    });
  }

  void inboxDidInitialize() {
    this.setState(() {
      print("inboxDidInitialize called");
      inboxInitialized = true;
    });
  }

  void inboxMessagesDidUpdate() {
    this.setState(() async {
      print("inboxMessagesDidUpdate called");
      int? unread = await CleverTapPlugin.getInboxMessageUnreadCount();
      int? total = await CleverTapPlugin.getInboxMessageCount();
      print("Unread count = " + unread.toString());
      print("Total count = " + total.toString());
    });
  }

  void onDisplayUnitsLoaded(List<dynamic>? displayUnits) {
    this.setState(() {
      print("Display Units = " + displayUnits.toString());
      // Uncomment to print payload.
      // printDisplayUnitPayload(displayUnits);
    });
  }

  void printDisplayUnitPayload(List<dynamic>? displayUnits) {
    if (displayUnits != null) {
      print("Total Display unit count = ${(displayUnits.length).toString()}");
      displayUnits.forEach((element) {
        printDisplayUnit(element);
      });
    }
  }

  void printDisplayUnit(Map<dynamic, dynamic> displayUnit) {
    var content = displayUnit['content'];
    content.forEach((contentElement) {
      print("Title text of display unit is ${contentElement['title']['text']}");
      print(
          "Message text of display unit is ${contentElement['message']['text']}");
    });
    var customKV = displayUnit['custom_kv'];
    if (customKV != null) {
      print("Display units custom key-values:");
      customKV.forEach((key, value) {
        print("Value for key: ${key.toString()} is: ${value.toString()}");
      });
    }
  }

  void pushAmpPayloadReceived(Map<String, dynamic> map) {
    print("pushAmpPayloadReceived called");
    this.setState(() async {
      var data = jsonEncode(map);
      print("Push Amp Payload = " + data.toString());
      CleverTapPlugin.createNotification(data);
    });
  }

  void pushClickedPayloadReceived(Map<String, dynamic> notificationPayload) {
    print("pushClickedPayloadReceived called");
    print("on Push Click Payload = " + notificationPayload.toString());

    // On a killed-state launch, getAppLaunchNotification() already opened the
    // DeepLink page with the full title/message. This push-click callback fires
    // for the same notification too (with a blank title/message on iOS), so skip
    // it to avoid stacking a duplicate page.
    final clickedId = notificationPayload["wzrk_id"]?.toString();
    if (clickedId != null && clickedId == _launchNotificationId) {
      _launchNotificationId = null;
      return;
    }

    handleDeeplink(notificationPayload);
  }

  void pushPermissionResponseReceived(bool accepted) {
    print("Push Permission response called ---> accepted = " +
        (accepted ? "true" : "false"));
  }

  Widget _buildExpansionTile(String title, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ctBlueTint),
      ),
      child: ExpansionTile(
        title: Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.w600, fontSize: 15, color: ctBlueDark)),
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: ctBlueTint,
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.bolt_rounded, size: 19, color: ctBlue),
        ),
        iconColor: ctBlue,
        collapsedIconColor: ctBlue,
        backgroundColor: ctSurface,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        children: children,
      ),
    );
  }

  Widget _buildListTile(String title, VoidCallback onTap,
      [String subtitle = ""]) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ctBlueTint),
      ),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        title: Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w500, color: ctInk)),
        subtitle: subtitle.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(subtitle,
                    style: const TextStyle(fontSize: 12, color: ctInkMuted)),
              )
            : null,
        trailing: const Icon(Icons.chevron_right_rounded,
            size: 20, color: ctBlue),
        onTap: onTap,
      ),
    );
  }

  void _buildDialogSingleInput(
      BuildContext context, Function(String) onTap, String textFieldValue) {
    TextEditingController eventController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Enter $textFieldValue"),
          content: TextField(
            controller: eventController,
            decoration: InputDecoration(hintText: "$textFieldValue"),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context), // Close dialog
              child: Text("Cancel"),
            ),
            TextButton(
              onPressed: () {
                String eventName = eventController.text.trim();
                if (eventName.isNotEmpty) {
                  onTap(eventName); // Call function with user input
                  Navigator.pop(context); // Close dialog
                } else {
                  showToast("Please enter $textFieldValue.");
                }
              },
              child: Text("Submit"),
            ),
          ],
        );
      },
    );
  }

  void _buildDialogMultipleInput(BuildContext context,
      Function(String, String) onTap, List<String> hintTexts) {
    TextEditingController firstController = TextEditingController();
    TextEditingController secondController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Enter Details"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: firstController,
                decoration: InputDecoration(
                    hintText: hintTexts[0]), // Custom hint text for first input
              ),
              SizedBox(height: 10), // Space between fields
              TextField(
                controller: secondController,
                decoration: InputDecoration(
                    hintText:
                        hintTexts[1]), // Custom hint text for second input
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context), // Close dialog
              child: Text("Cancel"),
            ),
            TextButton(
              onPressed: () {
                String firstInput = firstController.text.trim();
                String secondInput = secondController.text.trim();

                if (firstInput.isNotEmpty && secondInput.isNotEmpty) {
                  onTap(firstInput, secondInput); // Pass both inputs
                  Navigator.pop(context); // Close dialog
                } else {
                  showToast("Please fill in both fields.");
                }
              },
              child: Text("Submit"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StyledToast(
      child: MaterialApp(
        theme: ctTheme,
        home: Scaffold(
            appBar: AppBar(
              title: const Text('CleverTap Plugin',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              actions: kIsWeb
                  ? [
                      Padding(
                        padding: EdgeInsets.only(right: 60.0),
                        child: NotificationButton(
                          child: Icon(
                            Icons.notifications,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ]
                  : null,
            ),
            body: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [ctBlueDark, ctBlue],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text("Example App",
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w700)),
                      SizedBox(height: 6),
                      Text(
                          "Every CleverTap API is grouped below. Tap one and watch the console logs.",
                          style: TextStyle(
                              color: Color(0xFFC6DCF5),
                              fontSize: 13,
                              height: 1.4)),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -14),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: ctBlueTint),
                    ),
                    child: Row(
                      children: const [
                        Icon(Icons.terminal_rounded, size: 20, color: ctBlue),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                              "Results print to the console, not the screen.",
                              style:
                                  TextStyle(fontSize: 13, color: ctInkMuted)),
                        ),
                      ],
                    ),
                  ),
                ),
                _buildExpansionTile("Product Experiences", [
                  _buildListTile("Sync Variables", syncVariables),
                  _buildListTile("Fetch Variables", fetchVariables),
                  _buildListTile("Define Variables", defineVariables),
                  _buildListTile("Define File Variable", defineFileVariable),
                  _buildListTile("Get Variables", getVariables),
                  _buildListTile(
                      'Get Variable Value for name \'flutter_var_string\'',
                      getVariable),
                  _buildListTile(
                      'Get Variable Value for name \'folder1.fileVariable\'',
                      getFileVariable),
                  _buildListTile('Add \'OnVariablesChanged\' listener',
                      onVariablesChanged),
                  _buildListTile('Add \'OnOneTimeVariablesChanged\' listener',
                      onOneTimeVariablesChanged),
                  _buildListTile(
                      'Add \'OnValueChanged\' listener for name \'flutter_var_string\'',
                      onValueChanged),
                  _buildListTile(
                      'Add \'OnFileVariablesChangedAndNoDownloadsPending\' listener',
                      onVariablesChangedAndNoDownloadsPending),
                  _buildListTile(
                      'Add \'OnceFileVariablesChangedAndNoDownloadsPending\' listener',
                      onceVariablesChangedAndNoDownloadsPending),
                  _buildListTile(
                      'Add \'OnFileChanged\' listener for name \'folder1.fileVariable\'',
                      onFileChanged),
                  if (!kIsWeb)
                    _buildListTile('Get A/B Test Variants', getVariants,
                        'Returns experiment variant information for the current user.'),
                ]),
                _buildExpansionTile("User Profiles", [
                  _buildListTile(
                      "Push User", recordUser, "Pushes/Records a user"),
                  _buildListTile(
                      "Push User with custom attributes",
                      () => _buildDialogMultipleInput(context, recordCustomUser,
                          ["Enter Attribute Name", "Enter Attribute Value"]),
                      "Pushes/Records a user"),
                  _buildListTile(
                      "Push User with Nested Objects",
                      profilePushWithNestedObjects,
                      "Sets profile properties with nested Map values (requires Android SDK 7.8.0+ / iOS SDK 7.5.0+)."),
                  _buildListTile(
                      "Set Profile Multi Values",
                      setProfileMultiValue,
                      "Sets a multi valued user property"),
                  _buildListTile("Remove Profile Value For Key",
                      removeProfileValue, "Removes user property of given key"),
                  _buildListTile("Add Profile Multi Value", addMultiValue,
                      "Add user property"),
                  _buildListTile("Profile increment value", incrementValue,
                      "Increment value by 15"),
                  _buildListTile("Profile decrement value", decrementValue,
                      "Decrement value by 10"),
                  _buildListTile("Add Profile Multi values", addMultiValues,
                      "Add a multi valued user property"),
                  _buildListTile("Remove Multi Value", removeMultiValue,
                      "Remove user property"),
                  _buildListTile("Remove Multi Values", removeMultiValues,
                      "Remove a multi valued user property"),
                ]),
                _buildExpansionTile("Identity Management", [
                  _buildListTile("Performs onUserLogin", onUserLogin,
                      "Used to identify multiple profiles"),
                  _buildListTile("Performs random onUserLogin ",
                      onRandomUserLogin, "Perform Login with Random Identity"),
                  _buildListTile("Get Profile Property", getProfileProperty,
                      "Returns the specified Profile Property"),
                  _buildListTile("Get CleverTap ID", getCleverTapId,
                      "Returns Clevertap ID"),
                ]),
                _buildExpansionTile("Location", [
                  _buildListTile("Set Location", setLocation,
                      "Use to set Location of a user"),
                ]),
                _buildExpansionTile("User Events", [
                  _buildListTile("Push Event", recordEvent,
                      "Pushes/Records an event called Flutter Event"),
                  _buildListTile(
                      "Push Custom Event",
                      () => _buildDialogSingleInput(
                          context, recordCustomEvent, "Event Name"),
                      "Pushes/Records a custom event"),
                  _buildListTile("Push Charged Event", recordChargedEvent,
                      "Pushes/Records a Charged event"),
                  _buildListTile(
                      "Push Event with Nested Objects",
                      recordEventWithNestedObjects,
                      "Records an event with nested Map properties (requires Android SDK 7.8.0+ / iOS SDK 7.5.0+)."),
                ]),
                _buildExpansionTile("App Inbox", [
                  if (!kIsWeb)
                    _buildListTile(
                        "Show Inbox", showInbox, "Opens sample App Inbox"),
                  if (!kIsWeb)
                    _buildListTile("Show Inbox with sections",
                        showInboxWithTabs, "Opens sample App Inbox"),
                  _buildListTile("Get All Inbox Messages", getAllInboxMessages,
                      "Returns all inbox messages"),
                  _buildListTile("Get Unread Inbox Messages",
                      getUnreadInboxMessages, "Returns unread inbox messages"),
                  _buildListTile(
                      "Get Inbox Message for given ID",
                      getInboxMessageForId,
                      "Returns inbox message for given ID"),
                  _buildListTile(
                      "Delete Inbox Message for given ID",
                      deleteInboxMessageForId,
                      "Deletes inbox message for given ID"),
                  if (!kIsWeb)
                    _buildListTile(
                        "Delete Inbox Messages for list of IDs",
                        deleteInboxMessagesForIds,
                        "Deletes inbox messages for list of IDs"),
                  _buildListTile(
                      "Mark Read Inbox Message for given ID",
                      markReadInboxMessageForId,
                      "Mark read inbox message for given ID"),
                  _buildListTile(
                      "Mark Read Inbox Messages for list of IDs",
                      markReadInboxMessagesForIds,
                      "Mark read inbox messages for list of IDs"),
                  if (!kIsWeb)
                    _buildListTile(
                        "Push Inbox Message Clicked",
                        pushInboxNotificationClickedEventForId,
                        "Pushes/Records inbox message clicked event"),
                  if (!kIsWeb)
                    _buildListTile(
                        "Push Inbox Message Viewed",
                        pushInboxNotificationViewedEventForId,
                        "Pushes/Records inbox message viewed event"),
                  if (!kIsWeb)
                    _buildListTile(
                        "Fetch Inbox",
                        fetchInbox,
                        "Triggers an on-demand App Inbox refresh (fire-and-forget)."),
                  if (!kIsWeb)
                    _buildListTile(
                        "Fetch Inbox With Callback",
                        fetchInboxWithCallback,
                        "Triggers an on-demand App Inbox refresh and returns success status."),
                ]),
                _buildExpansionTile("Enable Debugging", [
                  _buildListTile("Set Debug Level", () {
                    CleverTapPlugin.setDebugLevel(3);
                  }, "Sets the debug level to show console logs"),
                ]),
                if (!kIsWeb)
                  _buildExpansionTile("In-App Messaging Controls", [
                    _buildListTile(
                        "Suspend InApp notifications",
                        suspendInAppNotifications,
                        "Suspends display of InApp Notifications."),
                    _buildListTile(
                        "Discard InApp notifications",
                        discardInAppNotifications,
                        "Suspends the display of InApp Notifications and discards any new InApp Notifications to be shown after this method is called."),
                    _buildListTile(
                        "Discard InApp (Dismiss Visible)",
                        discardInAppNotificationsWithDismiss,
                        "Also dismisses any currently visible InApp notification."),
                    _buildListTile(
                        "Resume InApp notifications",
                        resumeInAppNotifications,
                        "Resumes display of InApp Notifications."),
                    _buildListTile(
                        "Dismiss PIP InApp",
                        dismissPipInApp,
                        "Dismisses the currently visible Picture-in-Picture InApp notification, if any."),
                  ]),
                if (!kIsWeb)
                  _buildExpansionTile("Event History", [
                    if (!kIsWeb)
                      _buildListTile(
                          "Get User Event Log",
                          () => _buildDialogSingleInput(
                              context, getEventLog, "Event Name"),
                          "Get User Event Log for Flutter Event"),
                    if (!kIsWeb)
                      _buildListTile("Get Event History", getEventHistory,
                          "Get history of all Events"),
                    _buildListTile(
                        "Get Event First Time",
                        () => _buildDialogSingleInput(
                            context, getEventFirstTime, "Event Name"),
                        "Gets first epoch of the event Flutter Event"),
                    _buildListTile(
                        "Get Event Count",
                        () => _buildDialogSingleInput(
                            context, getEventLogCount, "Event Name"),
                        "Get count of the event Flutter Event"),
                    _buildListTile(
                        "Get Event Last Time",
                        () => _buildDialogSingleInput(
                            context, getEventLastTime, "Event Name"),
                        "Returns last epoch value for the event Flutter Event"),
                    _buildListTile("App Launch Count", getUserAppLaunchCount,
                        "Returns App Launch Count for current User"),
                    _buildListTile("User Last Visit Time", getUserLastVisitTs,
                        "Returns user last visit time"),
                    _buildListTile("Session Time Elapsed", getTimeElapsed,
                        "Returns session time elapsed"),
                    _buildListTile("Session Screen Count", getScreenCount,
                        "Returns session screen count"),
                    _buildListTile("Session UTM Details", getUTMDetails,
                        "Returns session UTM details"),
                    _buildListTile("Get Ad Units", getAdUnits,
                        "Returns all Display Units set"),
                    _buildListTile(
                        "Push Display Unit Element Clicked",
                        pushDisplayUnitElementClickedEvent,
                        "Records an enriched element-clicked event for a Display Unit with additional properties."),
                    _buildListTile(
                        "Push Display Unit Element Viewed",
                        pushDisplayUnitElementViewedEvent,
                        "Records an enriched element-viewed event for a Display Unit with additional properties."),
                    _buildListTile(
                        "Fetch Native Display Meta",
                        fetchNativeDisplayMeta,
                        "Requests fresh Native Display frequency-cap rules mid-session."),
                  ]),
                _buildExpansionTile("GDPR", [ 
                  _buildListTile("Opt Out User", () => setOptOut(true), "Opt Out User fully"),
                  _buildListTile("Opt In User", () => setOptOut(false), "Opt In User fully"),
                 if (!kIsWeb)
                  _buildListTile("Partially Opt Out User", () => setOptOut(true, true), "Partially Opt Out User"),
                  _buildListTile("Device Networking Info", setEnableDeviceNetworkingInfo, "Enables/Disable device networking info as per GDPR"),
                ]),
                if (!kIsWeb)
                  _buildExpansionTile("Multi-Instance", [
                    _buildListTile("Create Instance", createInstanceB,
                        "Creates account TEST-ACC-B (region eu1)"),
                    _buildListTile("Create Same Instance Again",
                        createInstanceBAgain,
                        "Same account, different token: the new config is ignored"),
                    _buildListTile("Create Instance With Empty ID",
                        createInstanceEmptyId, "Fails with EINVALID"),
                    _buildListTile("Create Instance With ID But No Flag",
                        createInstanceIdWithoutFlag,
                        "cleverTapId without useCustomCleverTapId: fails with EINVALID"),
                    _buildListTile("Instance B: Record Event", instanceBRecordEvent,
                        "Records 'Instance B Event' for TEST-ACC-B only"),
                    _buildListTile("Instance B: User Login", instanceBUserLogin,
                        "onUserLogin with a random identity, for TEST-ACC-B only"),
                    _buildListTile("Instance B: Profile Set", instanceBProfileSet,
                        "Sets Plan = gold on TEST-ACC-B only"),
                    _buildListTile("Instance B: Get CleverTap ID", instanceBGetCleverTapID,
                        "TEST-ACC-B's CleverTap ID"),
                    _buildListTile("Unknown Instance: Get CleverTap ID", unknownInstanceGetCleverTapID,
                        "An account that does not exist: a PlatformException"),
                    _buildListTile("Instance B: Inbox", instanceBInbox,
                        "Initializes TEST-ACC-B's inbox, then reads its message count"),
                    _buildListTile("Variables In Both Accounts", variablesInBothAccounts,
                        "Default and TEST-ACC-B define mi_discount (10 and 0); each reads its own"),
                    _buildListTile("Instance B: Product Config", instanceBProductConfig,
                        "Sets defaults and activates TEST-ACC-B's product config; its handler fires"),
                    _buildListTile("Instance B: Disable Personalization", instanceBDisablePersonalization,
                        "Then reads Plan on TEST-ACC-B: nothing comes back"),
                    _buildListTile("Instance B: Enable Personalization", instanceBEnablePersonalization,
                        "Then reads Plan on TEST-ACC-B"),
                    _buildListTile("Instance B: Custom Templates", instanceBCustomTemplates,
                        "Sets TEST-ACC-B's template handlers, syncs, and asks B for a template it is not showing"),
                    _buildListTile("Enable Personalization",
                        enablePersonalization, "Enables Personalization"),
                    _buildListTile("Disable Personalization",
                        disablePersonalization, "Disables Personalization"),
                  ]),
                _buildExpansionTile("Offline Mode", [
                  _buildListTile("Set Offline", setOffline,
                      "Switches CleverTap to offline mode"),
                  _buildListTile("Unmute", unmute,
                      "Resumes event tracking, overriding any active mute period."),
                ]),
                _buildExpansionTile("Push Templates", [
                  _buildListTile("Basic Push", sendBasicPush),
                  if (!kIsWeb)
                    _buildListTile("Carousel Push", sendAutoCarouselPush),
                  if (!kIsWeb)
                    _buildListTile(
                        "Manual Carousel Push", sendManualCarouselPush),
                  if (!kIsWeb)
                    _buildListTile(
                        "FilmStrip Carousel Push", sendFilmStripCarouselPush),
                  if (!kIsWeb)
                    _buildListTile("Rating Push", sendRatingCarouselPush),
                  if (!kIsWeb)
                    _buildListTile("Product Display", sendProductDisplayPush),
                  if (!kIsWeb)
                    _buildListTile(
                        "Linear Product Display", sendLinearProductDisplayPush),
                  if (!kIsWeb) _buildListTile("Five CTA", sendCTAPush),
                  if (!kIsWeb) _buildListTile("Zero Bezel", sendZeroBezelPush),
                  if (!kIsWeb)
                    _buildListTile(
                        "Zero Bezel Text Only", sendZeroBezelTextOnlyPush),
                  if (!kIsWeb) _buildListTile("Timer Push", sendTimerPush),
                ]),
                if (!kIsWeb)
                  _buildExpansionTile("Input Box Push Notifications", [
                    _buildListTile("CTA + reminder Push Campaign - DOC true",
                        sendInputBoxPush),
                    _buildListTile(
                        "Reply with Event", sendInputBoxReplyEventPush),
                    _buildListTile(
                        "Reply with Intent", sendInputBoxReplyAutoOpenPush),
                    _buildListTile("CTA + reminder Push Campaign - DOC false",
                        sendInputBoxRemindDOCFalsePush),
                    _buildListTile(
                        "CTA - DOC true", sendInputBoxCTADOCTruePush),
                    _buildListTile(
                        "CTA - DOC false", sendInputBoxCTADOCFalsePush),
                    _buildListTile(
                        "Reminder - DOC true", sendInputBoxReminderDOCTruePush),
                    _buildListTile("Reminder - DOC false",
                        sendInputBoxReminderDOCFalsePush),
                  ]),
                if (!kIsWeb)
                  _buildExpansionTile("Push Tokens", [
                    _buildListTile("Set Push Token: FCM", setPushTokenFCM),
                    _buildListTile("Set Push Token: HMS", setPushTokenHMS),
                  ]),
                if (!kIsWeb)
                  _buildExpansionTile("Client Side InApps", [
                    _buildListTile("Fetch Client Side InApps", fetchInApps,
                        "Fetches In-App notifications"),
                    _buildListTile("Clear All InApp Resources",
                        clearInAppResources, "Removes all In-App data"),
                    _buildListTile(
                        "Clear Expired Only InApp Resources",
                        clearExpiredInAppResources,
                        "Removes only expired In-App data"),
                  ]),
                _buildExpansionTile("Push Primer", [
                  _buildListTile("Prompt for Push Notification",
                      promptForPushNotification),
                  _buildListTile("Local Half Interstitial Push Primer",
                      localHalfInterstitialPushPrimer),
                  if (!kIsWeb)
                    _buildListTile(
                        "Local Alert Push Primer", localAlertPushPrimer),
                ]),
              ],
            )),
      ),
    );
  }

  void sendBasicPush() {
    var eventData = {
      // Key:    Value
      'first': 'partridge',
      'second': 'turtledoves'
    };
    CleverTapPlugin.recordEvent("Send Basic Push", eventData);
  }

  void sendAutoCarouselPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Carousel Push", eventData);
  }

  void sendManualCarouselPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Manual Carousel Push", eventData);
  }

  void sendFilmStripCarouselPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Filmstrip Carousel Push", eventData);
  }

  void sendRatingCarouselPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Rating Push", eventData);
  }

  void sendProductDisplayPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Product Display Notification", eventData);
  }

  void sendLinearProductDisplayPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Linear Product Display Push", eventData);
  }

  void sendCTAPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send CTA Notification", eventData);
  }

  void sendZeroBezelPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Zero Bezel Notification", eventData);
  }

  void sendZeroBezelTextOnlyPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent(
        "Send Zero Bezel Text Only Notification", eventData);
  }

  void sendTimerPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Timer Notification", eventData);
  }

  void sendInputBoxPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Input Box Notification", eventData);
  }

  void sendInputBoxReplyEventPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent(
        "Send Input Box Reply with Event Notification", eventData);
  }

  void sendInputBoxReplyAutoOpenPush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent(
        "Send Input Box Reply with Auto Open Notification", eventData);
  }

  void sendInputBoxRemindDOCFalsePush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent(
        "Send Input Box Remind Notification DOC FALSE", eventData);
  }

  void sendInputBoxCTADOCTruePush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Input Box CTA DOC true", eventData);
  }

  void sendInputBoxCTADOCFalsePush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Input Box CTA DOC false", eventData);
  }

  void sendInputBoxReminderDOCTruePush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Input Box Reminder DOC true", eventData);
  }

  void sendInputBoxReminderDOCFalsePush() {
    var eventData = {
      // Key:    Value
      '': ''
    };
    CleverTapPlugin.recordEvent("Send Input Box Reminder DOC false", eventData);
  }

  void setPushTokenFCM() {
    CleverTapPlugin.setPushToken("token_fcm");
  }

  void setPushTokenHMS() {
    CleverTapPlugin.pushRegistrationToken("token_hms", {
      'type': 'hps',
      'prefKey': 'hps_token',
      'className': 'com.clevertap.android.hms.HmsPushProvider',
      'messagingSDKClassName': 'com.huawei.hms.push.HmsMessageService'
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void recordCustomEvent(String eventName) {
    CleverTapPlugin.recordEvent(eventName, {});
    showToast("Raised event $eventName");
  }

  void recordEvent() {
    var now = new DateTime.now();
    var eventData = {
      // Key:    Value
      'first': 'partridge',
      'second': 'turtledoves',
      'date': CleverTapPlugin.getCleverTapDate(now),
      'number': 1
    };
    CleverTapPlugin.recordEvent("Flutter Event", eventData);
    showToast("Raised event - Flutter Event");
  }

  void recordNotificationClickedEvent() {
    var eventData = {
      /// Key:    Value
      'nm': 'Notification message',
      'nt': 'Notification title',
      'wzrk_id': '0_0',
      'wzrk_cid': 'Notification Channel ID'

      ///other CleverTap Push Payload Key Values found in Step 3 of
      ///https://developer.clevertap.com/docs/android#section-custom-android-push-notifications-handling
    };
    CleverTapPlugin.pushNotificationClickedEvent(eventData);
    showToast("Raised event - Notification Clicked");
  }

  void recordNotificationViewedEvent() {
    var eventData = {
      /// Key:    Value
      'nm': 'Notification message',
      'nt': 'Notification title',
      'wzrk_id': '0_0',
      'wzrk_cid': 'Notification Channel ID'

      ///other CleverTap Push Payload Key Values found in Step 3 of
      ///https://developer.clevertap.com/docs/android#section-custom-android-push-notifications-handling
    };
    CleverTapPlugin.pushNotificationViewedEvent(eventData);
    showToast("Raised event - Notification Viewed");
  }

  void recordChargedEvent() {
    var item1 = {
      // Key:    Value
      'name': 'thing1',
      'amount': '100'
    };
    var item2 = {
      // Key:    Value
      'name': 'thing2',
      'amount': '100'
    };
    var items = [item1, item2];
    var chargeDetails = {
      // Key:    Value
      'total': '200',
      'payment': 'cash'
    };
    CleverTapPlugin.recordChargedEvent(chargeDetails, items);
    showToast("Raised event - Charged");
  }

  void recordEventWithNestedObjects() {
    var now = new DateTime.now();
    var eventData = {
      'Product Name': 'Casio Chronograph Watch',
      'Category': 'Mens Watch',
      'Price': 59.99,
      'Specifications': {
        'display': 'Analog',
        'water_resistance': '100m',
        'features': ['chronograph', 'alarm', 'backlight'],
        'manufacturing_date': CleverTapPlugin.getCleverTapDate(now),
      },
      'Seller': {
        'name': 'Watch World',
        'rating': 4.5,
        'location': {
          'city': 'New York',
          'country': 'US',
        },
      },
    };
    CleverTapPlugin.recordEvent("Product Viewed With Nested", eventData);
    showToast("Raised event with nested objects, check console");
    print("Nested Event -> Product Viewed With Nested: " + eventData.toString());
  }

  void recordCustomUser(String attributeKey, String attributeValue) {
    var profile = {
      attributeKey: attributeValue,
    };
    CleverTapPlugin.profileSet(profile);
    showToast("Pushed profile " + profile.toString());
  }

  void recordUser() {
    var stuff = ["bags", "shoes"];
    var dob = '2012-04-22';
    var profile = {
      'Name': 'John Wick',
      'Identity': '100',
      // Key always has to be "dob" and format should always be yyyy-MM-dd
      'dob': CleverTapPlugin.getCleverTapDate(DateTime.parse(dob)),
      'Email': 'john@gmail.com',
      'Phone': '+14155551234',
      'stuff': stuff
    };
    CleverTapPlugin.profileSet(profile);
    showToast("Pushed profile " + profile.toString());
  }

  void profilePushWithNestedObjects() {
    var now = new DateTime.now();
    var profile = {
      'Name': 'Jane Doe',
      'Identity': '200',
      'Email': 'jane@example.com',
      'Preferences': {
        'notifications': true,
        'language': 'en',
        'categories': ['sports', 'technology', 'travel'],
        'lastUpdated': CleverTapPlugin.getCleverTapDate(now),
      },
      'Address': {
        'street': '123 Main St',
        'city': 'Austin',
        'state': 'TX',
        'country': 'US',
      },
    };
    CleverTapPlugin.profileSet(profile);
    showToast("Pushed profile with nested objects, check console");
    print("Nested Profile -> profileSet: " + profile.toString());
  }

  void showInbox() {
    if (inboxInitialized) {
      showToast("Opening App Inbox", onDismiss: () {
        var styleConfig = {
          'noMessageTextColor': '#ff6600',
          'noMessageText': 'No message(s) to show.',
          'navBarTitle': 'App Inbox',
          'navBarTitleColor': '#101727',
          'navBarColor': '#EF4444'
        };
        CleverTapPlugin.showInbox(styleConfig);
      });
    }
  }

  void showInboxWithTabs() {
    if (inboxInitialized) {
      showToast("Opening App Inbox", onDismiss: () {
        var styleConfig = {
          'noMessageTextColor': '#ff6600',
          'noMessageText': 'No message(s) to show.',
          'navBarTitle': 'App Inbox',
          'navBarTitleColor': '#101727',
          'navBarColor': '#EF4444',
          'tabs': ["promos", "offers"]
        };
        CleverTapPlugin.showInbox(styleConfig);
      });
    }
  }

  void getAllInboxMessages() async {
    List? messages = await CleverTapPlugin.getAllInboxMessages();
    showToast("See all inbox messages in console");
    if (kIsWeb || Platform.isAndroid) {
      firstMsgId = messages![0]["id"];
    } else if (Platform.isIOS) {
      firstMsgId = messages![0]["_id"];
    }
    print(firstMsgId);
    print("Inbox Messages = " + messages.toString());
    // Uncomment to print payload.
    // printInboxMessagesArray(messages);
  }

  void getUnreadInboxMessages() async {
    List? messages = await CleverTapPlugin.getUnreadInboxMessages();
    showToast("See unread inbox messages in console");
    print("Unread Inbox Messages = " + messages.toString());
    // Uncomment to print payload.
    // printInboxMessagesArray(messages);
  }

  void printInboxMessagesArray(List? messages) {
    if (messages != null) {
      print("Total Inbox messages count = ${(messages.length).toString()}");
      messages.forEach((element) {
        printInboxMessageMap(element);
      });
    }
  }

  void printInboxMessageMap(Map<dynamic, dynamic> inboxMessage) {
    print("Inbox Message wzrk_id = ${inboxMessage['wzrk_id'].toString()}");
    print("Type of Inbox = ${inboxMessage['msg']['type']}");
    var content = inboxMessage['msg']['content'];
    content.forEach((element) {
      print(
          "Inbox Message Title = ${element['title']['text']} and message = ${element['message']['text']}");
      var links = element['action']['links'];
      links.forEach((link) {
        print("Inbox Message have link type = ${link['type'].toString()}");
      });
    });
  }

  void getInboxMessageForId() async {
    var messageId = await getFirstInboxMessageId();

    print("first message Id" + "$messageId");
    if (messageId == null) {
      setState((() {
        showToast("Inbox Message id is null");
        print("Inbox Message id is null");
      }));
      return;
    }

    var messageForId = await CleverTapPlugin.getInboxMessageForId(messageId);
    setState((() {
      showToast("Inbox Message for id =  ${messageForId.toString()}");
      print("Inbox Message for id =  ${messageForId.toString()}");
      // Uncomment to print payload.
      // printInboxMessageMap(messageForId);
    }));
  }

  void deleteInboxMessageForId() async {
    var messageId = await getFirstInboxMessageId();

    if (messageId == null) {
      setState((() {
        showToast("Inbox Message id is null");
        print("Inbox Message id is null");
      }));
      return;
    }

    await CleverTapPlugin.deleteInboxMessageForId(messageId);

    setState((() {
      showToast("Deleted Inbox Message with id =  $messageId");
      print("Deleted Inbox Message with id =  $messageId");
    }));
  }

  void deleteInboxMessagesForIds() async {
    var messageId = await getFirstInboxMessageId();

    if (messageId == null) {
      setState((() {
        showToast("Inbox Message id is null");
        print("Inbox Message id is null");
      }));
      return;
    }

    await CleverTapPlugin.deleteInboxMessagesForIds([messageId]);

    setState((() {
      showToast("Deleted Inbox Messages with ids =  $messageId");
      print("Deleted Inbox Messages with ids =  $messageId");
    }));
  }

  void markReadInboxMessageForId() async {
    var messageId = await getFirstUnreadInboxMessageId();

    if (messageId == null) {
      setState((() {
        showToast("Inbox Message id is null");
        print("Inbox Message id is null");
      }));
      return;
    }

    await CleverTapPlugin.markReadInboxMessageForId(messageId);

    setState((() {
      showToast("Marked Inbox Message as read with id =  $messageId");
      print("Marked Inbox Message as read with id =  $messageId");
    }));
  }

  void markReadInboxMessagesForIds() async {
    var messageId = await getFirstUnreadInboxMessageId();

    if (messageId == null) {
      setState((() {
        showToast("Inbox Message id is null");
        print("Inbox Message id is null");
      }));
      return;
    }

    await CleverTapPlugin.markReadInboxMessagesForIds([messageId]);

    setState((() {
      showToast("Marked Inbox Messages as read with ids =  ${[messageId]}");
      print("Marked Inbox Messages as read with ids =  ${[messageId]}");
    }));
  }

  void pushInboxNotificationClickedEventForId() async {
    var messageId = await getFirstInboxMessageId();

    if (messageId == null) {
      setState((() {
        showToast("Inbox Message id is null");
        print("Inbox Message id is null");
      }));
      return;
    }

    await CleverTapPlugin.pushInboxNotificationClickedEventForId(messageId);

    setState((() {
      showToast(
          "Pushed NotificationClickedEvent for Inbox Message with id =  $messageId");
      print(
          "Pushed NotificationClickedEvent for Inbox Message with id =  $messageId");
    }));
  }

  void pushInboxNotificationViewedEventForId() async {
    var messageId = await getFirstInboxMessageId();

    if (messageId == null) {
      setState((() {
        showToast("Inbox Message id is null");
        print("Inbox Message id is null");
      }));
      return;
    }

    await CleverTapPlugin.pushInboxNotificationViewedEventForId(messageId);

    setState((() {
      showToast(
          "Pushed NotificationViewedEvent for Inbox Message with id =  $messageId");
      print(
          "Pushed NotificationViewedEvent for Inbox Message with id =  $messageId");
    }));
  }

  void fetchInbox() {
    CleverTapPlugin.fetchInbox();
    showToast("Inbox refresh triggered");
    print("Fetch Inbox -> Triggered (fire-and-forget)");
  }

  void fetchInboxWithCallback() async {
    bool? success = await CleverTapPlugin.fetchInboxWithCallback();
    if (success == null) {
      showToast("Inbox refresh result = null");
      print("Fetch Inbox With Callback -> result: null");
    } else {
      showToast("Inbox refresh success = $success");
      print("Fetch Inbox With Callback -> success: $success");
    }
  }

  Future<String>? getFirstInboxMessageId() async {
    var messageList = await CleverTapPlugin.getAllInboxMessages();
    print("inside getFirstInboxMessageId");
    Map<dynamic, dynamic> itemFirst = messageList?[0];
    print(itemFirst.toString());

    if (kIsWeb) {
      return itemFirst["id"];
    } else if (Platform.isAndroid) {
      return itemFirst["id"];
    } else if (Platform.isIOS) {
      return itemFirst["_id"];
    }
    return "";
  }

  Future<String>? getFirstUnreadInboxMessageId() async {
    var messageList = await CleverTapPlugin.getUnreadInboxMessages();
    print("inside getFirstUnreadInboxMessageId");

    Map<dynamic, dynamic> itemFirst = messageList?[0];
    print(itemFirst.toString());

    if (kIsWeb || Platform.isAndroid) {
      return itemFirst["id"];
    } else if (Platform.isIOS) {
      return itemFirst["_id"];
    }
    return "";
  }

  void setOptOut(bool optOut, [bool? allowSystemEvents]) {
    CleverTapPlugin.setOptOut(optOut, allowSystemEvents);
  }

  void setOffline() {
    if (offLine) {
      CleverTapPlugin.setOffline(false);
      offLine = false;
      showToast("You are online");
    } else {
      CleverTapPlugin.setOffline(true);
      offLine = true;
      showToast("You are offline");
    }
  }

  void unmute() {
    CleverTapPlugin.unmute();
    showToast("Unmute called");
  }

  void setEnableDeviceNetworkingInfo() {
    if (enableDeviceNetworkingInfo) {
      CleverTapPlugin.enableDeviceNetworkInfoReporting(false);
      enableDeviceNetworkingInfo = false;
      showToast("You have disabled device networking info");
    } else {
      CleverTapPlugin.enableDeviceNetworkInfoReporting(true);
      enableDeviceNetworkingInfo = true;
      showToast("You have enabled device networking info");
    }
  }

  void recordScreenView() {
    var screenName = "Home Screen";
    CleverTapPlugin.recordScreenView(screenName);
  }

  void getEventFirstTime(String eventName) {
    CleverTapPlugin.getUserEventLog(eventName).then((userEventLog) {
      setState((() {
        showToast(
            "Event First time for $eventName =  ${userEventLog["firstTime"]}");
        print(
            "Event First time for $eventName =  ${userEventLog["firstTime"]}");
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getEventLastTime(String eventName) {
    CleverTapPlugin.getUserEventLog(eventName).then((userEventLog) {
      setState((() {
        showToast(
            "Event Last time for $eventName =  ${userEventLog["lastTime"]}");
        print("Event Last time for $eventName =  ${userEventLog["lastTime"]}");
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getEventLogCount(String eventName) {
    CleverTapPlugin.getUserEventLogCount(eventName).then((eventCount) {
      if (eventCount == null) return;
      setState((() {
        showToast("Event Count for $eventName = $eventCount");
        print("Event Count for $eventName =  $eventCount");
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getEventLog(String eventName) {
    CleverTapPlugin.getUserEventLog(eventName).then((userEventLog) {
      setState((() {
        showToast("Event Log for $eventName = " + userEventLog.toString());
        print("Event Log for $eventName = " + userEventLog.toString());
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getEventHistory() {
    CleverTapPlugin.getUserEventLogHistory().then((eventLogMap) {
      setState((() {
        showToast("Event History = " + eventLogMap.toString());
        print("Event History = " + eventLogMap.toString());
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void setLocation() {
    var lat = 19.07;
    var long = 72.87;
    CleverTapPlugin.setLocation(lat, long);
    showToast("Location is set");
  }

  void setLocale() {
    Locale locale = Locale('en', 'IN');
    CleverTapPlugin.setLocale(locale);
    showToast("Locale is set");
  }

  void getCleverTapId() {
    CleverTapPlugin.getCleverTapID().then((clevertapId) {
      if (clevertapId == null) return;
      setState((() {
        showToast("$clevertapId");
        print("$clevertapId");
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getProfileProperty() {
    var propertyName = "Email";
    CleverTapPlugin.profileGetProperty(propertyName).then((prop) {
      if (prop == null) {
        showToast("Property not found");
        return;
      }
      showToast("Email Profile Property = " + prop.toString());
      print("Email Profile Property = " + prop.toString());
    });
  }

  void onUserLogin() {
    var stuff = ["bags", "shoes"];
    var profile = {
      'Name': 'Captain America',
      'Identity': '100',
      'Email': 'captain@america.com',
      'Phone': '+14155551234',
      'stuff': stuff
    };
    CleverTapPlugin.onUserLogin(profile);
    showToast("onUserLogin called, check console for details");
  }

  void onRandomUserLogin() {
    var random = Random();
    int randomIdentity = random.nextInt(10000);
    var stuff = ["bags", "shoes"];
    var profile = {
      'Identity': randomIdentity,
      'Custom': 'Gold',
      'stuff': stuff
    };
    CleverTapPlugin.onUserLogin(profile);
    showToast("onUserLogin called with identity = $randomIdentity");
  }

  void removeProfileValue() {
    CleverTapPlugin.profileRemoveValueForKey("props");
    showToast("check console for details");
  }

  void setProfileMultiValue() {
    var values = ["value1", "value2"];
    CleverTapPlugin.profileSetMultiValues("props", values);
    showToast("check console for details");
  }

  void addMultiValue() {
    var value = "value1";
    CleverTapPlugin.profileAddMultiValue("props", value);
    showToast("check console for details");
  }

  void incrementValue() {
    var value = 15;
    CleverTapPlugin.profileIncrementValue("score", value);
    showToast("check console for details");
  }

  void decrementValue() {
    var value = 10;
    CleverTapPlugin.profileDecrementValue("score", value);
    showToast("check console for details");
  }

  void addMultiValues() {
    var values = ["value2", "value3"];
    CleverTapPlugin.profileAddMultiValues("props", values);
    showToast("check console for details");
  }

  void removeMultiValue() {
    var value = "value1";
    CleverTapPlugin.profileRemoveMultiValue("props", value);
    showToast("check console for details");
  }

  void removeMultiValues() {
    var values = ["value1", "value2"];
    CleverTapPlugin.profileRemoveMultiValues("props", values);
    showToast("check console for details");
  }

  void getTimeElapsed() {
    CleverTapPlugin.sessionGetTimeElapsed().then((timeElapsed) {
      if (timeElapsed == null) return;
      setState((() {
        showToast("Session Time Elapsed = " + timeElapsed.toString());
        print("Session Time Elapsed = " + timeElapsed.toString());
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getUserAppLaunchCount() {
    CleverTapPlugin.getUserAppLaunchCount().then((totalVisits) {
      if (totalVisits == null) return;
      setState((() {
        showToast("App Launch Count = " + totalVisits.toString());
        print("App Launch Count = " + totalVisits.toString());
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getScreenCount() {
    CleverTapPlugin.sessionGetScreenCount().then((screenCount) {
      if (screenCount == null) return;
      setState((() {
        showToast("Session Screen Count = " + screenCount.toString());
        print("Session Screen Count = " + screenCount.toString());
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getUserLastVisitTs() {
    CleverTapPlugin.getUserLastVisitTs().then((previousTime) {
      if (previousTime == null) return;
      setState((() {
        showToast("User Previous Visit Time = " + previousTime.toString());
        print("User Previous Visit Time = " + previousTime.toString());
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void getUTMDetails() {
    CleverTapPlugin.sessionGetUTMDetails().then((utmDetails) {
      setState((() {
        showToast("Session UTM Details = " + utmDetails.toString());
        print("Session UTM Details = " + utmDetails.toString());
      }));
    }).catchError((error) {
      setState(() {
        print("$error");
      });
    });
  }

  void suspendInAppNotifications() {
    CleverTapPlugin.suspendInAppNotifications();
    showToast("InApp notification is suspended");
  }

  void discardInAppNotifications() {
    CleverTapPlugin.discardInAppNotifications();
    showToast("InApp notification is discarded");
  }

  void discardInAppNotificationsWithDismiss() {
    CleverTapPlugin.discardInAppNotifications(dismissInAppIfVisible: true);
    showToast("InApp notification discarded (with visible InApp dismissed)");
    print("InApp -> discardInAppNotifications called with dismissInAppIfVisible: true");
  }

  void resumeInAppNotifications() {
    CleverTapPlugin.resumeInAppNotifications();
    showToast("InApp notification is resumed");
  }

  void dismissPipInApp() {
    CleverTapPlugin.dismissPipInApp();
    showToast("PIP InApp notification dismissed (if visible)");
    print("InApp -> dismissPipInApp called");
  }

  Future<void> _createInstance(String label, CleverTapInstanceConfig config) async {
    try {
      final instance = await CleverTapPlugin.createInstance(config);
      // Set the account's handlers right away, before any other await, to receive its first events.
      instance.setCleverTapProfileDidInitializeHandler(
          () => print("MI -> ${instance.accountId}: profileDidInitialize"));
      instance.setCleverTapInAppNotificationShowHandler(
          (map) => print("MI -> ${instance.accountId}: inAppNotificationShow $map"));
      showToast("$label: created ${instance.accountId}");
      print("MI -> $label: created $instance");
    } on PlatformException catch (e) {
      showToast("$label: ${e.code}");
      print("MI -> $label: PlatformException(${e.code}, ${e.message})");
    }
  }

  // Calls on account B's handle reach account B only. Create it first ("Create Instance").
  CleverTapInstance get _instanceB => CleverTapPlugin.getInstance('TEST-ACC-B');

  // Awaits the call, so success is shown only after native has handled it, and a failure is
  // shown instead of success.
  Future<void> _callOnB(String what, Future<void> Function() call) async {
    try {
      await call();
      showToast("TEST-ACC-B: $what");
      print("MI -> TEST-ACC-B: $what");
    } on PlatformException catch (e) {
      showToast("TEST-ACC-B: $what failed: ${e.message}");
      print("MI -> TEST-ACC-B: $what -> PlatformException(${e.code}, ${e.message})");
    }
  }

  void instanceBRecordEvent() => _callOnB("recordEvent 'Instance B Event'",
      () => _instanceB.recordEvent('Instance B Event', {'source': 'example'}));

  void instanceBUserLogin() {
    final identity = 'b-user-${Random().nextInt(100000)}';
    _callOnB("onUserLogin $identity",
        () => _instanceB.onUserLogin({'Identity': identity, 'Name': 'B User'}));
  }

  void instanceBProfileSet() =>
      _callOnB("profileSet Plan = gold", () => _instanceB.profileSet({'Plan': 'gold'}));

  void instanceBGetCleverTapID() async {
    final id = await _instanceB.getCleverTapID();
    showToast("TEST-ACC-B CleverTap ID: $id");
    print("MI -> TEST-ACC-B: getCleverTapID $id");
  }

  // initializeInbox answers before the inbox is ready on both platforms, so the count is read
  // in the inboxDidInitialize handler, set before the call.
  void instanceBInbox() async {
    _instanceB.setCleverTapInboxDidInitializeHandler(() async {
      final count = await _instanceB.getInboxMessageCount();
      showToast("TEST-ACC-B inbox: $count messages");
      print("MI -> TEST-ACC-B: inboxDidInitialize, getInboxMessageCount $count");
    });
    await _instanceB.initializeInbox();
    print("MI -> TEST-ACC-B: initializeInbox sent");
  }

  void variablesInBothAccounts() async {
    await CleverTapPlugin.defineVariables({'mi_discount': 10});
    await _instanceB.defineVariables({'mi_discount': 0});
    final defaultValue = await CleverTapPlugin.getVariable('mi_discount');
    final bValue = await _instanceB.getVariable('mi_discount');
    showToast("mi_discount: default $defaultValue, TEST-ACC-B $bValue");
    print("MI -> variables: default mi_discount = $defaultValue, TEST-ACC-B mi_discount = $bValue");
  }

  void instanceBProductConfig() async {
    _instanceB.setCleverTapProductConfigActivatedHandler(
        () => print("MI -> TEST-ACC-B: productConfigActivated"));
    // ignore: deprecated_member_use
    await _instanceB.setDefaultsMap({'mi_key': 'b-default'});
    // ignore: deprecated_member_use
    await _instanceB.activate();
    showToast("TEST-ACC-B: product config activated");
    print("MI -> TEST-ACC-B: setDefaultsMap + activate");
  }

  void instanceBDisablePersonalization() async {
    await _instanceB.disablePersonalization();
    final plan = await _instanceB.profileGetProperty('Plan');
    showToast("TEST-ACC-B personalization off, Plan = $plan");
    print("MI -> TEST-ACC-B: disablePersonalization, profileGetProperty Plan = $plan");
  }

  void instanceBEnablePersonalization() async {
    await _instanceB.enablePersonalization();
    final plan = await _instanceB.profileGetProperty('Plan');
    showToast("TEST-ACC-B personalization on, Plan = $plan");
    print("MI -> TEST-ACC-B: enablePersonalization, profileGetProperty Plan = $plan");
  }

  // TEST-ACC-B gets the same templates.json as the default account, but presents its own
  // campaigns. These handlers run only for B's templates; each call below acts on B's template.
  void instanceBCustomTemplates() async {
    final b = _instanceB;
    // Every template call fails with a PlatformException once B's template is no longer active.
    // Example: the SDK closes "Spin" while the present handler is still awaiting its arguments;
    // the close handler dismisses it, then the present handler's setPresented fails. The plugin
    // does not await handlers, so an uncaught failure shows as "Unhandled Exception".
    Future<void> safely(String name, Future<void> Function() steps) async {
      try {
        await steps();
      } on PlatformException catch (e) {
        print("MI -> TEST-ACC-B: $name is no longer active -> ${e.code}, ${e.message}");
      }
    }

    b.setCleverTapCustomTemplatePresentHandler((name) => safely(name, () async {
          final text = await b.customTemplateGetStringArg(name, 'string');
          final context = await b.customTemplateContextToString(name);
          print("MI -> TEST-ACC-B: customTemplatePresent $name, string = $text, context = $context");
          await b.customTemplateSetPresented(name);
          await b.customTemplateSetDismissed(name);
          print("MI -> TEST-ACC-B: $name presented and dismissed");
        }));
    b.setCleverTapCustomFunctionPresentHandler((name) => safely(name, () async {
          final text = await b.customTemplateGetStringArg(name, 'string');
          print("MI -> TEST-ACC-B: customFunctionPresent $name, string = $text");
          // A function is done once it has run. Until it is dismissed, the SDK keeps B's later
          // in-app messages waiting.
          await b.customTemplateSetPresented(name);
          await b.customTemplateSetDismissed(name);
        }));
    b.setCleverTapCustomTemplateCloseHandler((name) => safely(name, () async {
          print("MI -> TEST-ACC-B: customTemplateClose $name");
          await b.customTemplateSetDismissed(name);
        }));
    await b.syncCustomTemplates();
    print("MI -> TEST-ACC-B: syncCustomTemplates sent");
    try {
      // B is not showing it, even if the default account is: B's own answer.
      await b.customTemplateSetDismissed('Example template');
    } on PlatformException catch (e) {
      showToast("TEST-ACC-B: ${e.message}");
      print("MI -> TEST-ACC-B: customTemplateSetDismissed -> PlatformException(${e.code}, ${e.message})");
    }
  }

  void unknownInstanceGetCleverTapID() async {
    try {
      await CleverTapPlugin.getInstance('NO-SUCH-ACCOUNT').getCleverTapID();
    } on PlatformException catch (e) {
      showToast("Unknown account: ${e.message}");
      print("MI -> NO-SUCH-ACCOUNT: PlatformException(${e.code}, ${e.message})");
    }
  }

  void createInstanceB() => _createInstance(
      "Create Instance",
      const CleverTapInstanceConfig(
          accountId: 'TEST-ACC-B',
          accountToken: 'TEST-TOKEN-B',
          region: 'eu1',
          logLevel: CleverTapLogLevel.verbose));

  void createInstanceBAgain() => _createInstance(
      "Create Same Instance Again",
      const CleverTapInstanceConfig(
          accountId: 'TEST-ACC-B', accountToken: 'A-DIFFERENT-TOKEN'));

  void createInstanceEmptyId() => _createInstance("Create Instance With Empty ID",
      const CleverTapInstanceConfig(accountId: '', accountToken: 'TEST-TOKEN-B'));

  void createInstanceIdWithoutFlag() => _createInstance(
      "Create Instance With ID But No Flag",
      const CleverTapInstanceConfig(
          accountId: 'TEST-ACC-C',
          accountToken: 'TEST-TOKEN-C',
          cleverTapId: 'my-user-42'));

  void enablePersonalization() {
    CleverTapPlugin.enablePersonalization();
    showToast("Personalization enabled");
    print("Personalization enabled");
  }

  void disablePersonalization() {
    CleverTapPlugin.disablePersonalization();
    showToast("Personalization disabled");
    print("Personalization disabled");
  }

  void getAdUnits() async {
    List? displayUnits = await CleverTapPlugin.getAllDisplayUnits();
    showToast("check console for logs");
    print("Display Units Payload = " + displayUnits.toString());

    // Uncomment to print payload.
    // printDisplayUnitPayload(displayUnits);
  }

  void pushDisplayUnitElementClickedEvent() {
    String unitId = "unit_001";
    Map<String, dynamic> additionalProperties = {
      "elementType": "banner",
      "elementPosition": 0,
      "campaignId": "camp_flutter_demo",
    };
    CleverTapPlugin.pushDisplayUnitElementClickedEvent(
        unitId, additionalProperties);
    showToast("Display Unit element clicked event pushed");
    print("Push Display Unit Element Clicked -> unitId: $unitId, "
        "additionalProperties: " + additionalProperties.toString());
  }

  void pushDisplayUnitElementViewedEvent() {
    String unitId = "unit_001";
    Map<String, dynamic> additionalProperties = {
      "elementType": "banner",
      "elementPosition": 0,
      "campaignId": "camp_flutter_demo",
    };
    CleverTapPlugin.pushDisplayUnitElementViewedEvent(
        unitId, additionalProperties);
    showToast("Display Unit element viewed event pushed");
    print("Push Display Unit Element Viewed -> unitId: $unitId, "
        "additionalProperties: " + additionalProperties.toString());
  }

  void fetchNativeDisplayMeta() {
    CleverTapPlugin.fetchNativeDisplayMeta();
    showToast("Requested Native Display frequency-cap rules");
    print("Fetch Native Display Meta requested");
  }

  void promptForPushNotification() {
    var fallbackToSettings = true;
    if (kIsWeb) {
      var pushData = {
        'titleText': 'Would you like to receive Push Notifications?',
        'bodyText':
            'We promise to only send you relevant content and give you updates on your transactions',
        'okButtonText': 'Ok',
        'rejectButtonText': 'Cancel',
        'okButtonColor': '#F28046',
        'askAgainTimeInSeconds': 5,
        'serviceWorkerPath': '/firebase-messaging-sw.js'
      };
      CleverTapPlugin.enableWebPush(pushData);
    } else {
      CleverTapPlugin.promptForPushNotification(fallbackToSettings);
    }
    showToast("Prompt Push Permission");
  }

  void localHalfInterstitialPushPrimer() {
    var pushPrimerJSON = {
      'inAppType': 'half-interstitial',
      'titleText': 'Get Notified',
      'messageText':
          'Please enable notifications on your device to use Push Notifications.',
      'followDeviceOrientation': false,
      'positiveBtnText': 'Allow',
      'negativeBtnText': 'Cancel',
      'fallbackToSettings': true,
      'backgroundColor': '#FFFFFF',
      'btnBorderColor': '#000000',
      'titleTextColor': '#000000',
      'messageTextColor': '#000000',
      'btnTextColor': '#000000',
      'btnBackgroundColor': '#FFFFFF',
      'btnBorderRadius': '4',
      'imageUrl':
          'https://icons.iconarchive.com/icons/treetog/junior/64/camera-icon.png',
      'altText': 'Alternate Image'
    };
    if (kIsWeb) {
      return;
    } else {
      CleverTapPlugin.promptPushPrimer(pushPrimerJSON);
      showToast("Half-Interstitial Push Primer");
    }
  }

  void localAlertPushPrimer() {
    this.setState(() async {
      bool? isPushPermissionEnabled =
          await CleverTapPlugin.getPushNotificationPermissionStatus();
      if (isPushPermissionEnabled == null) return;

      // Check Push Permission status and then call `promptPushPrimer` if not enabled.
      if (!isPushPermissionEnabled) {
        var pushPrimerJSON = {
          'inAppType': 'alert',
          'titleText': 'Get Notified',
          'messageText': 'Enable Notification permission',
          'followDeviceOrientation': true,
          'positiveBtnText': 'Allow',
          'negativeBtnText': 'Cancel',
          'fallbackToSettings': true
        };
        CleverTapPlugin.promptPushPrimer(pushPrimerJSON);
        showToast("Alert Push Primer");
      } else {
        print("Push Permission is already enabled.");
      }
    });
  }

  void syncVariables() {
    CleverTapPlugin.syncVariables();
    showToast("Sync Variables");
    print("PE -> Sync Variables");
  }

  void fetchVariables() async {
    showToast("Fetch Variables");
    bool? success = await CleverTapPlugin.fetchVariables();
    print("PE -> fetchVariables result: " + success.toString());
  }

  void defineVariables() {
    var variables = {
      'flutter_var_string': 'flutter_var_string_value',
      // 'flutter_var_map': {'flutter_var_map_string': 'flutter_var_map_value'},
      'flutter_var_int': 12,
      'flutter_var_float': 6.9,
      'flutter_var_boolean': true
    };
    CleverTapPlugin.defineVariables(variables);
    showToast("Define Variables");
    print("PE -> Define Variables: " + variables.toString());
  }

  void defineFileVariable() {
    CleverTapPlugin.defineFileVariable("folder1.fileVariable");
    showToast("Define File Variable");
    print("PE -> Define File Variables: \'folder1.fileVariable\'");
  }

  void getVariables() async {
    showToast("Get Variables");
    Map<Object?, Object?> variables = await CleverTapPlugin.getVariables();
    print('PE -> getVariables: ' + variables.toString());
  }

  void getVariable() async {
    showToast("Get Variable");
    var variable = await CleverTapPlugin.getVariable('flutter_var_string');
    print('PE -> variable value for key \'flutter_var_string\': ' +
        variable.toString());
  }

  void getFileVariable() async {
    showToast("Get File Variable");
    var variable = await CleverTapPlugin.getVariable('folder1.fileVariable');
    print('PE -> variable value for key \'folder1.fileVariable\': ' +
        variable.toString());
  }

  void onVariablesChanged() {
    showToast("onVariablesChanged");
    CleverTapPlugin.onVariablesChanged((variables) {
      print("PE -> onVariablesChanged: " + variables.toString());
    });
  }

  void onOneTimeVariablesChanged() {
    showToast("onOneTimeVariablesChanged");
    CleverTapPlugin.onOneTimeVariablesChanged((variables) {
      print("PE -> onOneTimeVariablesChanged: " + variables.toString());
    });
  }

  void onValueChanged() {
    showToast("onValueChanged");
    CleverTapPlugin.onValueChanged('flutter_var_string', (variable) {
      print("PE -> onValueChanged: " + variable.toString());
    });
  }

  void onVariablesChangedAndNoDownloadsPending() {
    showToast("onVariablesChangedAndNoDownloadsPending");
    CleverTapPlugin.onVariablesChangedAndNoDownloadsPending((variable) {
      print("PE -> onVariablesChangedAndNoDownloadsPending: " +
          variable.toString());
    });
  }

  void onceVariablesChangedAndNoDownloadsPending() {
    showToast("onceVariablesChangedAndNoDownloadsPending");
    CleverTapPlugin.onceVariablesChangedAndNoDownloadsPending((variable) {
      print("PE -> onceVariablesChangedAndNoDownloadsPending: " +
          variable.toString());
    });
  }

  void onFileChanged() {
    showToast("onFileValueChanged");
    CleverTapPlugin.onFileValueChanged('folder1.fileVariable', (variable) {
      print("PE -> onFileValueChanged: " + variable.toString());
    });
  }

  void getVariants() async {
    List? variants = await CleverTapPlugin.getVariants();
    if (variants == null || variants.isEmpty) {
      showToast("No A/B test variants found");
      print("PE -> getVariants: No variants assigned");
    } else {
      showToast("${variants.length} variant(s) found, check console");
      print("PE -> getVariants: " + variants.toString());
    }
  }

  void handleDeeplink(Map<String, dynamic> notificationPayload) {
    // Custom key-value pair set on the CleverTap campaign (same key on both platforms).
    var type = notificationPayload["type"]?.toString();

    // Notification title/message live under different keys per platform:
    //   Android (FCM data payload): "nt" (title) / "nm" (message)
    //   iOS (APNs): aps.alert.title / aps.alert.body
    String? title = notificationPayload["nt"]?.toString();
    String? message = notificationPayload["nm"]?.toString();
    if (title == null && message == null) {
      final aps = notificationPayload["aps"];
      if (aps is Map) {
        final alert = aps["alert"];
        if (alert is Map) {
          title = alert["title"]?.toString();
          message = alert["body"]?.toString();
        } else if (alert is String) {
          message = alert;
        }
      }
    }

    // Deep link URL is "wzrk_dl" on both Android and iOS.
    final deepLink = notificationPayload["wzrk_dl"]?.toString();

    if (type != null || deepLink != null) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (context) => DeepLinkPage(
                    type: type ?? "",
                    title: title ?? "",
                    message: message ?? "",
                    deepLink: deepLink ?? "",
                  )));
    }

    print(
        "_handleKilledStateNotificationInteraction => Type: $type, Title: $title, Message: $message, DeepLink: $deepLink");
  }

  void fetchInApps() {
    showToast("Fetch Client Side In-Apps");
    this.setState(() async {
      bool? success = await CleverTapPlugin.fetchInApps();
      print("fetchInApps result: " + success.toString());
    });
  }

  void clearInAppResources() {
    var expiredOnly = false;
    CleverTapPlugin.clearInAppResources(expiredOnly);
    showToast("Clear In-App Resources");
  }

  void clearExpiredInAppResources() {
    var expiredOnly = true;
    CleverTapPlugin.clearInAppResources(expiredOnly);
    showToast("Clear In-App Resources");
  }
}
