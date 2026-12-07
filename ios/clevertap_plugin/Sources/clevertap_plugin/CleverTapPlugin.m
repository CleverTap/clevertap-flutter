
#import <UserNotifications/UserNotifications.h>

#if __has_include(<CleverTapSDK/CleverTap.h>)
#import <CleverTapSDK/CleverTap.h>
#else
#import "CleverTap.h"
#endif

#if __has_include(<CleverTapSDK/CleverTapInstanceConfig.h>)
#import <CleverTapSDK/CleverTapInstanceConfig.h>
#else
#import "CleverTapInstanceConfig.h"
#endif

#import "CleverTapPlugin.h"
#import "CleverTapPluginInstanceConfigRequest.h"
#import "CleverTapPluginInstanceDelegate.h"
#import "CleverTapPluginLaunchConfig.h"
#import "CleverTapPlugin+Internal.h"

#if __has_include(<CleverTapSDK/CleverTap+Inbox.h>)
#import <CleverTapSDK/CleverTap+Inbox.h>
#else
#import "CleverTap+Inbox.h"
#endif

#if __has_include(<CleverTapSDK/CleverTapUTMDetail.h>)
#import <CleverTapSDK/CleverTapUTMDetail.h>
#else
#import "CleverTapUTMDetail.h"
#endif

#if __has_include(<CleverTapSDK/CleverTapEventDetail.h>)
#import <CleverTapSDK/CleverTapEventDetail.h>
#else
#import "CleverTapEventDetail.h"
#endif

#if __has_include(<CleverTapSDK/CleverTapSyncDelegate.h>)
#import <CleverTapSDK/CleverTapSyncDelegate.h>
#else
#import "CleverTapSyncDelegate.h"
#endif

#if __has_include(<CleverTapSDK/CleverTap+DisplayUnit.h>)
#import <CleverTapSDK/CleverTap+DisplayUnit.h>
#else
#import "CleverTap+DisplayUnit.h"
#endif

#if __has_include(<CleverTapSDK/CleverTap+FeatureFlags.h>)
#import <CleverTapSDK/CleverTap+FeatureFlags.h>
#else
#import "CleverTap+FeatureFlags.h"
#endif

#if __has_include(<CleverTapSDK/CleverTap+ProductConfig.h>)
#import <CleverTapSDK/CleverTap+ProductConfig.h>
#else
#import "CleverTap+ProductConfig.h"
#endif

#if __has_include(<CleverTapSDK/CleverTapPushNotificationDelegate.h>)
#import <CleverTapSDK/CleverTapPushNotificationDelegate.h>
#else
#import "CleverTapPushNotificationDelegate.h"
#endif

#if __has_include(<CleverTapSDK/CleverTapInAppNotificationDelegate.h>)
#import <CleverTapSDK/CleverTapInAppNotificationDelegate.h>
#else
#import "CleverTapInAppNotificationDelegate.h"
#endif

#if __has_include(<CleverTapSDK/CleverTap+InAppNotifications.h>)
#import <CleverTapSDK/CleverTap+InAppNotifications.h>
#else
#import "CleverTap+InAppNotifications.h"
#endif

#if __has_include(<CleverTapSDK/CleverTap+PushPermission.h>)
#import <CleverTapSDK/CleverTap+PushPermission.h>
#else
#import "CleverTap+PushPermission.h"
#endif

#if __has_include(<CleverTapSDK/CTLocalInApp.h>)
#import <CleverTapSDK/CTLocalInApp.h>
#else
#import "CTLocalInApp.h"
#endif

#if __has_include(<CleverTapSDK/CleverTap+CTVar.h>)
#import <CleverTapSDK/CleverTap+CTVar.h>
#else
#import "CleverTap+CTVar.h"
#endif

#if __has_include(<CleverTapSDK/CTVar.h>)
#import <CleverTapSDK/CTVar.h>
#else
#import "CTVar.h"
#endif

#if __has_include(<CleverTapSDK/CTTemplateContext.h>)
#import <CleverTapSDK/CTTemplateContext.h>
#else
#import "CTTemplateContext.h"
#endif

@interface CleverTapPlugin () <CleverTapInboxViewControllerDelegate>

@property (strong, nonatomic) FlutterMethodChannel *dartToNativeMethodChannel;
@property (strong, nonatomic) FlutterMethodChannel *nativeToDartMethodChannel;
// Every account's variables: account ID -> (name -> CTVar). See storeVariable:named:forAccount:.
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, CTVar *> *> *variablesByAccount;
// Account lookup state (see resolveInstance:). Main queue only: every caller is a method-channel
// handler or init, and Flutter runs both on the main thread.
@property(nonatomic, strong, nullable) CleverTap *defaultInstance;
@property(nonatomic, strong) NSMutableSet<NSString *> *wiredAccountIds;
// Each account's SDK delegate. The SDK holds delegates weakly, so this dictionary is what keeps
// them alive for the app's lifetime. Main queue only, like the other registry state.
@property(nonatomic, strong) NSMutableDictionary<NSString *, CleverTapPluginInstanceDelegate *> *instanceDelegates;
// Remembered from Dart's setLibrary, so accounts wired later report the wrapper version too.
@property(nonatomic, copy, nullable) NSString *libraryName;
@property(nonatomic, assign) int libraryVersion;

@end

static NSDateFormatter *dateFormatter;

/// createInstance error codes, the same as the React Native SDK and the Android side. Apps can
/// switch on PlatformException.code, so these strings must never change.
/// EINVALID: the config is unacceptable. ECREATE: the SDK could not create the account.
static NSString *const kCleverTapErrorCodeInvalidConfig = @"EINVALID";
static NSString *const kCleverTapErrorCodeCreateFailed = @"ECREATE";

@implementation CleverTapPlugin

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    
    CleverTapPlugin.sharedInstance.dartToNativeMethodChannel = [FlutterMethodChannel methodChannelWithName:@"clevertap_plugin/dart_to_native" binaryMessenger:[registrar messenger]];
    [registrar addMethodCallDelegate:CleverTapPlugin.sharedInstance channel:CleverTapPlugin.sharedInstance.dartToNativeMethodChannel];
    
    CleverTapPlugin.sharedInstance.nativeToDartMethodChannel = [FlutterMethodChannel methodChannelWithName:@"clevertap_plugin/native_to_dart" binaryMessenger:[registrar messenger]];
}

+ (instancetype)sharedInstance {
    
    static CleverTapPlugin *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[CleverTapPlugin alloc] init];
    });
    return sharedInstance;
}

- (void)dealloc {
    
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (instancetype)init {
    
    self = [super init];
    if (self) {
        self.variablesByAccount = [NSMutableDictionary dictionary];
        self.wiredAccountIds = [NSMutableSet set];
        self.instanceDelegates = [NSMutableDictionary dictionary];
        // Resolving the default account wires it, which sets its delegates (resolveInstance:).
        [self resolveInstance:nil];
        [self addObservers];
    }
    return self;
}

/// Finds the CleverTap instance for an account.
/// accountId == nil: the default slot (the Info.plist account).
/// accountId != nil: that account's instance, or nil after ONE warning naming the ID.
/// We keep no map of instances: the SDK has one, so a copy here could only drift. (getGlobalInstance:
/// can also rebuild an account from its archived config, but only while the SDK has no instance at
/// all; with an Info.plist account the default always exists first.)
- (nullable CleverTap *)resolveInstance:(nullable NSString *)accountId {
    if (![NSThread isMainThread]) {
        // Never expected: the state below is main-queue only. Log loudly, do not crash the app.
        NSLog(@"CleverTapFlutter: resolveInstance: called off the main thread, please report this.");
    }
    CleverTap *instance;
    if (accountId == nil) {
        // Saved only when found, so a missing Info.plist account is looked up again next time.
        if (self.defaultInstance == nil) {
            self.defaultInstance = [CleverTap sharedInstance];
        }
        instance = self.defaultInstance;
    } else {
        instance = [CleverTap getGlobalInstance:accountId];
    }
    if (instance == nil) {
        if (accountId == nil) {
            NSLog(@"CleverTapFlutter: CleverTap default instance not found. Add CleverTapAccountID and CleverTapToken to Info.plist.");
        } else {
            NSLog(@"CleverTapFlutter: CleverTap instance not found for accountId: %@. Call ignored. Check the ID, and create the instance before using it.", accountId);
        }
        return nil;
    }
    NSString *key = instance.config.accountId;
    if (key != nil && ![self.wiredAccountIds containsObject:key]) {
        [self.wiredAccountIds addObject:key];
        if (self.libraryName != nil) {
            [instance setLibrary:self.libraryName];
            [instance setCustomSdkVersion:self.libraryName version:self.libraryVersion];
        }
        // The account's own delegate, so its events reach Dart tagged with its ID. Kept in the
        // dictionary because the SDK holds delegates weakly.
        CleverTapPluginInstanceDelegate *delegate = [[CleverTapPluginInstanceDelegate alloc] initWithAccountId:key];
        self.instanceDelegates[key] = delegate;
        [delegate attachToInstance:instance];
    }
    return instance;
}

/// The default account's ID. Looks again while none is known: an app may set its credentials in
/// code after the plugin started, so init found no default. Example: GeneratedPluginRegistrant,
/// then [CleverTap setCredentialsWithAccountID:@"ACC-A" ...]. Saved only at init, ACC-A's events
/// went out with isDefault = NO and Dart dropped them. Main queue only (like resolveInstance:).
/// Logs nothing here: it runs for every event. While there are no credentials the SDK returns nil
/// and logs that only once.
- (nullable NSString *)currentDefaultAccountId {
    if (self.defaultInstance == nil && [CleverTap sharedInstance] != nil) {
        [self resolveInstance:nil]; // saves and wires it: delegates, library stamp
    }
    return self.defaultInstance.config.accountId;
}

/// Any account's instance: the default if there is one, else any account this plugin wired. For
/// isCleverTapNotification:, which looks only at key prefixes (W$, wzrk_), so every account gives
/// the same answer (iOS SDK 7.9.0 CleverTap.m:1669). Example: no Info.plist account, B from a
/// launch config: B answers, where the default (nil) said NO and a launch push was missed.
/// Main queue only (reads wiredAccountIds).
- (nullable CleverTap *)anyInstance {
    CleverTap *instance = [CleverTap sharedInstance];
    if (instance != nil) {
        return instance;
    }
    for (NSString *accountId in self.wiredAccountIds) {
        instance = [CleverTap getGlobalInstance:accountId];
        if (instance != nil) {
            return instance;
        }
    }
    return nil;
}

/// The accountId a CleverTapInstance (handle) call sends, or nil for a static call. Anything that
/// is not a non-empty string counts as absent (the default account, as before).
- (nullable NSString *)handleAccountIdOfCall:(FlutterMethodCall *)call {
    if (![call.arguments isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    id accountId = call.arguments[@"accountId"];
    return ([accountId isKindOfClass:[NSString class]] && [accountId length] > 0) ? accountId : nil;
}

/// The instance a call addresses. A static call (no accountId): [CleverTap sharedInstance], exactly
/// as before. A handle call: that account, or nil after the registry's warning; never the default.
- (nullable CleverTap *)instanceForCall:(FlutterMethodCall *)call {
    NSString *accountId = [self handleAccountIdOfCall:call];
    if (accountId == nil) {
        [self currentDefaultAccountId]; // wires a default whose credentials were set after init
        return [CleverTap sharedInstance];
    }
    return [self resolveInstance:accountId];
}

/// For a call that returns a value. A handle call whose account does not exist is answered here
/// with an error naming the account, and this returns YES: the caller stops. A static call is never
/// answered here (it returns NO), so it keeps its old answer, for example nil or 0.
- (BOOL)answeredMissingAccountOfCall:(FlutterMethodCall *)call instance:(nullable CleverTap *)instance result:(FlutterResult)result {
    NSString *accountId = [self handleAccountIdOfCall:call];
    if (instance != nil || accountId == nil) {
        return NO;
    }
    result([FlutterError errorWithCode:@"DartToNative"
                               message:[NSString stringWithFormat:@"CleverTap instance not found for accountId: %@", accountId]
                               details:nil]);
    return YES;
}

/// For a call that answers Dart from inside an SDK callback block. Like
/// answeredMissingAccountOfCall:, and a static call with no default account is answered too, with
/// Android's error. Why: [nil fetchInApps:^{...}] does nothing, so the block that answers Dart never
/// ran and `await CleverTapPlugin.fetchInApps()` waited forever. Example: no Info.plist account,
/// only launch account B: the static call fails at once; it is never sent to B.
- (BOOL)answeredMissingInstanceOfCall:(FlutterMethodCall *)call instance:(nullable CleverTap *)instance result:(FlutterResult)result {
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return YES;
    }
    if (instance != nil) {
        return NO;
    }
    result([FlutterError errorWithCode:@"DartToNative" message:@"CleverTap Instance is not initialized" details:nil]);
    return YES;
}

/// The value of a method whose static call sends one bare value instead of a dictionary. A handle
/// call must also send its accountId, so it sends {value, accountId}. Example: setLocale sends
/// @"en_US" from CleverTapPlugin and {value: @"en_US", accountId: @"B"} from a handle.
- (nullable id)scalarArgumentOfCall:(FlutterMethodCall *)call {
    if ([call.arguments isKindOfClass:[NSDictionary class]]) {
        return call.arguments[@"value"];
    }
    return call.arguments;
}

- (void)applicationDidLaunchWithOptions:(NSDictionary *)options {

    NSDictionary *notification = [options valueForKey:UIApplicationLaunchOptionsRemoteNotificationKey];
    if (notification && notification[@"wzrk_dl"]) {
        self.launchDeepLink = notification[@"wzrk_dl"];
        NSLog(@"CleverTapFlutter: setting launch deeplink: %@", self.launchDeepLink);
    }
    if (notification && [[self anyInstance] isCleverTapNotification:notification]) {
        self.launchNotification = notification;
    }
}

- (void)applicationDidLaunchWithOptions:(NSDictionary *)options launchConfigs:(NSArray<CleverTapPluginLaunchConfig *> *)launchConfigs {
    if (![NSThread isMainThread]) {
        // The SDK's account map has no lock, and resolveInstance: is main-queue only. Moving the
        // work to main keeps one object per account, but a tap that opened the app may be missed.
        NSLog(@"CleverTapFlutter: applicationDidLaunchWithOptions:launchConfigs: must be called on the main thread, in didFinishLaunchingWithOptions. Moving it to the main thread.");
        dispatch_async(dispatch_get_main_queue(), ^{
            [self applicationDidLaunchWithOptions:options launchConfigs:launchConfigs];
        });
        return;
    }
    // The default account, wired at init or once its credentials exist (currentDefaultAccountId).
    NSString *defaultAccountId = [self currentDefaultAccountId];
    for (id item in launchConfigs) {
        if (![item isKindOfClass:[CleverTapPluginLaunchConfig class]]) {
            NSLog(@"CleverTapFlutter: a launch config is not a CleverTapPluginLaunchConfig; skipped.");
            continue;
        }
        CleverTapPluginLaunchConfig *launchConfig = item;
        NSString *accountId = launchConfig.config.accountId;
        if (accountId.length == 0) {
            NSLog(@"CleverTapFlutter: a launch config has no account ID; skipped.");
            continue;
        }
        if ([accountId isEqualToString:defaultAccountId]) {
            NSLog(@"CleverTapFlutter: launch config %@ is the default account (Info.plist), which already exists; skipped.", accountId);
            continue;
        }
        // Creation can throw: custom template producers run inside it, and a duplicate template
        // name raises. One bad account must not crash app launch or stop the others.
        @try {
            if (launchConfig.cleverTapID != nil && !launchConfig.config.useCustomCleverTapId) {
                NSLog(@"CleverTapFlutter: launch config %@ has a CleverTap ID but useCustomCleverTapId is NO; the SDK will ignore the ID.", accountId);
            }
            CleverTap *instance = launchConfig.cleverTapID != nil
                ? [CleverTap instanceWithConfig:launchConfig.config andCleverTapID:launchConfig.cleverTapID]
                : [CleverTap instanceWithConfig:launchConfig.config];
            if (instance == nil) {
                NSLog(@"CleverTapFlutter: launch config %@: the SDK created no instance.", accountId);
                continue;
            }
            // Delegate and library stamp, exactly as for a Dart createInstance.
            [self resolveInstance:accountId];
        } @catch (NSException *exception) {
            NSLog(@"CleverTapFlutter: launch config %@ could not be created; the other accounts continue: %@", accountId, exception);
        }
    }
    [self applicationDidLaunchWithOptions:options];
}

- (void)sceneWillConnectWithOptions:(UISceneConnectionOptions *)connectionOptions API_AVAILABLE(ios(13.0)) {

    if (@available(iOS 13.0, *)) {
        UNNotificationResponse *response = connectionOptions.notificationResponse;
        if (response) {
            NSDictionary *userInfo = response.notification.request.content.userInfo;
            if (userInfo && userInfo[@"wzrk_dl"]) {
                self.launchDeepLink = userInfo[@"wzrk_dl"];
                NSLog(@"CleverTapFlutter: setting launch deeplink (scene): %@", self.launchDeepLink);
            }
            if (userInfo && [[self anyInstance] isCleverTapNotification:userInfo]) {
                self.launchNotification = userInfo;
            }
        }
    }
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
    
    if ([@"getPlatformVersion" isEqualToString:call.method])
        result([@"iOS " stringByAppendingString:[[UIDevice currentDevice] systemVersion]]);
    else if ([@"recordEvent" isEqualToString:call.method])
        [self recordEvent:call withResult:result];
    else if ([@"setDebugLevel" isEqualToString:call.method])
        [self setDebugLog:call withResult:result];
    else if ([@"profileSet" isEqualToString:call.method])
        [self profileSet:call withResult:result];
    else if ([@"recordChargedEvent" isEqualToString:call.method])
        [self recordChargedEvent:call withResult:result];
    else if ([@"initializeInbox" isEqualToString:call.method])
        [self initializeInbox:call withResult:result];
    else if ([@"showInbox" isEqualToString:call.method])
        [self showInbox:call withResult:result];
    else if ([@"onUserLogin" isEqualToString:call.method])
        [self onUserLogin:call withResult:result];
    else if ([@"setPushToken" isEqualToString:call.method])
        [self setPushTokenAsString:call withResult:result];
    else if ([@"registerForPush" isEqualToString:call.method])
        [self registerForPush:call withResult:result];
    else if ([@"enablePersonalization" isEqualToString:call.method])
        [self enablePersonalization:call withResult:result];
    else if ([@"disablePersonalization" isEqualToString:call.method])
        [self disablePersonalization:call withResult:result];
    else if ([@"recordScreenView" isEqualToString:call.method])
        [self recordScreenView:call withResult:result];
    else if ([@"setOptOut" isEqualToString:call.method])
        [self setOptOut:call withResult:result];
    else if ([@"setOffline" isEqualToString:call.method])
        [self setOffline:call withResult:result];
    else if ([@"enableDeviceNetworkInfoReporting" isEqualToString:call.method])
        [self enableDeviceNetworkInfoReporting:call withResult:result];
    else if ([@"eventGetFirstTime" isEqualToString:call.method])
        [self eventGetFirstTime:call withResult:result];
    else if ([@"eventGetLastTime" isEqualToString:call.method])
        [self eventGetLastTime:call withResult:result];
    else if ([@"eventGetOccurrences" isEqualToString:call.method])
        [self eventGetOccurrences:call withResult:result];
    else if ([@"eventGetDetail" isEqualToString:call.method])
        [self eventGetDetail:call withResult:result];
    else if ([@"getEventHistory" isEqualToString:call.method])
        [self getEventHistory:call withResult:result];
    else if ([@"setLocation" isEqualToString:call.method])
        [self setLocation:call withResult:result];
    else if ([@"profileGetCleverTapAttributionIdentifier" isEqualToString:call.method])
        [self profileGetCleverTapAttributionIdentifier:call withResult:result];
    else if ([@"profileGetCleverTapID" isEqualToString:call.method])
        [self profileGetCleverTapID:call withResult:result];
    else if ([@"getCleverTapID" isEqualToString:call.method])
        [self getCleverTapID:call withResult:result];
    else if ([@"profileGetProperty" isEqualToString:call.method])
        [self profileGetProperty:call withResult:result];
    else if ([@"profileRemoveValueForKey" isEqualToString:call.method])
        [self profileRemoveValueForKey:call withResult:result];
    else if ([@"profileSetMultiValues" isEqualToString:call.method])
        [self profileSetMultiValues:call withResult:result];
    else if ([@"profileAddMultiValue" isEqualToString:call.method])
        [self profileAddMultiValue:call withResult:result];
    else if ([@"profileAddMultiValues" isEqualToString:call.method])
        [self profileAddMultiValues:call withResult:result];
    else if ([@"profileRemoveMultiValue" isEqualToString:call.method])
        [self profileRemoveMultiValue:call withResult:result];
    else if ([@"profileRemoveMultiValues" isEqualToString:call.method])
        [self profileRemoveMultiValues:call withResult:result];
    else if ([@"profileIncrementValue" isEqualToString:call.method])
        [self profileIncrementValue:call withResult:result];
    else if ([@"profileDecrementValue" isEqualToString:call.method])
        [self profileDecrementValue:call withResult:result];
    else if ([@"pushInstallReferrer" isEqualToString:call.method])
        [self pushInstallReferrer:call withResult:result];
    else if ([@"sessionGetTimeElapsed" isEqualToString:call.method])
        [self sessionGetTimeElapsed:call withResult:result];
    else if ([@"sessionGetTotalVisits" isEqualToString:call.method])
        [self sessionGetTotalVisits:call withResult:result];
    else if ([@"sessionGetScreenCount" isEqualToString:call.method])
        [self sessionGetScreenCount:call withResult:result];
    else if ([@"sessionGetPreviousVisitTime" isEqualToString:call.method])
        [self sessionGetPreviousVisitTime:call withResult:result];
    else if ([@"sessionGetUTMDetails" isEqualToString:call.method])
        [self sessionGetUTMDetails:call withResult:result];
    else if ([@"suspendInAppNotifications" isEqualToString:call.method])
        [self suspendInAppNotifications:call withResult:result];
    else if ([@"discardInAppNotifications" isEqualToString:call.method])
        [self discardInAppNotifications:call withResult:result];
    else if ([@"resumeInAppNotifications" isEqualToString:call.method])
        [self resumeInAppNotifications:call withResult:result];
    else if ([@"dismissPipInApp" isEqualToString:call.method])
        [self dismissPipInApp:call withResult:result];
    else if ([@"fetchInbox" isEqualToString:call.method])
        [self fetchInbox:call withResult:result];
    else if ([@"fetchInboxWithCallback" isEqualToString:call.method])
        [self fetchInboxWithCallback:call withResult:result];
    else if ([@"getInboxMessageCount" isEqualToString:call.method])
        [self getInboxMessageCount:call withResult:result];
    else if ([@"getInboxMessageUnreadCount" isEqualToString:call.method])
        [self getInboxMessageUnreadCount:call withResult:result];
    else if ([@"getAllInboxMessages" isEqualToString:call.method])
        [self getAllInboxMessages:call withResult:result];
    else if ([@"getUnreadInboxMessages" isEqualToString:call.method])
        [self getUnreadInboxMessages:call withResult:result];
    else if ([@"getInboxMessageForId" isEqualToString:call.method])
        [self getInboxMessageForId:call withResult:result];
    else if ([@"deleteInboxMessageForId" isEqualToString:call.method])
        [self deleteInboxMessageForId:call withResult:result];
    else if ([@"markReadInboxMessageForId" isEqualToString:call.method])
        [self markReadInboxMessageForId:call withResult:result];
    else if ([@"markReadInboxMessagesForIds" isEqualToString:call.method])
        [self markReadInboxMessagesForIds:call withResult:result];
    else if ([@"deleteInboxMessagesForIds" isEqualToString:call.method])
        [self deleteInboxMessagesForIds:call withResult:result];
    else if ([@"dismissInbox" isEqualToString:call.method])
        [self dismissInbox:call withResult:result];
    else if ([@"pushInboxNotificationClickedEventForId" isEqualToString:call.method])
        [self pushInboxNotificationClickedEventForId:call withResult:result];
    else if ([@"pushInboxNotificationViewedEventForId" isEqualToString:call.method])
        [self pushInboxNotificationViewedEventForId:call withResult:result];
    else if ([@"getInitialUrl" isEqualToString:call.method])
        [self getInitialUrl:call result:result];
    else if ([@"getAllDisplayUnits" isEqualToString:call.method])
        [self getAllDisplayUnits:call withResult:result];
    else if ([@"getDisplayUnitForId" isEqualToString:call.method])
        [self getDisplayUnitForId:call withResult:result];
    else if ([@"pushDisplayUnitViewedEvent" isEqualToString:call.method])
        [self pushDisplayUnitViewedEvent:call withResult:result];
    else if ([@"pushDisplayUnitClickedEvent" isEqualToString:call.method])
        [self pushDisplayUnitClickedEvent:call withResult:result];
    else if ([@"pushDisplayUnitElementClickedEvent" isEqualToString:call.method])
        [self pushDisplayUnitElementClickedEvent:call withResult:result];
    else if ([@"pushDisplayUnitElementViewedEvent" isEqualToString:call.method])
        [self pushDisplayUnitElementViewedEvent:call withResult:result];
    else if ([@"fetchNativeDisplayMeta" isEqualToString:call.method])
        [self fetchNativeDisplayMeta:call withResult:result];
    else if ([@"fetch" isEqualToString:call.method])
        [self fetch:call withResult:result];
    else if ([@"fetchWithMinimumFetchIntervalInSeconds" isEqualToString:call.method])
        [self fetchWithMinimumFetchIntervalInSeconds:call withResult:result];
    else if ([@"setMinimumFetchIntervalInSeconds" isEqualToString:call.method])
        [self setMinimumFetchIntervalInSeconds:call withResult:result];
    else if ([@"activate" isEqualToString:call.method])
        [self activate:call withResult:result];
    else if ([@"fetchAndActivate" isEqualToString:call.method])
        [self fetchAndActivate:call withResult:result];
    else if ([@"setDefaultsMap" isEqualToString:call.method])
        [self setDefaultsMap:call withResult:result];
    else if ([@"getLastFetchTimeStampInMillis" isEqualToString:call.method])
        [self getLastFetchTimeStampInMillis:call withResult:result];
    else if ([@"getBoolean" isEqualToString:call.method])
        [self getBoolean:call withResult:result];
    else if ([@"getString" isEqualToString:call.method])
        [self getString:call withResult:result];
    else if ([@"getLong" isEqualToString:call.method])
        [self getLong:call withResult:result];
    else if ([@"getDouble" isEqualToString:call.method])
        [self getDouble:call withResult:result];
    else if ([@"getFeatureFlag" isEqualToString:call.method])
        [self getFeatureFlag:call withResult:result];
    else if ([@"pushNotificationViewedEvent" isEqualToString:call.method])
        [self pushNotificationViewedEvent:call withResult:result];
    else if ([@"pushNotificationClickedEvent" isEqualToString:call.method])
        [self pushNotificationClickedEvent:call withResult:result];
    else if ([@"createNotification" isEqualToString:call.method])
        result(nil);
    else if ([@"processPushNotification" isEqualToString:call.method])
        result(nil);
    else if ([@"createNotificationChannel" isEqualToString:call.method])
        result(nil);
    else if ([@"createNotificationChannelWithSound" isEqualToString:call.method])
        result(nil);
    else if ([@"createNotificationChannelWithGroupId" isEqualToString:call.method])
        result(nil);
    else if ([@"createNotificationChannelWithGroupIdAndSound" isEqualToString:call.method])
        result(nil);
    else if ([@"createNotificationChannelGroup" isEqualToString:call.method])
        result(nil);
    else if ([@"deleteNotificationChannel" isEqualToString:call.method])
        result(nil);
    else if ([@"pushRegistrationToken" isEqualToString:call.method])
        result(nil);
    else if ([@"setLibrary" isEqualToString:call.method])
        [self setLibrary:call withResult:result];
    else if ([@"createInstance" isEqualToString:call.method])
        [self createInstance:call withResult:result];
    else if ([@"getDefaultAccountId" isEqualToString:call.method])
        result([self resolveInstance:nil].config.accountId);
    else if ([@"promptPushPrimer" isEqualToString:call.method])
        [self promptPushPrimer:call withResult:result];
    else if ([@"promptForPushNotification" isEqualToString:call.method])
        [self promptForPushNotification:call withResult:result];
    else if ([@"getPushNotificationPermissionStatus" isEqualToString:call.method])
        [self getPushNotificationPermissionStatus:call withResult:result];
    else if ([@"syncVariables" isEqualToString:call.method])
        [self syncVariables:call withResult:result];
    else if ([@"syncVariablesinProd" isEqualToString:call.method])
        [self syncVariablesinProd:call withResult:result];
    else if ([@"fetchVariables" isEqualToString:call.method])
        [self fetchVariables:call withResult:result];
    else if ([@"defineVariables" isEqualToString:call.method])
        [self defineVariables:call withResult:result];
    else if ([@"defineFileVariable" isEqualToString:call.method])
        [self defineFileVariable:call withResult:result];
    else if ([@"getVariables" isEqualToString:call.method])
        [self getVariables:call withResult:result];
    else if ([@"getVariable" isEqualToString:call.method])
        [self getVariable:call withResult:result];
    else if ([@"onVariablesChanged" isEqualToString:call.method])
        [self onVariablesChanged:call withResult:result];
    else if ([@"onOneTimeVariablesChanged" isEqualToString:call.method])
        [self onOneTimeVariablesChanged:call withResult:result];
    else if ([@"onVariablesChangedAndNoDownloadsPending" isEqualToString:call.method])
        [self onVariablesChangedAndNoDownloadsPending:call withResult:result];
    else if ([@"onceVariablesChangedAndNoDownloadsPending" isEqualToString:call.method])
        [self onceVariablesChangedAndNoDownloadsPending:call withResult:result];
    else if ([@"onFileValueChanged" isEqualToString:call.method])
        [self onFileValueChanged:call withResult:result];
    else if ([@"fetchInApps" isEqualToString:call.method])
        [self fetchInApps:call withResult:result];
    else if ([@"clearInAppResources" isEqualToString:call.method])
        [self clearInAppResources:call withResult:result];
    else if ([@"onValueChanged" isEqualToString:call.method])
        [self onValueChanged:call withResult:result];
    else if ([@"setLocale" isEqualToString:call.method])
        [self setLocale:call withResult:result];
    else if ([@"getVariants" isEqualToString:call.method])
        [self getVariants:call withResult:result];
    else if ([@"syncCustomTemplates" isEqualToString:call.method])
        [self syncCustomTemplates:call withResult:result];
    else if ([@"syncCustomTemplatesInProd" isEqualToString:call.method])
        [self syncCustomTemplatesInProd:call withResult:result];
    else if ([@"customTemplateGetBooleanArg" isEqualToString:call.method])
        [self customTemplateGetBooleanArg:call withResult:result];
    else if ([@"customTemplateGetFileArg" isEqualToString:call.method])
        [self customTemplateGetFileArg:call withResult:result];
    else if ([@"customTemplateGetNumberArg" isEqualToString:call.method])
        [self customTemplateGetNumberArg:call withResult:result];
        else if ([@"customTemplateGetObjectArg" isEqualToString:call.method])
        [self customTemplateGetObjectArg:call withResult:result];
    else if ([@"customTemplateGetStringArg" isEqualToString:call.method])
        [self customTemplateGetStringArg:call withResult:result];
    else if ([@"customTemplateRunAction" isEqualToString:call.method])
        [self customTemplateRunAction:call withResult:result];
    else if ([@"customTemplateSetDismissed" isEqualToString:call.method])
        [self customTemplateSetDismissed:call withResult:result];
    else if ([@"customTemplateSetPresented" isEqualToString:call.method])
        [self customTemplateSetPresented:call withResult:result];
    else if ([@"customTemplateContextToString" isEqualToString:call.method])
        [self customTemplateContextToString:call withResult:result];
    else if ([@"getUserEventLog" isEqualToString:call.method])
        [self getUserEventLog:call withResult:result];
    else if ([@"getUserEventLogCount" isEqualToString:call.method])
        [self getUserEventLogCount:call withResult:result];
    else if ([@"getUserEventLogHistory" isEqualToString:call.method])
        [self getUserEventLogHistory:call withResult:result];
    else if ([@"getUserAppLaunchCount" isEqualToString:call.method])
        [self getUserAppLaunchCount:call withResult:result];
    else if ([@"getAppLaunchNotification" isEqualToString:call.method])
        [self getAppLaunchNotification:call withResult:result];
    else if ([@"getUserLastVisitTs" isEqualToString:call.method])
        [self getUserLastVisitTs:call withResult:result];
    else if ([@"unmute" isEqualToString:call.method])
        [self unmute:call withResult:result];
    else
        result(FlutterMethodNotImplemented);
}


- (void)unmute:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance unmute];
    result(nil);
}

#pragma mark - Launch

- (void)getInitialUrl:(FlutterMethodCall*)call result:(FlutterResult)result {
    
    NSString *launchDeepLink = self.launchDeepLink;
    if (launchDeepLink != nil) {
        result(launchDeepLink);
    } else {
        result(nil);
    }
}

- (void)setDebugLog:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    [CleverTap setDebugLevel:[call.arguments[@"debugLevel"] intValue]];
    result(nil);
}

- (void)setPushToken:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    [[CleverTap sharedInstance] setPushToken:call.arguments[@"token"]];
    result(nil);
}

- (void)setPushTokenAsString:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance setPushTokenAsString:call.arguments[@"token"]];
    result(nil);
}

- (void)registerForPush:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    if (@available(iOS 10.0, *)) {
        UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
        [center requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge)
                              completionHandler:^(BOOL granted, NSError * _Nullable error) {
            if (granted) {
                dispatch_async(dispatch_get_main_queue(), ^(void) {
                    [[UIApplication sharedApplication] registerForRemoteNotifications];
                });
            }
        }];
    } else {
        // Fallback on earlier versions
        UIUserNotificationSettings *settings = [UIUserNotificationSettings settingsForTypes:(UIUserNotificationTypeBadge | UIUserNotificationTypeAlert | UIUserNotificationTypeSound) categories:nil];
        [[UIApplication sharedApplication] registerForRemoteNotifications];
        [[UIApplication sharedApplication] registerUserNotificationSettings:settings];
    }
    result(nil);
}

- (void)setLibrary:(FlutterMethodCall*)call withResult:(FlutterResult)result {
    // Remembered even when there is no default account, so accounts created later report it.
    id libName = call.arguments[@"libName"];
    if ([libName isKindOfClass:[NSString class]]) {
        self.libraryName = libName;
        self.libraryVersion = [call.arguments[@"libVersion"] intValue];
    }
    [[CleverTap sharedInstance] setLibrary:call.arguments[@"libName"]];
    [[CleverTap sharedInstance] setCustomSdkVersion:call.arguments[@"libName"] version:[call.arguments[@"libVersion"]intValue]];
    // Accounts wired before this call (launch accounts are wired in didFinishLaunching, before
    // Dart runs) were never stamped: resolveInstance: stamps only once the name is known. The
    // library name is per account in the SDK, so without this B's events went out without "lib".
    if (self.libraryName != nil) {
        NSString *defaultAccountId = [self currentDefaultAccountId];
        for (NSString *accountId in [self.wiredAccountIds allObjects]) {
            if ([accountId isEqualToString:defaultAccountId]) {
                continue; // stamped just above
            }
            CleverTap *instance = [CleverTap getGlobalInstance:accountId];
            [instance setLibrary:self.libraryName];
            [instance setCustomSdkVersion:self.libraryName version:self.libraryVersion];
        }
    }
    // This handler never answered before. Dart does not await setLibrary, so nothing waited, but
    // every method call must be answered once.
    result(nil);
}

#pragma mark - Multi-instance

// "off" -> Off(-1), "info" -> Info(0), "debug" and "verbose" -> Debug(1). iOS has no verbose level.
static CleverTapLogLevel ctLogLevelFromString(NSString *level) {
    if ([level isEqualToString:@"off"]) return CleverTapLogOff;
    if ([level isEqualToString:@"debug"] || [level isEqualToString:@"verbose"]) return CleverTapLogDebug;
    return CleverTapLogInfo;
}

// "none" -> None(0), "medium" -> Medium(1, PII only), "high" -> High(2, all data).
static CleverTapEncryptionLevel ctEncryptionLevelFromString(NSString *level) {
    if ([level isEqualToString:@"medium"]) return CleverTapEncryptionMedium;
    if ([level isEqualToString:@"high"]) return CleverTapEncryptionHigh;
    return CleverTapEncryptionNone;
}

/// Creates an additional CleverTap account. Answers Dart with the account ID, or with an
/// EINVALID / ECREATE error. Every path answers exactly once.
///
/// Example: @{@"accountId": @"ACC-B", @"accountToken": @"TOK-B", @"region": @"eu1"} answers
/// @"ACC-B", and [self resolveInstance:@"ACC-B"] finds the account from then on.
///
/// Calling it again for the same account returns that account and ignores the new config (the SDK
/// keeps the first one for the whole app run). A warning says so.
- (void)createInstance:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    // 1. Check the input before building anything, so a bad config only fails the call.
    NSString *configError = nil;
    CleverTapPluginInstanceConfigRequest *request = [CleverTapPluginInstanceConfigRequest parse:call.arguments error:&configError];
    if (request == nil) {
        result([FlutterError errorWithCode:kCleverTapErrorCodeInvalidConfig
                                   message:[@"createInstance: " stringByAppendingString:configError]
                                   details:nil]);
        return;
    }
    NSString *accountId = request.accountId;

    // 2. Build the SDK config. Region, proxy and spiky proxy can only be set through one of the
    //    four initializers, and none takes a region AND a proxy. So the region wins and the proxy
    //    settings are ignored with a warning (Android applies both). Empty proxy strings count as
    //    "not given".
    BOOL hasProxy = request.proxyDomain.length > 0;
    BOOL hasSpiky = request.spikyProxyDomain.length > 0;
    CleverTapInstanceConfig *config;
    if (request.region != nil) {
        if (hasProxy || hasSpiky) {
            NSLog(@"CleverTapFlutter: createInstance: iOS cannot combine region with proxyDomain/spikyProxyDomain; region applied, proxy settings ignored (Android applies both)");
        }
        config = [[CleverTapInstanceConfig alloc] initWithAccountId:accountId accountToken:request.accountToken accountRegion:request.region];
    } else if (hasProxy && hasSpiky) {
        config = [[CleverTapInstanceConfig alloc] initWithAccountId:accountId accountToken:request.accountToken proxyDomain:request.proxyDomain spikyProxyDomain:request.spikyProxyDomain];
    } else if (hasProxy) {
        config = [[CleverTapInstanceConfig alloc] initWithAccountId:accountId accountToken:request.accountToken proxyDomain:request.proxyDomain];
    } else {
        if (hasSpiky) {
            NSLog(@"CleverTapFlutter: createInstance: spikyProxyDomain requires proxyDomain; ignored");
        }
        config = [[CleverTapInstanceConfig alloc] initWithAccountId:accountId accountToken:request.accountToken];
    }
    // These are writable properties. nil = not given: the config keeps its default.
    if (request.handshakeDomain != nil) config.handshakeDomain = request.handshakeDomain;
    if (request.identityKeys != nil) config.identityKeys = request.identityKeys;
    if (request.logLevel != nil) config.logLevel = ctLogLevelFromString(request.logLevel);
    if (request.analyticsOnly != nil) config.analyticsOnly = request.analyticsOnly.boolValue;
    if (request.enablePersonalization != nil) config.enablePersonalization = request.enablePersonalization.boolValue;
    if (request.disableAppLaunchedEvent != nil) config.disableAppLaunchedEvent = request.disableAppLaunchedEvent.boolValue;
    if (request.encryptionLevel != nil) config.encryptionLevel = ctEncryptionLevelFromString(request.encryptionLevel);
    if (request.encryptionInTransit != nil) config.encryptionInTransitEnabled = request.encryptionInTransit.boolValue;
    if (request.useCustomCleverTapId != nil) config.useCustomCleverTapId = request.useCustomCleverTapId.boolValue;
    if (request.disableIDFV != nil) config.disableIDFV = request.disableIDFV.boolValue;
    if (request.enableFileProtection != nil) config.enableFileProtection = request.enableFileProtection.boolValue;

    BOOL alreadyCreated = [self.wiredAccountIds containsObject:accountId];

    // 3. Creation can throw, not just return nil: custom template producers run inside it, and a
    //    duplicate template name raises CleverTapCustomTemplateException. Uncaught, that would
    //    crash the app. We are on the main thread (Flutter calls this handler there), as the SDK's
    //    unlocked instance map needs.
    CleverTap *instance;
    @try {
        instance = (request.cleverTapId != nil)
            ? [CleverTap instanceWithConfig:config andCleverTapID:request.cleverTapId]
            : [CleverTap instanceWithConfig:config];
    } @catch (NSException *exception) {
        result([FlutterError errorWithCode:kCleverTapErrorCodeCreateFailed
                                   message:[NSString stringWithFormat:@"createInstance failed for accountId %@: %@", accountId, exception.reason]
                                   details:nil]);
        return;
    }
    if (instance == nil) {
        result([FlutterError errorWithCode:kCleverTapErrorCodeCreateFailed
                                   message:[NSString stringWithFormat:@"createInstance failed for accountId %@", accountId]
                                   details:nil]);
        return;
    }
    if (alreadyCreated) {
        NSLog(@"CleverTapFlutter: createInstance: account %@ already exists in this app run; the new config was ignored. Restart the app to apply a new config.", accountId);
    }
    // Stamps the wrapper name and version once per account (resolveInstance:).
    [self resolveInstance:accountId];
    result(accountId);
}


#pragma mark - Personalization

- (void)enablePersonalization:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // On the account's own config: immediate and per account, like Android. The class method only
    // saves a setting that the SDK reads when it creates the default instance (the next launch).
    instance.config.enablePersonalization = YES;
    if ([self handleAccountIdOfCall:call] == nil) {
        // A static call also saves it, so the next launch starts the same as before.
        [CleverTap enablePersonalization];
    }
    result(nil);
}

- (void)disablePersonalization:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // On the account's own config: immediate and per account, like Android. The class method only
    // saves a setting that the SDK reads when it creates the default instance (the next launch).
    instance.config.enablePersonalization = NO;
    if ([self handleAccountIdOfCall:call] == nil) {
        // A static call also saves it, so the next launch starts the same as before.
        [CleverTap disablePersonalization];
    }
    result(nil);
}


#pragma mark - Event API

- (void)recordEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    // A handle call for an unknown account: instanceForCall: returns nil after the registry's
    // warning, the call does nothing and completes (React Native parity), as a static call with no
    // default account already does on iOS.
    [[self instanceForCall:call] recordEvent:call.arguments[@"eventName"] withProps:call.arguments[@"eventData"]];
    result(nil);
}

- (void)recordChargedEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance recordChargedEventWithDetails:call.arguments[@"chargeDetails"] andItems:call.arguments[@"items"]];
    result(nil);
}

- (void)recordScreenView:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance recordScreenView:call.arguments[@"screenName"]];
    result(nil);
}

- (void)profileSet:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    [[self instanceForCall:call] profilePush:call.arguments[@"profile"]];
    result(nil);
}

- (void)onUserLogin:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    [[self instanceForCall:call] onUserLogin:call.arguments[@"profile"]];
    result(nil);
}

- (void)setOptOut:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    BOOL value = [call.arguments[@"value"] boolValue];
    if (call.arguments[@"allowSystemEvents"]) {
        BOOL allowSystemEvents = [call.arguments[@"allowSystemEvents"] boolValue];
        [instance setOptOut:value allowSystemEvents:allowSystemEvents];
    } else {
        [instance setOptOut:value];
    }
    result(nil);
}

- (void)setOffline:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance setOffline:[call.arguments[@"value"] boolValue]];
    result(nil);
}

- (void)enableDeviceNetworkInfoReporting:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance enableDeviceNetworkInfoReporting:[call.arguments[@"value"] boolValue]];
    result(nil);
}

- (void)eventGetFirstTime:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSTimeInterval res = [instance eventGetFirstTime:call.arguments[@"eventName"]];
    result(@(res));
}

- (void)eventGetLastTime:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSTimeInterval res = [instance eventGetLastTime:call.arguments[@"eventName"]];
    result(@(res));
}

- (void)eventGetOccurrences:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    int res = [instance eventGetOccurrences:call.arguments[@"eventName"]];
    result(@(res));
}

- (void)eventGetDetail:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    CleverTapEventDetail *detail = [instance eventGetDetail:call.arguments[@"eventName"]];
    NSDictionary *res = [self _eventDetailToDict:detail];
    result(res);
}

- (void)getEventHistory:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSDictionary *history = [instance userGetEventHistory];
    NSMutableDictionary *res = [NSMutableDictionary new];
    for (NSString *eventName in [history keyEnumerator]) {
        CleverTapEventDetail *detail = history[eventName];
        NSDictionary * _inner = [self _eventDetailToDict:detail];
        res[eventName] = _inner;
    }
    result(res);
}

- (void)getUserEventLog:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    CleverTapEventDetail *detail = [instance getUserEventLog:call.arguments[@"eventName"]];
    NSDictionary *res = [self _eventDetailToDict:detail];
    result(res);
}

- (void)getUserEventLogHistory:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSDictionary *history = [instance getUserEventLogHistory];
    NSMutableDictionary *res = [NSMutableDictionary new];
    for (NSString *eventName in [history keyEnumerator]) {
        CleverTapEventDetail *detail = history[eventName];
        NSDictionary * _inner = [self _eventDetailToDict:detail];
        res[eventName] = _inner;
    }
    result(res);
}

- (void)getUserEventLogCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    int res = [instance getUserEventLogCount:call.arguments[@"eventName"]];
    result(@(res));
}

- (void)setLocation:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    double lat = [call.arguments[@"latitude"] doubleValue];
    double lon = [call.arguments[@"longitude"] doubleValue];
    CLLocationCoordinate2D coordinate = CLLocationCoordinate2DMake(lat,lon);
    [instance setLocation: coordinate];
    result(nil);
}

- (void)profileGetCleverTapAttributionIdentifier:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    result([instance profileGetCleverTapAttributionIdentifier]);
}

- (void)profileGetCleverTapID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    result([instance profileGetCleverTapID]);
}

- (void)getCleverTapID:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    result([instance profileGetCleverTapID]);
}

- (void)profileGetProperty:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    result([instance profileGet:call.arguments[@"propertyName"]]);
}

- (void)profileRemoveValueForKey:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance profileRemoveValueForKey:call.arguments[@"key"]];
    result(nil);
}

- (void)profileSetMultiValues:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance profileSetMultiValues:call.arguments[@"values"] forKey:call.arguments[@"key"]];
    result(nil);
}

- (void)profileAddMultiValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance profileAddMultiValue:call.arguments[@"value"] forKey:call.arguments[@"key"]];
    result(nil);
}

- (void)profileAddMultiValues:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance profileAddMultiValues:call.arguments[@"values"] forKey:call.arguments[@"key"]];
    result(nil);
}

- (void)profileRemoveMultiValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance profileRemoveMultiValue:call.arguments[@"value"] forKey:call.arguments[@"key"]];
    result(nil);
}

- (void)profileRemoveMultiValues:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance profileRemoveMultiValues:call.arguments[@"values"] forKey:call.arguments[@"key"]];
    result(nil);
}

- (void)profileIncrementValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance profileIncrementValueBy:call.arguments[@"value"] forKey:call.arguments[@"key"]];
    result(nil);
}

- (void)profileDecrementValue:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance profileDecrementValueBy:call.arguments[@"value"] forKey:call.arguments[@"key"]];
    result(nil);
}

- (void)pushInstallReferrer:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance pushInstallReferrerSource:call.arguments[@"source"] medium:call.arguments[@"medium"] campaign:call.arguments[@"campaign"]];
    result(nil);
}

- (void)sessionGetTimeElapsed:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSTimeInterval res = [instance sessionGetTimeElapsed];
    result(@(res));
}

- (void)sessionGetTotalVisits:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    int res = [instance userGetTotalVisits];
    result(@(res));
}

- (void)getUserAppLaunchCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }

    int res = [instance getUserAppLaunchCount];
    result(@(res));
}

- (void)getAppLaunchNotification:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    NSMutableDictionary *res = [NSMutableDictionary new];
    BOOL launched = (self.launchNotification != nil);
    res[@"notificationLaunchedApp"] = @(launched);
    if (launched) {
        res[@"notificationPayload"] = self.launchNotification;
    }
    result(res);
}

- (void)sessionGetScreenCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    int res = [instance userGetScreenCount];
    result(@(res));
}

- (void)sessionGetPreviousVisitTime:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSTimeInterval res = [instance userGetPreviousVisitTime];
    result(@(res));
}

- (void)getUserLastVisitTs:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSTimeInterval res = [instance getUserLastVisitTs];
    result(@(res));
}

- (void)sessionGetUTMDetails:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    CleverTapUTMDetail *detail = [instance sessionGetUTMDetails];
    NSDictionary *res = [self _utmDetailToDict:detail];
    result(res);
}

#pragma mark - InApp Notification Controls

- (void)suspendInAppNotifications:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance suspendInAppNotifications];
    result(nil);
}

- (void)discardInAppNotifications:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    NSNumber *dismissInAppIfVisible = call.arguments[@"dismissInAppIfVisible"];
    if (dismissInAppIfVisible != nil) {
        [instance discardInAppNotifications:[dismissInAppIfVisible boolValue]];
    } else {
        [instance discardInAppNotifications];
    }
    result(nil);
}

- (void)resumeInAppNotifications:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance resumeInAppNotifications];
    result(nil);
}

- (void)dismissPipInApp:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance dismissPipInApp];
    result(nil);
}

#pragma mark - InApp Controls

- (void)fetchInApps:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingInstanceOfCall:call instance:instance result:result]) {
        return;
    }
    [instance fetchInApps:^(BOOL success) {
        result(@(success));
    }];
}

- (void)clearInAppResources:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    BOOL expiredOnly = [[self scalarArgumentOfCall:call] boolValue];
    [instance clearInAppResources: expiredOnly];
    result(nil);
}

#pragma mark - Inbox

- (void)pushInboxNotificationViewedEventForId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance recordInboxNotificationViewedEventForID:call.arguments[@"messageId"]];
    result(nil);
}

- (void)pushInboxNotificationClickedEventForId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance recordInboxNotificationClickedEventForID:call.arguments[@"messageId"]];
    result(nil);
}

- (void)markReadInboxMessageForId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance markReadInboxMessageForID:call.arguments[@"messageId"]];
    result(nil);
}

- (void)markReadInboxMessagesForIds:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance markReadInboxMessagesForIDs:call.arguments[@"messageIds"]];
    result(nil);
}

- (void)deleteInboxMessagesForIds:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance deleteInboxMessagesForIDs:call.arguments[@"messageIds"]];
    result(nil);
}

- (void)deleteInboxMessageForId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance deleteInboxMessageForID:call.arguments[@"messageId"]];
    result(nil);
}

- (void)getInboxMessageForId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    CleverTapInboxMessage *message = [instance getInboxMessageForId:call.arguments[@"messageId"]];
    NSDictionary *res = message.json;
    result(res);
}

- (void)getUnreadInboxMessages:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSArray *messages = [instance getUnreadInboxMessages];
    NSArray *results = [self _cleverTapInboxMessagesToArray:messages];
    result(results);
}

- (void)getAllInboxMessages:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSArray *messages = [instance getAllInboxMessages];
    NSArray *results = [self _cleverTapInboxMessagesToArray:messages];
    result(results);
}

- (void)getInboxMessageCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    int res = (int)[instance getInboxMessageCount];
    result(@(res));
}

- (void)getInboxMessageUnreadCount:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    int res = (int)[instance getInboxMessageUnreadCount];
    result(@(res));
}

- (void)initializeInbox:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // Registered on the call's account (main queue): its events carry that account's ID.
    NSString *accountId = instance.config.accountId;

    [instance initializeInboxWithCallback:^(BOOL success) {
        if (success) {
            [self postNotificationWithName:kCleverTapInboxDidInitialize andBody:nil accountId:accountId];
            [instance registerInboxUpdatedBlock:^{
                [self postNotificationWithName:kCleverTapInboxMessagesDidUpdate andBody:nil accountId:accountId];
            }];
        }
    }];
    result(nil);
}

- (void)fetchInbox:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance fetchInboxWithCallback:nil];
    result(nil);
}

- (void)fetchInboxWithCallback:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingInstanceOfCall:call instance:instance result:result]) {
        return;
    }
    [instance fetchInboxWithCallback:^(BOOL success) {
        result(@(success));
    }];
}

- (UIWindow *)ct_keyWindow {

    UIWindow *fallback = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }
        UIWindow *keyWindow = ((UIWindowScene *)scene).keyWindow;
        if (!keyWindow) {
            continue;
        }
        // A backgrounded scene's key window would present off-screen, so only
        // settle for one if no foreground scene turns up.
        if (scene.activationState == UISceneActivationStateForegroundActive) {
            return keyWindow;
        }
        if (!fallback) {
            fallback = keyWindow;
        }
    }
    return fallback;
}

- (void)showInbox:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    NSDictionary *styleConfig = call.arguments[@"styleConfig"];
    if ([styleConfig isKindOfClass:[NSNull class]]) {
        styleConfig = nil;
    }
    CleverTap *instance = [self instanceForCall:call];
    // This inbox's taps go to its own account's delegate, so they carry that account even when
    // another account's inbox is on screen. The plugin itself (the default account) only if the
    // account has no delegate, which the wiring in instanceForCall: should never allow.
    id delegate = self.instanceDelegates[instance.config.accountId ?: @""] ?: self;
    CleverTapInboxViewController *inboxController = [instance newInboxViewControllerWithConfig:[self _dictToInboxStyleConfig:styleConfig ? styleConfig : nil] andDelegate:(id <CleverTapInboxViewControllerDelegate>)delegate];
    if (inboxController) {
        UINavigationController *navigationController = [[UINavigationController alloc] initWithRootViewController:inboxController];
        UIWindow *keyWindow = [self ct_keyWindow];
        UIViewController *mainViewController = keyWindow.rootViewController;
        [mainViewController presentViewController:navigationController animated:YES completion:nil];
    }
    result(nil);
}

- (void)dismissInbox:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance dismissAppInbox];
    result(nil);
}

- (CleverTapInboxStyleConfig*)_dictToInboxStyleConfig: (NSDictionary *)dict {
    
    CleverTapInboxStyleConfig *_config = [CleverTapInboxStyleConfig new];
    NSString *title = [dict valueForKey:@"navBarTitle"];
    if (title) {
        _config.title = title;
    }
    NSString *firstTabTitle = [dict valueForKey:@"firstTabTitle"];
    if (firstTabTitle) {
        _config.firstTabTitle = firstTabTitle;
    }
    NSArray *messageTags = [dict valueForKey:@"tabs"];
    if (messageTags) {
        _config.messageTags = messageTags;
    }
    NSString *backgroundColor = [dict valueForKey:@"inboxBackgroundColor"];
    if (backgroundColor) {
        _config.backgroundColor = [self ct_colorWithHexString:backgroundColor alpha:1.0];
    }
    NSString *navigationBarTintColor = [dict valueForKey:@"navBarColor"];
    if (navigationBarTintColor) {
        _config.navigationBarTintColor = [self ct_colorWithHexString:navigationBarTintColor alpha:1.0];
    }
    NSString *navigationTintColor = [dict valueForKey:@"navBarTitleColor"];
    if (navigationTintColor) {
        _config.navigationTintColor = [self ct_colorWithHexString:navigationTintColor alpha:1.0];
    }
    NSString *tabBackgroundColor = [dict valueForKey:@"tabBackgroundColor"];
    if (tabBackgroundColor) {
        _config.navigationBarTintColor = [self ct_colorWithHexString:tabBackgroundColor alpha:1.0];
    }
    NSString *tabSelectedBgColor = [dict valueForKey:@"tabSelectedBgColor"];
    if (tabSelectedBgColor) {
        _config.tabSelectedBgColor = [self ct_colorWithHexString:tabSelectedBgColor alpha:1.0];
    }
    NSString *tabSelectedTextColor = [dict valueForKey:@"tabSelectedTextColor"];
    if (tabSelectedTextColor) {
        _config.tabSelectedTextColor = [self ct_colorWithHexString:tabSelectedTextColor alpha:1.0];
    }
    NSString *tabUnSelectedTextColor = [dict valueForKey:@"tabUnSelectedTextColor"];
    if (tabUnSelectedTextColor) {
        _config.tabUnSelectedTextColor = [self ct_colorWithHexString:tabUnSelectedTextColor alpha:1.0];
    }
    NSString *noMessageTextColor = [dict valueForKey:@"noMessageTextColor"];
    if (noMessageTextColor) {
        _config.noMessageViewTextColor = [self ct_colorWithHexString:noMessageTextColor alpha:1.0];
    }
    NSString *noMessageText = [dict valueForKey:@"noMessageText"];
    if (noMessageText) {
        _config.noMessageViewText = noMessageText;
    }
    return _config;
}

- (UIColor *)ct_colorWithHexString:(NSString *)string alpha:(CGFloat)alpha {
    
    if (![string isKindOfClass:[NSString class]] || [string length] == 0) {
        return [UIColor colorWithRed:0.0f green:0.0f blue:0.0f alpha:1.0f];
    }
    unsigned int hexint = 0;
    NSScanner *scanner = [NSScanner scannerWithString:string];
    [scanner setCharactersToBeSkipped:[NSCharacterSet
                                       characterSetWithCharactersInString:@"#"]];
    [scanner scanHexInt:&hexint];
    UIColor *color =
    [UIColor colorWithRed:((CGFloat) ((hexint & 0xFF0000) >> 16))/255
                    green:((CGFloat) ((hexint & 0xFF00) >> 8))/255
                     blue:((CGFloat) (hexint & 0xFF))/255
                    alpha:alpha];
    return color;
}


#pragma mark - Native Display

- (void)getAllDisplayUnits:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    NSArray<CleverTapDisplayUnit *> *displayUnits = [instance getAllDisplayUnits];
    NSArray *results = [self _cleverTapDisplayUnitToArray:displayUnits];
    result(results);
}

- (void)getDisplayUnitForId:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    
    CleverTapDisplayUnit *unit = [instance getDisplayUnitForID:call.arguments[@"unitId"]];
    NSDictionary *res = unit.json;
    result(res);
}

- (void)pushDisplayUnitViewedEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance recordDisplayUnitViewedEventForID:call.arguments[@"unitId"]];
    result(nil);
}

- (void)pushDisplayUnitClickedEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];

    [instance recordDisplayUnitClickedEventForID:call.arguments[@"unitId"]];
    result(nil);
}

- (void)pushDisplayUnitElementClickedEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];

    [instance recordDisplayUnitElementClickedEventForID:call.arguments[@"unitId"] additionalProperties:call.arguments[@"additionalProperties"]];
    result(nil);
}

- (void)pushDisplayUnitElementViewedEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];

    [instance recordDisplayUnitElementViewedEventForID:call.arguments[@"unitId"] additionalProperties:call.arguments[@"additionalProperties"]];
    result(nil);
}

- (void)fetchNativeDisplayMeta:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];

    [instance fetchNativeDisplayMeta];
    result(nil);
}

#pragma mark - Product Config

- (void)fetch:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [[instance productConfig] fetch];
    result(nil);
}

- (void)fetchWithMinimumFetchIntervalInSeconds:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    int interval = [call.arguments[@"interval"] intValue];
    [[instance productConfig] fetchWithMinimumInterval:interval];
    result(nil);
}

- (void)setMinimumFetchIntervalInSeconds:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    int interval = [call.arguments[@"interval"] intValue];
    [[instance productConfig] setMinimumFetchInterval:interval];
    result(nil);
}

- (void)activate:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [[instance productConfig] activate];
    result(nil);
}

- (void)fetchAndActivate:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [[instance productConfig] fetchAndActivate];
    result(nil);
}

- (void)setDefaultsMap:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [[instance productConfig] setDefaults:call.arguments[@"defaults"]];
    result(nil);
}

- (void)getLastFetchTimeStampInMillis:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSDate *date = [[instance productConfig] getLastFetchTimeStamp];
    double interval = date.timeIntervalSince1970;
    result(@(interval));
}

- (void)getBoolean:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSString *key = call.arguments[@"key"];
    BOOL value = [[[instance productConfig] get:key]boolValue];
    result(@(value));
}

- (void)getString:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSString *key = call.arguments[@"key"];
    NSString *value = [[[instance productConfig] get:key]stringValue];
    result(value);
}

- (void)getLong:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSString *key = call.arguments[@"key"];
    long value = [[[instance productConfig] get:key] numberValue].longValue;
    result(@(value));
}

- (void)getDouble:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSString *key = call.arguments[@"key"];
    double value = [[[instance productConfig] get:key]numberValue].doubleValue;
    result(@(value));
}


#pragma mark - Feature Flag

- (void)getFeatureFlag:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSString *key = call.arguments[@"key"];
    BOOL defaultValue = [call.arguments[@"defaultValue"] boolValue];
    BOOL value = [[instance featureFlags] get:key withDefaultValue:defaultValue];
    result(@(value));
}

#pragma mark - Helpers

- (NSArray*)_cleverTapInboxMessagesToArray:(NSArray*) inboxMessages {
    
    NSMutableArray *returnArray = [NSMutableArray new];
    for(CleverTapInboxMessage *unit in inboxMessages){
        [returnArray addObject:unit.json];
    }
    return returnArray;
}

- (NSArray*)_cleverTapDisplayUnitToArray:(NSArray*) displayUnits {
    
    NSMutableArray *returnArray = [NSMutableArray new];
    for(CleverTapDisplayUnit *unit in displayUnits){
        [returnArray addObject:unit.json];
    }
    return returnArray;
}

- (NSDictionary*)_eventDetailToDict:(CleverTapEventDetail*)detail {
    
    NSMutableDictionary *_dict = [NSMutableDictionary new];
    
    if(detail) {
        if(detail.eventName) {
            [_dict setObject:detail.eventName forKey:@"eventName"];
        }

        if(detail.normalizedEventName){
            [_dict setObject:detail.normalizedEventName forKey:@"normalizedEventName"];
        }
        
        if(detail.firstTime){
            [_dict setObject:@(detail.firstTime) forKey:@"firstTime"];
        }
        
        if(detail.lastTime){
            [_dict setObject:@(detail.lastTime) forKey:@"lastTime"];
        }
        
        if(detail.count){
            [_dict setObject:@(detail.count) forKey:@"count"];
        }

        if(detail.deviceID){
            [_dict setObject:detail.deviceID forKey:@"deviceID"];
        }
    }
    
    return _dict;
}

- (NSDictionary*)_utmDetailToDict:(CleverTapUTMDetail*)detail {
    
    NSMutableDictionary *_dict = [NSMutableDictionary new];
    
    if(detail) {
        if(detail.source) {
            [_dict setObject:detail.source forKey:@"source"];
        }
        
        if(detail.medium) {
            [_dict setObject:detail.medium forKey:@"medium"];
        }
        
        if(detail.campaign) {
            [_dict setObject:detail.campaign forKey:@"campaign"];
        }
    }
    return _dict;
}

- (NSDictionary *)formatProfile:(NSDictionary *)profile {
    
    NSMutableDictionary *_profile = [NSMutableDictionary new];
    
    for (NSString *key in [profile keyEnumerator]) {
        id value = [profile objectForKey:key];
        
        if([key isEqualToString:@"DOB"]) {
            
            NSDate *dob = nil;
            
            if([value isKindOfClass:[NSString class]]) {
                
                if(!dateFormatter) {
                    dateFormatter = [[NSDateFormatter alloc] init];
                    [dateFormatter setDateFormat:@"yyyy-MM-dd"];
                }
                
                dob = [dateFormatter dateFromString:value];
                
            }
            else if ([value isKindOfClass:[NSNumber class]]) {
                dob = [NSDate dateWithTimeIntervalSince1970:[value doubleValue]];
            }
            
            if(dob) {
                value = dob;
            }
        }
        
        [_profile setObject:value forKey:key];
    }
    
    return _profile;
}

- (CTVar *)createVarForName:(NSString *)name andValue:(id)value instance:(CleverTap *)instance {

    if ([value isKindOfClass:[NSString class]]) {
        return [instance defineVar:name withString:value];
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        return [instance defineVar:name withDictionary:value];
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        if ([self isBoolNumber:value]) {
            return [instance defineVar:name withBool:[value boolValue]];
        }
        return [instance defineVar:name withNumber:value];
    }
    return nil;
}

- (BOOL)isBoolNumber:(NSNumber *)number {
    CFTypeID boolID = CFBooleanGetTypeID();
    CFTypeID numID = CFGetTypeID(CFBridgingRetain(number));
    return (numID == boolID);
}

#pragma mark - Variables, one registry per account

// One map per account, so account B defining "discount" does not replace the default account's
// "discount" (with one map, CleverTapPlugin.getVariable('discount') returned B's value).
// @synchronized like React Native: the iOS SDK can run a variable's value-changed blocks off the
// main queue (iOS SDK 7.9.0 CTVar.m triggerValueChanged), while handlers write on the main queue.

- (void)storeVariable:(CTVar *)var named:(NSString *)name forAccount:(nullable NSString *)accountId {
    if (var == nil || name == nil || accountId == nil) {
        return;
    }
    @synchronized (self.variablesByAccount) {
        NSMutableDictionary<NSString *, CTVar *> *vars = self.variablesByAccount[accountId];
        if (vars == nil) {
            vars = [NSMutableDictionary dictionary];
            self.variablesByAccount[accountId] = vars;
        }
        vars[name] = var;
    }
}

- (nullable CTVar *)variableNamed:(id)name forAccount:(nullable NSString *)accountId {
    if (![name isKindOfClass:[NSString class]] || accountId == nil) {
        return nil;
    }
    @synchronized (self.variablesByAccount) {
        return self.variablesByAccount[accountId][name];
    }
}

/// Posts a variables event. Its userInfo stays the values, exactly as before (the notification
/// names are public in CleverTapPlugin.h, so app code may observe them). The account and the
/// registration ID Dart sent with onVariablesChanged etc. ride in `object`; emitVariablesEvent:
/// passes the ID to Dart, which runs only that registration's handler (one run per change, as
/// with the native SDK).
- (void)postVariablesNotificationWithName:(NSString *)name values:(nullable NSDictionary *)values accountId:(nullable NSString *)accountId callbackId:(nullable id)callbackId {
    NSMutableDictionary *source = [NSMutableDictionary dictionary];
    source[@"accountId"] = accountId;
    source[@"callbackId"] = callbackId;
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:[source copy] userInfo:values];
}

- (NSMutableDictionary *)variableValuesForAccount:(nullable NSString *)accountId {
    NSMutableDictionary *varValues = [NSMutableDictionary dictionary];
    if (accountId == nil) {
        return varValues;
    }
    @synchronized (self.variablesByAccount) {
        [self.variablesByAccount[accountId] enumerateKeysAndObjectsUsingBlock:^(id  _Nonnull key, CTVar*  _Nonnull var, BOOL * _Nonnull stop) {
            varValues[key] = var.value;
        }];
    }
    return varValues;
}

#pragma mark - Notifications

- (void)emitEventInternal:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.nativeToDartMethodChannel invokeMethod:notification.name arguments:[self envelopeForNotification:notification payload:notification.userInfo]];
    });
}

/// Sends a variables event as {__ctCallbackId: id, values: <userInfo>} in the account's envelope
/// (see postVariablesNotificationWithName:values:accountId:callbackId:).
- (void)emitVariablesEvent:(NSNotification *)notification {
    NSDictionary *source = [notification.object isKindOfClass:[NSDictionary class]] ? notification.object : nil;
    NSString *accountId = [source[@"accountId"] isKindOfClass:[NSString class]] ? source[@"accountId"] : nil;
    NSDictionary *payload = @{
        @"__ctCallbackId": source[@"callbackId"] ?: [NSNull null],
        @"values": notification.userInfo ?: [NSNull null],
    };
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.nativeToDartMethodChannel invokeMethod:notification.name arguments:[self envelopeForAccountId:accountId payload:payload]];
    });
}

- (void)emitEventProfileSync:(NSNotification *)notification {
    // Sends the SDK's updates directly ({"profile": {...}, "events": {...}}), like the other
    // listeners send their data. The notification keeps its {"updates": ...} userInfo.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.nativeToDartMethodChannel invokeMethod:notification.name arguments:[self envelopeForNotification:notification payload:notification.userInfo[@"updates"]]];
    });
}

- (void)emitEventPushPermissionResponse:(NSNotification *)notification {
    // Passed boolean value of `accepted` directly.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.nativeToDartMethodChannel invokeMethod:notification.name arguments:[self envelopeForNotification:notification payload:notification.userInfo[@"accepted"]]];
    });
}

- (void)emitEventDisplayUnitsLoaded:(NSNotification *)notification {
    // Passed CleverTapDisplayUnit Array directly.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.nativeToDartMethodChannel invokeMethod:notification.name arguments:[self envelopeForNotification:notification payload:notification.userInfo[@"adUnits"]]];
    });
}

- (void)emitCustomTemplate:(NSNotification *)notification {
    // Passed Custom Template String directly.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.nativeToDartMethodChannel invokeMethod:notification.name arguments:[self envelopeForNotification:notification payload:notification.userInfo[@"templateName"]]];
    });
}

- (void)addObservers {
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapProfileDidInitialize
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventProfileSync:)
                                                 name:kCleverTapProfileSync
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapInAppNotificationDismissed
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapInAppNotificationShow
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapInboxDidInitialize
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapInboxMessagesDidUpdate
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventDisplayUnitsLoaded:)
                                                 name:kCleverTapDisplayUnitsLoaded
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapInAppNotificationButtonTapped
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapInboxMessageButtonTapped
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapInboxMessageTapped
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapProductConfigFetched
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapProductConfigActivated
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapProductConfigInitialized
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapFeatureFlagsUpdated
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventInternal:)
                                                 name:kCleverTapPushNotificationClicked
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitEventPushPermissionResponse:)
                                                 name:kCleverTapPushPermissionResponseReceived
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitVariablesEvent:)
                                                 name:kCleverTapOnVariablesChanged
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitVariablesEvent:)
                                                 name:kCleverTapOnOneTimeVariablesChanged
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitVariablesEvent:)
                                                 name:kCleverTapOnVariablesChangedAndNoDownloadsPending
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitVariablesEvent:)
                                                 name:kCleverTapOnceVariablesChangedAndNoDownloadsPending
                                               object:nil];       

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitVariablesEvent:)
                                                 name:kCleverTapOnFileValueChanged
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitVariablesEvent:)
                                                 name:kCleverTapOnValueChanged
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitCustomTemplate:)
                                                 name:kCleverTapCustomTemplatePresent
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitCustomTemplate:)
                                                 name:kCleverTapCustomFunctionPresent
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(emitCustomTemplate:)
                                                 name:kCleverTapCustomTemplateClose
                                               object:nil];
}

- (void)postNotificationWithName:(NSString *)name andBody:(NSDictionary *)body {
    // Public: the account is unknown (custom templates, older callers). Dart routes it to the
    // default handlers, as before.
    [self postNotificationWithName:name andBody:body accountId:nil];
}

- (void)postNotificationWithName:(NSString *)name andBody:(NSDictionary *)body accountId:(NSString *)accountId {
    // The account rides in `object`. Observers registered with object:nil (ours, and any app's)
    // still receive every notification, with the same name and userInfo as before.
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:accountId userInfo:body];
}

/// The value Dart receives: {__ctEnvelope: true, accountId, isDefault, payload}. Main queue only
/// (it reads currentDefaultAccountId). An unknown account (nil) counts as default, which is where
/// those events went before. The marker matches _envelopeMarker in lib/clevertap_plugin.dart.
- (NSDictionary *)envelopeForNotification:(NSNotification *)notification payload:(id)payload {
    NSString *accountId = [notification.object isKindOfClass:[NSString class]] ? notification.object : nil;
    return [self envelopeForAccountId:accountId payload:payload];
}

- (NSDictionary *)envelopeForAccountId:(nullable NSString *)accountId payload:(id)payload {
    BOOL isDefault = accountId == nil || [accountId isEqualToString:[self currentDefaultAccountId]];
    return @{
        @"__ctEnvelope": @YES,
        @"accountId": accountId ?: [NSNull null],
        @"isDefault": @(isDefault),
        @"payload": payload ?: [NSNull null],
    };
}

#pragma mark - Delegates
#pragma mark CleverTapInboxViewControllerDelegate

// Used only when an account had no delegate in showInbox: the default account's inbox. Each
// account's inbox normally reports through its CleverTapPluginInstanceDelegate.

- (void)messageButtonTappedWithCustomExtras:(NSDictionary *_Nullable)customExtras {
    NSMutableDictionary *body = [NSMutableDictionary new];
    if (customExtras != nil) {
        body = [NSMutableDictionary dictionaryWithDictionary:customExtras];
    }
    [self postNotificationWithName:kCleverTapInboxMessageButtonTapped andBody:body accountId:[self currentDefaultAccountId]];
}

- (void)messageDidSelect:(CleverTapInboxMessage *_Nonnull)message atIndex:(int)index withButtonIndex:(int)buttonIndex {
    NSMutableDictionary *body = [NSMutableDictionary new];
    if ([message json] != nil) {
        body[@"data"] = [NSMutableDictionary dictionaryWithDictionary:[message json]];
    } else {
        body[@"data"] = [NSMutableDictionary new];
    }
    body[@"contentPageIndex"] = @(index);
    body[@"buttonIndex"] = @(buttonIndex);
    [self postNotificationWithName:kCleverTapInboxMessageTapped andBody:body accountId:[self currentDefaultAccountId]];
}

#pragma mark - Push Notifications

- (void)pushNotificationViewedEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance recordNotificationViewedEventWithData:call.arguments[@"notificationData"]];
    result(nil);
}

- (void)pushNotificationClickedEvent:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    
    [instance recordNotificationClickedEventWithData:call.arguments[@"notificationData"]];
    result(nil);
}

#pragma mark - Push Primer

- (void)promptForPushNotification:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    BOOL isFallbackToSettings = [[self scalarArgumentOfCall:call] boolValue];
    [instance promptForPushPermission: isFallbackToSettings];
    result(nil);
}

- (void)promptPushPrimer:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    NSDictionary *json = call.arguments;
    BOOL isJSONInvalid = [self validatePushPrimerRequiredSettings:json];
    if (!isJSONInvalid) {
        CTLocalInApp *localInAppBuilder = [self buildLocalInApp:json];
        [instance promptPushPrimer:localInAppBuilder.getLocalInAppSettings];
    } else {
        NSLog(@"CleverTapFlutter: Invalid Push Primer JSON received");
    }
    result(nil);
}

- (void)getPushNotificationPermissionStatus:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingInstanceOfCall:call instance:instance result:result]) {
        return;
    }
    [instance getNotificationPermissionStatusWithCompletionHandler:^(UNAuthorizationStatus status) {
        BOOL isPushEnabled = YES;
        if (status == UNAuthorizationStatusNotDetermined || status == UNAuthorizationStatusDenied) {
            isPushEnabled = NO;
        }
        result(@(isPushEnabled));
    }];
}

- (BOOL)validatePushPrimerRequiredSettings:(NSDictionary *)json {
    // Returns YES if any required key is not present or not of required type.
    BOOL isJSONFormatInvalid = NO;
    if (json[@"inAppType"] != nil) {
        if (![json[@"inAppType"]  isEqual:@"half-interstitial"] && ![json[@"inAppType"]  isEqual:@"alert"]) {
            isJSONFormatInvalid = YES;
        }
    } else {
        isJSONFormatInvalid = YES;
    }
    if (json[@"titleText"] == nil || ![json[@"titleText"] isKindOfClass:[NSString class]]) {
        isJSONFormatInvalid = YES;
    }
    if (json[@"messageText"] == nil || ![json[@"messageText"] isKindOfClass:[NSString class]]) {
        isJSONFormatInvalid = YES;
    }
    if (json[@"followDeviceOrientation"] == nil) {
        isJSONFormatInvalid = YES;
    }
    if (json[@"positiveBtnText"] == nil || ![json[@"positiveBtnText"] isKindOfClass:[NSString class]]) {
        isJSONFormatInvalid = YES;
    }
    if (json[@"negativeBtnText"] == nil || ![json[@"negativeBtnText"] isKindOfClass:[NSString class]]) {
        isJSONFormatInvalid = YES;
    }
    return isJSONFormatInvalid;
}

- (CTLocalInApp *)buildLocalInApp:(NSDictionary *)json {
    CTLocalInAppType inAppType;
    if ([json[@"inAppType"]  isEqual:@"half-interstitial"]) {
        inAppType = HALF_INTERSTITIAL;
    } else {
        inAppType = ALERT;
    }
    CTLocalInApp *localInAppBuilder = [[CTLocalInApp alloc] initWithInAppType:inAppType
                                                                    titleText:json[@"titleText"]
                                                                  messageText:json[@"messageText"]
                                                      followDeviceOrientation:[json[@"followDeviceOrientation"] boolValue]
                                                              positiveBtnText:json[@"positiveBtnText"]
                                                              negativeBtnText:json[@"negativeBtnText"]];
    if (json[@"fallbackToSettings"] != nil) {
        [localInAppBuilder setFallbackToSettings:[json[@"fallbackToSettings"] boolValue]];
    }
    if (json[@"backgroundColor"] != nil && [json[@"backgroundColor"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setBackgroundColor:json[@"backgroundColor"]];
    }
    if (json[@"btnBorderColor"] != nil && [json[@"btnBorderColor"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setBtnBorderColor:json[@"btnBorderColor"]];
    }
    if (json[@"titleTextColor"] != nil && [json[@"titleTextColor"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setTitleTextColor:json[@"titleTextColor"]];
    }
    if (json[@"messageTextColor"] != nil && [json[@"messageTextColor"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setMessageTextColor:json[@"messageTextColor"]];
    }
    if (json[@"btnTextColor"] != nil && [json[@"btnTextColor"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setBtnTextColor:json[@"btnTextColor"]];
    }
    if (json[@"btnBackgroundColor"] != nil && [json[@"btnBackgroundColor"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setBtnBackgroundColor:json[@"btnBackgroundColor"]];
    }
    if (json[@"btnBorderRadius"] != nil && [json[@"btnBorderRadius"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setBtnBorderRadius:json[@"btnBorderRadius"]];
    }
    NSString *altText = nil;
    if (json[@"altText"] != nil && [json[@"altText"] isKindOfClass:[NSString class]]) {
        altText = json[@"altText"];
    }
    if (json[@"imageUrl"] != nil && [json[@"imageUrl"] isKindOfClass:[NSString class]]) {
        [localInAppBuilder setImageUrl:json[@"imageUrl"] contentDescription:altText];
    }
    return localInAppBuilder;
}

#pragma mark - Product Experiences - syncVariables

- (void)syncVariables:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance syncVariables];
    result(nil);
}

- (void)syncVariablesinProd:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    [instance syncVariables:[call.arguments[@"isProduction"] boolValue]];
    result(nil);
}

- (void)fetchVariables:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingInstanceOfCall:call instance:instance result:result]) {
        return;
    }
    [instance fetchVariables:^(BOOL success) {
        result(@(success));
    }];
}

- (void)defineVariables:(FlutterMethodCall *)call withResult:(FlutterResult)result {

    NSDictionary *variables = call.arguments[@"variables"];
    if (!variables || [variables count] == 0) {
        result(nil);
        return;
    }

    CleverTap *instance = [self instanceForCall:call];
    NSString *accountId = instance.config.accountId;
    [variables enumerateKeysAndObjectsUsingBlock:^(NSString*  _Nonnull key, id  _Nonnull value, BOOL * _Nonnull stop) {
        CTVar *var = [self createVarForName:key andValue:value instance:instance];

        if (var) {
            [self storeVariable:var named:key forAccount:accountId];
        }
    }];
    result(nil);
}

- (void)defineFileVariable:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *fileVariable = call.arguments[@"fileVariable"];
    if (!fileVariable) return;

    CleverTap *instance = [self instanceForCall:call];
    CTVar *fileVar = [instance defineFileVar:fileVariable];
    if (fileVar) {
        [self storeVariable:fileVar named:fileVariable forAccount:instance.config.accountId];
    }
    result(nil);
}

- (void)getVariables:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSMutableDictionary *varValues = [self variableValuesForAccount:instance.config.accountId];
    result(varValues);
}

- (void)getVariable:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTVar *var = [self variableNamed:call.arguments[@"name"] forAccount:instance.config.accountId];
    result(var.value);
}

- (void)onVariablesChanged:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // Registered on the call's account (main queue): its events carry that account's ID and values.
    NSString *accountId = instance.config.accountId;
    id callbackId = call.arguments[@"callbackId"];
    [instance onVariablesChanged:^{
        [self postVariablesNotificationWithName:kCleverTapOnVariablesChanged values:[self variableValuesForAccount:accountId] accountId:accountId callbackId:callbackId];
    }];
}

- (void)onOneTimeVariablesChanged:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // Registered on the call's account (main queue): its events carry that account's ID and values.
    NSString *accountId = instance.config.accountId;
    id callbackId = call.arguments[@"callbackId"];
    [instance onceVariablesChanged:^{
        [self postVariablesNotificationWithName:kCleverTapOnOneTimeVariablesChanged values:[self variableValuesForAccount:accountId] accountId:accountId callbackId:callbackId];
    }];
}

- (void)onValueChanged:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // Attached to the call's account's variable (main queue): its events carry that account's ID.
    NSString *accountId = instance.config.accountId;
    id callbackId = call.arguments[@"callbackId"];
    CTVar *var = [self variableNamed:call.arguments[@"name"] forAccount:accountId];
    if (var) {
        [var onValueChanged:^{
            NSDictionary *varResult = @{
                var.name: var.value
            };
            [self postVariablesNotificationWithName:kCleverTapOnValueChanged values:varResult accountId:accountId callbackId:callbackId];
        }];
    }
}

- (void)onVariablesChangedAndNoDownloadsPending:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // Registered on the call's account (main queue): its events carry that account's ID and values.
    NSString *accountId = instance.config.accountId;
    id callbackId = call.arguments[@"callbackId"];
    [instance onVariablesChangedAndNoDownloadsPending:^{
        [self postVariablesNotificationWithName:kCleverTapOnVariablesChangedAndNoDownloadsPending values:[self variableValuesForAccount:accountId] accountId:accountId callbackId:callbackId];
    }];
}

- (void)onceVariablesChangedAndNoDownloadsPending:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // Registered on the call's account (main queue): its events carry that account's ID and values.
    NSString *accountId = instance.config.accountId;
    id callbackId = call.arguments[@"callbackId"];
    [instance onceVariablesChangedAndNoDownloadsPending:^{
        [self postVariablesNotificationWithName:kCleverTapOnceVariablesChangedAndNoDownloadsPending values:[self variableValuesForAccount:accountId] accountId:accountId callbackId:callbackId];
    }];
}

- (void)onFileValueChanged:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    // Attached to the call's account's variable (main queue): its events carry that account's ID.
    NSString *accountId = instance.config.accountId;
    id callbackId = call.arguments[@"callbackId"];
    CTVar *var = [self variableNamed:call.arguments[@"name"] forAccount:accountId];
    if (var) {
        [var onFileIsReady:^{
            NSDictionary *varFileResult = @{
                var.name: var.value
            };
            [self postVariablesNotificationWithName:kCleverTapOnFileValueChanged values:varFileResult accountId:accountId callbackId:callbackId];
        }];
    }
}

- (void)setLocale:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    NSLocale *locale = [[NSLocale alloc] initWithLocaleIdentifier:[self scalarArgumentOfCall:call]];
    [instance setLocale:locale];
    result(nil);
}

- (void)getVariants:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    NSArray<NSDictionary<NSString *, id> *> *variants = [instance variants];
    result(variants);
}

#pragma mark - Custom Code Templates

- (void)syncCustomTemplates:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    [[self instanceForCall:call] syncCustomTemplates];
    result(nil);
}

- (void)syncCustomTemplatesInProd:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    BOOL isProduction = [call.arguments[@"isProduction"] boolValue];
    [[self instanceForCall:call] syncCustomTemplates:isProduction];
    result(nil);
}

- (void)customTemplateSetDismissed:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    // A bare name from CleverTapPlugin, {value, accountId} from a handle.
    NSString *templateName = [self scalarArgumentOfCall:call];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        [context dismissed];
        result(nil);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateSetPresented:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    // A bare name from CleverTapPlugin, {value, accountId} from a handle.
    NSString *templateName = [self scalarArgumentOfCall:call];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        [context presented];
        result(nil);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateRunAction:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *templateName = call.arguments[@"templateName"];
    NSString *argName = call.arguments[@"argName"];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        [context triggerActionNamed:argName];
        result(nil);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateGetStringArg:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *templateName = call.arguments[@"templateName"];
    NSString *argName = call.arguments[@"argName"];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        NSString *str = [context stringNamed:argName];
        result(str ? str : [NSNull null]);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateGetNumberArg:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *templateName = call.arguments[@"templateName"];
    NSString *argName = call.arguments[@"argName"];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        NSNumber *number = [context numberNamed:argName];
        result(number ? number : [NSNull null]);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateGetBooleanArg:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *templateName = call.arguments[@"templateName"];
    NSString *argName = call.arguments[@"argName"];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        NSNumber *boolean = [NSNumber numberWithBool:[context boolNamed:argName]];
        result(boolean);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateGetFileArg:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *templateName = call.arguments[@"templateName"];
    NSString *argName = call.arguments[@"argName"];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        NSString *filePath = [context fileNamed:argName];
        result(filePath ? filePath : [NSNull null]);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateGetObjectArg:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *templateName = call.arguments[@"templateName"];
    NSString *argName = call.arguments[@"argName"];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (context) {
        NSDictionary *dictionary = [context dictionaryNamed:argName];
        result(dictionary ? dictionary : [NSNull null]);
    } else {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                   message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                   details:nil]);
    }
}

- (void)customTemplateContextToString:(FlutterMethodCall *)call withResult:(FlutterResult)result {
    NSString *templateName = call.arguments[@"templateName"];
    
    CleverTap *instance = [self instanceForCall:call];
    if ([self answeredMissingAccountOfCall:call instance:instance result:result]) {
        return;
    }
    if (!instance) {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                    message:@"CleverTap is not initialized"
                                    details:nil]);
        return;
    }
    
    CTTemplateContext *context = [instance activeContextForTemplate:templateName];
    if (!context) {
        result([FlutterError errorWithCode:@"CustomTemplateError"
                                    message:[NSString stringWithFormat:@"Custom template: %@ is not currently being presented", templateName]
                                    details:nil]);
        return;
    }
    
    result([context debugDescription]);
}

@end
