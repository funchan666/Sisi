import UIKit
import MetricKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate, MXMetricManagerSubscriber {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        MXMetricManager.shared.add(self)
        return true
    }

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard payloads.contains(where: { $0.crashDiagnostics?.isEmpty == false }) else { return }
        Task { @MainActor in Cloud.shared.report("crash") }
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        ColorBook.shared.open(Cloud.shared.user)
        CityWallet.shared.start()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = WalkNavigation(rootViewController: WalkNavigation.startPage())
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        let navigation = window?.rootViewController as? WalkNavigation
        (navigation?.topViewController as? AccountPage)?.refreshLoginOptions()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        if let page = (window?.rootViewController as? WalkNavigation)?.topViewController as? ErasurePage {
            page.resumeRemoval()
            return
        }
        Cloud.shared.flushReports()
        CityWallet.shared.resume()
        (window?.rootViewController as? WalkNavigation)?.updateDay()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        guard !UIApplication.shared.connectedScenes.contains(where: { $0.activationState == .foregroundActive }) else { return }
        Cloud.shared.discardProgramRequests()
        CityWallet.shared.stopWatching()
    }
}

enum HomeSection: String, CaseIterable {
    case city = "City", rooms = "Rooms", play = "Play", inbox = "Inbox", me = "Me"

    var art: String {
        switch self {
        case .city: return "Town"
        case .rooms: return "Headphones"
        case .play: return "Joystick"
        case .inbox: return "Mailbox"
        case .me: return "Walker"
        }
    }

    @MainActor func page() -> WalkPage {
        let page: WalkPage
        switch self {
        case .city: page = WallPage()
        case .rooms: page = StationsPage()
        case .play: page = ExplorePage()
        case .inbox: page = InboxPage()
        case .me: page = AccountPage()
        }
        page.homeSection = self
        return page
    }
}

final class WalkNavigation: UINavigationController, UIGestureRecognizerDelegate {
    private var sections = [HomeSection: WalkPage]()
    private var launchView: SisiLaunchView?
    private var firstAppearance = true

    func forgetSections() { sections.removeAll() }

    func select(_ section: HomeSection) {
        guard Cloud.shared.user != nil, transitionCoordinator == nil,
              let current = viewControllers.first as? WalkPage,
              let active = current.homeSection else { return }
        if section == active, topViewController === current {
            current.scroll.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled)
            return
        }
        sections[active] = current
        let next = sections[section] ?? section.page()
        setViewControllers([next], animated: false)
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    static func startPage() -> UIViewController {
        if Cloud.shared.deletingAccount { return ErasurePage() }
        if Cloud.shared.user != nil { return HomeSection.city.page() }
        return AccountPage()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setNavigationBarHidden(true, animated: false)
        interactivePopGestureRecognizer?.delegate = self
    }
    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        guard firstAppearance else { return }
        firstAppearance = false
        if topViewController is AccountPage, Cloud.shared.user == nil { return }
        let launch = SisiLaunchView(frame: view.bounds)
        view.addSubview(launch)
        launchView = launch
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let launch = launchView else { return }
        launchView = nil
        view.layoutIfNeeded()
        launch.reveal((topViewController as? WalkPage)?.entryMark)
    }

    override var childForStatusBarStyle: UIViewController? { topViewController }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard viewControllers.count > 1, transitionCoordinator == nil,
              topViewController?.viewIfLoaded?.isUserInteractionEnabled == true else { return false }
        return (topViewController as? WalkPage)?.allowsBackNavigation() ?? true
    }
    func updateDay() {
        (topViewController as? TodayPage)?.checkDay()
        (topViewController as? WallPage)?.checkDay()
        (topViewController as? WallPage)?.showWelcomeIfNeeded()
    }
}
