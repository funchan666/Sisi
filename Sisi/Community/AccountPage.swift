import UIKit
import WebKit

final class AccountPage: WalkPage {
    var isStart = false
    var inboxAfterSignIn = false
    var invitationAfterSignIn: SocialInvite?
    override var stock: UIColor { cloud.user == nil ? .stock(0xFFFCF6, 0x0D1823) : .peachPaper }

    private var agreed = false
    private var submitting = false
    private let check = Print.text("", size: 15, weight: .bold, color: .sheet)
    private let feedback = Print.text("", size: 15, weight: .medium, color: .stock(0x9A341D, 0xFFBBA3))
    private let actionTitle = Print.text("Sign in", size: 19, weight: .bold, color: .sheet)
    private var agreementLayout: (row: UIStackView, links: UIStackView, separator: UILabel)?
    private var consentControl: UIButton?
    private var submitControl: UIButton?

    override func viewDidLoad() {
        super.viewDidLoad()
        if let id = cloud.user { showAccount(id) }
        else { showSignIn() }
    }

    private func showSignIn() {
        if !isStart {
            let back = Print.link(" Back", icon: "Return") { [weak self] in self?.pop() }
            back.contentHorizontalAlignment = .leading
            body.addArrangedSubview(back)
        }

        scroll.alwaysBounceVertical = false
        body.spacing = 0
        body.widthAnchor.constraint(lessThanOrEqualToConstant: 410).isActive = true
        let fill = body.heightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.heightAnchor, constant: -32)
        fill.priority = UILayoutPriority(200)
        fill.isActive = true
        let top = UIView()
        let middle = UIView()
        let foot = UIView()
        let bird = Print.art(UIImage(named: "LaunchBird"), ratio: 2.0 / 3.0, fit: true)
        bird.widthAnchor.constraint(equalToConstant: 126).isActive = true
        let brand = Print.display("Sisi", size: 48)
        let tagline = Print.text("Find your city’s colors.", size: 18, color: .printInk.withAlphaComponent(0.76))
        brand.textAlignment = .center
        tagline.textAlignment = .center
        let identity = Print.column([bird, brand, tagline], gap: 4)
        identity.alignment = .center
        identity.setCustomSpacing(12, after: bird)

        let note = Print.text("Your account works only on this iPhone.", size: 15,
                              color: .printInk.withAlphaComponent(0.76))
        note.textAlignment = .center
        feedback.textAlignment = .center
        feedback.isHidden = true
        actionTitle.textAlignment = .center
        let face = Print.inset([actionTitle], on: .printInk, pad: 16)
        let signIn = PrintAction(face, label: "Sign in") { [weak self] in self?.signIn() }
        signIn.accessibilityHint = "Create an account for this iPhone without an email or password."
        signIn.heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true
        submitControl = signIn
        let controls = Print.column([note, agreement(), feedback, signIn], gap: 10)
        if isStart {
            let walks = Print.link("Explore without signing in", ink: .printInk.withAlphaComponent(0.76)) {
                [weak self] in self?.openToday()
            }
            walks.titleLabel?.font = UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: 15, weight: .medium))
            controls.addArrangedSubview(walks)
        }

        [top, identity, middle, controls, foot].forEach { body.addArrangedSubview($0) }
        NSLayoutConstraint.activate([
            top.heightAnchor.constraint(greaterThanOrEqualToConstant: 16),
            middle.heightAnchor.constraint(equalTo: top.heightAnchor, multiplier: 0.85, constant: 28),
            foot.heightAnchor.constraint(equalTo: top.heightAnchor, multiplier: 0.25)
        ])
        if !cloud.configured || SitePage.base == nil {
            signIn.isEnabled = false
            signIn.alpha = 0.5
            showFeedback("Sign-in is unavailable right now.")
        }
    }

    private func agreement() -> UIView {
        check.textAlignment = .center
        check.adjustsFontForContentSizeCategory = false
        check.font = .systemFont(ofSize: 15, weight: .bold)
        check.layer.cornerRadius = 6
        check.layer.borderWidth = 1.5
        check.clipsToBounds = true
        check.widthAnchor.constraint(equalToConstant: 22).isActive = true
        check.heightAnchor.constraint(equalTo: check.widthAnchor).isActive = true
        let label = Print.text("I agree to the", size: 15)
        let caption = Print.row([check, label], gap: 8, equal: false)
        caption.alignment = .center
        let toggle = PrintAction(caption, label: "I agree to the Terms and Privacy Policy") { [weak self] in
            guard let self else { return }
            self.agreed.toggle()
            self.feedback.isHidden = true
            self.refreshAgreement()
        }
        consentControl = toggle
        refreshAgreement()
        let terms = siteLink("Terms", "terms/")
        let privacy = siteLink("Privacy Policy", "privacy/")
        for link in [terms, privacy] {
            link.titleLabel?.font = UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: 15, weight: .semibold))
            if let title = link.currentTitle {
                link.setAttributedTitle(NSAttributedString(string: title, attributes: [
                    .underlineStyle: NSUnderlineStyle.single.rawValue
                ]), for: .normal)
            }
            link.accessibilityTraits = .link
        }
        let ampersand = Print.text("&", size: 15)
        ampersand.isAccessibilityElement = false
        let links = Print.row([terms, ampersand, privacy], gap: 5, equal: false)
        links.alignment = .center
        let row = Print.row([toggle, links], gap: 5, equal: false)
        row.alignment = .center
        agreementLayout = (row, links, ampersand)
        let wrapper = Print.column([row], gap: 0)
        wrapper.alignment = .center
        return wrapper
    }

    private func refreshAgreement() {
        check.text = agreed ? "✓" : ""
        check.backgroundColor = agreed ? .printInk : .clear
        consentControl?.accessibilityValue = agreed ? "Checked" : "Unchecked"
        consentControl?.accessibilityTraits = agreed ? [.button, .selected] : .button
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let layout = agreementLayout, body.bounds.width > 0 else { return }
        check.layer.borderColor = UIColor.printInk.resolvedColor(with: traitCollection).withAlphaComponent(0.65).cgColor
        let category = traitCollection.preferredContentSizeCategory
        let narrow = body.bounds.width < 325 || category > .large
        let stackedLinks = body.bounds.width < 245 || category.isAccessibilityCategory
        let axis: NSLayoutConstraint.Axis = narrow ? .vertical : .horizontal
        if layout.row.axis != axis { layout.row.axis = axis }
        if layout.separator.isHidden != stackedLinks {
            layout.links.axis = stackedLinks ? .vertical : .horizontal
            layout.separator.isHidden = stackedLinks
        }
    }

    private func showFeedback(_ message: String) {
        feedback.text = message
        feedback.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    // Keep an account transition on the initiating screen until the Keychain
    // and the active book agree on the new owner.
    private func changeSession(_ change: @escaping @MainActor () async throws -> Void) async throws {
        let pop = navigationController?.interactivePopGestureRecognizer
        let restorePop = pop?.isEnabled == true
        body.isUserInteractionEnabled = false
        pop?.isEnabled = false
        defer {
            body.isUserInteractionEnabled = true
            if restorePop { pop?.isEnabled = true }
        }
        try await change()
        reset()
    }

    private func signIn() {
        guard !submitting, cloud.user == nil, cloud.configured, SitePage.base != nil,
              navigationController?.topViewController === self,
              navigationController?.transitionCoordinator == nil else { return }
        guard agreed else {
            showFeedback("Please agree to the Terms and Privacy Policy first.")
            return
        }
        submitting = true
        feedback.isHidden = true
        actionTitle.text = "Signing in…"
        submitControl?.accessibilityLabel = actionTitle.text
        UIAccessibility.post(notification: .announcement, argument: actionTitle.text)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.changeSession { try await self.cloud.signInAnonymously() }
            } catch {
                self.submitting = false
                self.actionTitle.text = "Sign in"
                self.submitControl?.accessibilityLabel = self.actionTitle.text
                self.showFeedback(error.localizedDescription)
            }
        }
    }

    private func showAccount(_ id: UUID) {
        header("Account")
        body.addArrangedSubview(adaptive([
            Print.shortcut("My profile", art: "Walker", on: .lemonade) { [weak self] in self?.push(ProfilePage(id)) },
            Print.shortcut("Messages", art: "Mailbox", on: .cornflower) { [weak self] in self?.push(InboxPage()) }
        ]))
        body.addArrangedSubview(Print.link("Blocked people") { [weak self] in self?.push(BlockedPage()) })
        let heading = Print.display("Street etiquette", size: 23)
        let rules = Print.text("Avoid identifiable bystanders, private addresses and license plates. No harassment, spam or stolen work. Use Report or Block on City wall.", size: 16)
        body.addArrangedSubview(Print.column([heading, rules], gap: 6))
        if cloud.isDeviceAccount {
            body.addArrangedSubview(Print.text("Only this iPhone can access this account. Signing out ends access permanently. To remove your data, delete the account before signing out.", size: 16))
        }
        body.addArrangedSubview(Print.button("Sign out", orange: true) { [weak self] in self?.exitAccount(false) })
        body.addArrangedSubview(Print.link("Delete account") { [weak self] in self?.exitAccount(true) })
        body.addArrangedSubview(adaptive([siteLink("About Sisi", ""), siteLink("Terms", "terms/"), siteLink("Privacy", "privacy/")]))
    }

    private func siteLink(_ title: String, _ path: String) -> UIButton {
        Print.link(title) { [weak self] in
            guard let base = SitePage.base else {
                self?.notice(title, "This page is currently unavailable.")
                return
            }
            self?.push(SitePage(title, base.appending(path: path)))
        }
    }

    private func reset() {
        var next: [UIViewController] = [WalkNavigation.startPage()]
        if cloud.user != nil, inboxAfterSignIn {
            next.append(InboxPage(invite: invitationAfterSignIn))
        }
        navigationController?.setViewControllers(next, animated: true)
    }

    private func exitAccount(_ delete: Bool) {
        let explanation: String
        if delete {
            explanation = "This permanently removes your profile, posts and conversations, plus this account’s book, palettes and scores on this device. Your guest book stays separate."
        } else if cloud.isDeviceAccount {
            explanation = "You’ll permanently lose access to this account, including its book and messages. Your posts will stay online. To remove your data, cancel and choose Delete account."
        } else {
            explanation = "This version can’t sign back in to your previous account. A new sign-in creates a separate account. Signing out leaves your posts online."
        }
        notice(delete ? "Delete your account?" : "Sign out?", explanation,
               confirm: delete ? "Delete permanently" : "Sign out") { [weak self] in
            self?.performWork { [weak self] in
                guard let self else { return }
                try await self.changeSession { try await self.cloud.leave(deleting: delete) }
            }
        }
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
