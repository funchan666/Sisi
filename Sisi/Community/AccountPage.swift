import UIKit
import AuthenticationServices
import CryptoKit
import WebKit

final class AccountPage: WalkPage, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    // A guest can continue into an inbox after sign-in. Carry only the chosen
    // program or color, never a guest draft, photo or book.
    var inboxAfterSignIn = false
    var invitationAfterSignIn: SocialInvite?
    override var stock: UIColor { .peachPaper }
    private let email = Print.field("Email")
    private let password = Print.field("Password")
    private var consent = false
    private var registering = false
    private let apple = ASAuthorizationAppleIDButton(authorizationButtonType: .continue, authorizationButtonStyle: .black)
    private var nonce: String?
    private var authorization: ASAuthorizationController?

    override func viewDidLoad() {
        super.viewDidLoad()
        email.autocapitalizationType = .none
        email.autocorrectionType = .no
        email.keyboardType = .emailAddress
        email.textContentType = .username
        password.isSecureTextEntry = true
        apple.addTarget(self, action: #selector(beginApple), for: .touchUpInside)
        let appleHeight = apple.heightAnchor.constraint(equalToConstant: 54)
        appleHeight.priority = .defaultHigh
        appleHeight.isActive = true
        apple.isHidden = true
        render()
        if cloud.user == nil, cloud.configured, SitePage.base != nil {
            Task { [weak self] in
                guard let self else { return }
                let enabled = (try? await self.cloud.appleProviderEnabled()) == true
                self.apple.isHidden = !enabled
            }
        }
    }
    private func render() {
        clear()
        header("Account")
        if let id = cloud.user {
            body.addArrangedSubview(adaptive([
                Print.shortcut("My profile", art: "Walker", on: .lemonade) { [weak self] in self?.push(ProfilePage(id)) },
                Print.shortcut("Messages", art: "Mailbox", on: .cornflower) { [weak self] in self?.push(InboxPage()) }
            ]))
            body.addArrangedSubview(Print.link("Blocked people") { [weak self] in self?.push(BlockedPage()) })
        } else if cloud.configured, SitePage.base != nil {
            let heading = Print.display(registering ? "Join City wall" : "Welcome back", size: 33, design: .serif)
            body.addArrangedSubview(Print.sideBySide(heading, art: "Walker", width: 87))
            let modes = ["Sign in", "Register"].enumerated().map { i, name in
                Print.option(name, selected: registering == (i == 1)) { [weak self] in
                    guard let self, self.registering != (i == 1) else { return }
                    self.registering = i == 1
                    self.render()
                }
            }
            body.addArrangedSubview(adaptive(modes))
            password.textContentType = registering ? .newPassword : .password
            if registering {
                body.addArrangedSubview(Print.text("Use your own email and at least eight characters for your password. You’ll sign in right away, without a verification email.", size: 15))
            }
            body.addArrangedSubview(Print.column([email, password], gap: 10))
            body.addArrangedSubview(adaptive([siteLink("Terms", "terms/"), siteLink("Privacy", "privacy/")]))
            let consentButton = Print.option(consent ? "Agreed to Terms and Privacy" : "Agree to Terms and Privacy", selected: consent) { [weak self] in
                self?.consent.toggle()
                self?.render()
            }
            consentButton.accessibilityValue = consent ? "Agreed" : "Not agreed"
            body.addArrangedSubview(consentButton)
            body.addArrangedSubview(Print.button(registering ? "Create account" : "Sign in", orange:true) { [weak self] in
                guard let self, self.permitted() else { return }
                let creating = self.registering
                let address = self.email.text ?? ""
                let passphrase = self.password.text ?? ""
                self.performWork { [weak self] in
                    guard let self else { return }
                    self.body.isUserInteractionEnabled = false
                    defer { self.body.isUserInteractionEnabled = true }
                    try await self.cloud.signIn(email:address, password:passphrase, creating:creating)
                    self.reset()
                }
            })
            body.addArrangedSubview(apple)
            body.addArrangedSubview(Print.text("Your guest book stays separate. Sign out to return to it.", size: 15))
        } else {
            body.addArrangedSubview(Print.text("Private book", size: 30, weight: .black))
            body.addArrangedSubview(Print.text(Cloud.offline))
        }
        let heading = Print.display("Street etiquette", size: 23)
        let rules = Print.text("Avoid identifiable bystanders, private addresses and license plates. No harassment, spam or stolen work. Use Report or Block on City wall.", size: 16)
        body.addArrangedSubview(Print.column([heading, rules], gap: 6))
        if cloud.user != nil {
            body.addArrangedSubview(Print.button("Sign out", orange: true) { [weak self] in self?.exitAccount(false) })
            body.addArrangedSubview(Print.link("Delete account") { [weak self] in self?.exitAccount(true) })
        }
        guard SitePage.base != nil else {
            body.addArrangedSubview(Print.text("Your photos", size:24, weight:.heavy))
            body.addArrangedSubview(Print.text("Your book keeps a copy of each saved photo on this iPhone. Open a card and tap a photo to remove it. No location permission is needed."))
            return
        }
        if cloud.user != nil || !cloud.configured {
            body.addArrangedSubview(adaptive([siteLink("About Sisi", ""), siteLink("Terms", "terms/"), siteLink("Privacy", "privacy/")]))
        } else {
            body.addArrangedSubview(siteLink("About Sisi", ""))
        }
    }

    private func siteLink(_ title: String, _ path: String) -> UIButton {
        Print.link(title) { [weak self] in
            guard let base = SitePage.base else {
                self?.notice(title, "This page is currently unavailable. Your private walks and photos aren’t shared.")
                return
            }
            self?.push(SitePage(title, base.appending(path:path)))
        }
    }

    private func permitted() -> Bool {
        if !consent { notice("Before signing in", "Review and agree to Terms and Privacy first.") }
        return consent
    }
    private func reset() {
        password.text = nil
        var next: [UIViewController] = [WallPage()]
        if cloud.user != nil, inboxAfterSignIn {
            next.append(InboxPage(invite: invitationAfterSignIn))
        }
        navigationController?.setViewControllers(next, animated:true)
    }
    private func exitAccount(_ delete: Bool) {
        notice(delete ? "Delete your account?" : "Sign out?",
               delete ? "This permanently removes your profile, posts and conversations, plus this account’s book, palettes and scores on this device. Your guest book stays separate." : "Your signed-in book, palettes and scores stay private on this device.",
               confirm: delete ? "Delete permanently" : "Sign out") { [weak self] in
            self?.performWork { [weak self] in
                guard let self else { return }
                try await self.cloud.leave(deleting:delete)
                self.reset()
            }
        }
    }
    @objc private func beginApple() {
        guard permitted(), authorization == nil else { return }
        let random = UUID().uuidString + UUID().uuidString
        nonce = random
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.nonce = SHA256.hash(data:Data(random.utf8)).map { String(format:"%02x",$0) }.joined()
        let controller = ASAuthorizationController(authorizationRequests:[request])
        authorization = controller
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        view.window ?? ASPresentationAnchor()
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization result: ASAuthorization) {
        defer { authorization = nil; nonce = nil }
        guard let credential = result.credential as? ASAuthorizationAppleIDCredential,
              let data = credential.identityToken, let token = String(data:data, encoding:.utf8), let nonce else {
            notice("Sign-in incomplete", "Apple didn’t return a usable credential.")
            return
        }
        performWork { [weak self] in
            guard let self else { return }
            try await self.cloud.apple(token, nonce:nonce)
            self.reset()
        }
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        authorization = nil
        nonce = nil
        if (error as? ASAuthorizationError)?.code != .canceled { notice("Apple sign-in failed", "Try again.") }
    }
}

final class SitePage: WalkPage, WKNavigationDelegate {
    private static let support = "Sisihelpumore2026@gmail.com"
    static var base: URL? {
        guard let host = Bundle.main.infoDictionary?["PagesHost"] as? String, host.contains("."),
              let url = URL(string:"https://\(host)/"), url.host == host else { return nil }
        return url
    }
    private let label: String
    private let address: URL
    private let web = WKWebView()
    private let state = Print.text("Loading…", size: 15)
    init(_ label: String, _ address: URL) {
        self.label = label
        self.address = address
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { return nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        header(label)
        web.navigationDelegate = self
        body.addArrangedSubview(state)
        body.addArrangedSubview(web)
        web.heightAnchor.constraint(equalTo:scroll.frameLayoutGuide.heightAnchor, multiplier:0.72).isActive = true
        body.addArrangedSubview(Print.link("Reload") { [weak self] in self?.refresh() })
        refresh()
    }
    private func refresh() {
        state.text = "Loading…"
        state.isHidden = false
        web.load(URLRequest(url:address))
    }
    private func unavailable() {
        state.text = "Page unavailable. Check your connection and tap Reload."
        state.isHidden = false
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        state.isHidden = true
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard response.isForMainFrame else { decisionHandler(.cancel); return }
        guard let http = response.response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              http.url?.scheme == "https", http.url?.host == address.host else {
            unavailable()
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        if let url, navigationAction.navigationType == .linkActivated,
           navigationAction.sourceFrame.isMainFrame,
           url.absoluteString == "mailto:" + Self.support {
            decisionHandler(.cancel)
            UIApplication.shared.open(url, options: [:]) { [weak self] opened in
                guard !opened else { return }
                self?.notice("Email Sisi", Self.support, confirm: "Copy email") {
                    UIPasteboard.general.string = Self.support
                }
            }
            return
        }
        decisionHandler(url?.scheme == "https" && url?.host == address.host ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as? URLError)?.code != .cancelled { unavailable() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as? URLError)?.code != .cancelled { unavailable() }
    }
}
