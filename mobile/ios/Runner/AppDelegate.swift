import native_video_player
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pushChannel: FlutterMethodChannel?
  private var pushToken: String?
  private var tokenWaiters = [FlutterResult]()
  private var tokenTimeout: DispatchWorkItem?
  private var pendingPush: [String: String]?
  private lazy var notificationDelegate = SpaceNotificationDelegate(forwarding: self) { [weak self] tap in
    self?.pendingPush = tap
    self?.pushChannel?.invokeMethod("tap", arguments: nil)
  }

  private func configurePush(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "snphotos/ios_push", binaryMessenger: messenger)
    pushChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      switch call.method {
      case "takeTap":
        let tap = self.pendingPush
        self.pendingPush = nil
        result(tap)
      case "token":
        let prompt = (call.arguments as? Bool) ?? false
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
          let register: (Bool) -> Void = { granted in
            DispatchQueue.main.async {
              guard granted else { result(nil); return }
              if let token = self.pushToken { result(token) }
              else {
                self.tokenWaiters.append(result)
                if self.tokenTimeout == nil {
                  let timeout = DispatchWorkItem { [weak self] in self?.finishToken(nil) }
                  self.tokenTimeout = timeout
                  DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: timeout)
                }
              }
              UIApplication.shared.registerForRemoteNotifications()
            }
          }
          if settings.authorizationStatus == .notDetermined && prompt {
            center.requestAuthorization(options: [.alert, .badge, .sound]) { approved, _ in register(approved) }
          } else {
            register([.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus))
          }
        }
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func finishToken(_ token: String?) {
    tokenTimeout?.cancel()
    tokenTimeout = nil
    let callbacks = tokenWaiters
    tokenWaiters.removeAll()
    for callback in callbacks { callback(token) }
  }

  override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    let changed = token != pushToken
    pushToken = token
    let requested = !tokenWaiters.isEmpty
    finishToken(token)
    if changed && !requested { pushChannel?.invokeMethod("tokenChanged", arguments: nil) }
  }

  override func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
    finishToken(nil)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Required for flutter_local_notification
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    SwiftNativeVideoPlayerPlugin.cookieStorage = URLSessionManager.cookieStorage
    URLSessionManager.patchBackgroundDownloader()
    BackgroundWorkerApiImpl.registerBackgroundWorkers()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    configurePush(messenger)
    AppDelegate.registerPlugins(with: engineBridge.pluginRegistry, messenger: messenger)
    PasskeyHostApiSetup.setUp(binaryMessenger: messenger, api: PasskeyHostApiImpl())
  }

  public static func registerPlugins(with registry: FlutterPluginRegistry, messenger: FlutterBinaryMessenger) {
    NativeSyncApiImpl.register(with: registry.registrar(forPlugin: NativeSyncApiImpl.name)!)
    PermissionApiSetup.setUp(binaryMessenger: messenger, api: PermissionApiImpl())
    LocalImageApiSetup.setUp(binaryMessenger: messenger, api: LocalImageApiImpl())
    RemoteImageApiSetup.setUp(binaryMessenger: messenger, api: RemoteImageApiImpl())
    BackgroundWorkerFgHostApiSetup.setUp(binaryMessenger: messenger, api: BackgroundWorkerApiImpl())
    ConnectivityApiSetup.setUp(binaryMessenger: messenger, api: ConnectivityApiImpl())
    NetworkApiSetup.setUp(binaryMessenger: messenger, api: NetworkApiImpl())
  }

  public static func cancelPlugins(with engine: FlutterEngine) {
    (engine.valuePublished(byPlugin: NativeSyncApiImpl.name) as? NativeSyncApiImpl)?.detachFromEngine()
  }
}

private final class SpaceNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
  private weak var fallback: UNUserNotificationCenterDelegate?
  private let open: ([String: String]) -> Void

  init(forwarding fallback: UNUserNotificationCenterDelegate, open: @escaping ([String: String]) -> Void) {
    self.fallback = fallback
    self.open = open
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void) {
    if let tap = response.notification.request.content.userInfo["snphotos"] as? [String: String],
       response.actionIdentifier == UNNotificationDefaultActionIdentifier {
      DispatchQueue.main.async { self.open(tap); completionHandler() }
    } else {
      fallback?.userNotificationCenter?(center, didReceive: response, withCompletionHandler: completionHandler) ?? completionHandler()
    }
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    if notification.request.content.userInfo["snphotos"] != nil {
      completionHandler([.banner, .list, .sound])
    } else {
      fallback?.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: completionHandler) ?? completionHandler([])
    }
  }
}
