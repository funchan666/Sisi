import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        ColorBook.shared.open(Cloud.shared.user)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = WalkNavigation(rootViewController: WalkNavigation.startPage())
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        (window?.rootViewController as? WalkNavigation)?.updateDay()
    }
}

final class WalkNavigation: UINavigationController, UIGestureRecognizerDelegate {
    static func startPage() -> UIViewController {
        if Cloud.shared.user != nil { return WallPage() }
        let welcome = AccountPage()
        welcome.isStart = true
        return welcome
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setNavigationBarHidden(true, animated: false)
        interactivePopGestureRecognizer?.delegate = self
    }
    override var childForStatusBarStyle: UIViewController? { topViewController }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1 && transitionCoordinator == nil
    }
    func updateDay() {
        (topViewController as? TodayPage)?.checkDay()
        (topViewController as? WallPage)?.checkDay()
    }
}
