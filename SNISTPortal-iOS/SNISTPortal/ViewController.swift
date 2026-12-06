import UIKit
import WebKit
import AudioToolbox
import QuickLook

/// SNIST Student Portal (iPhone) — opens the college's official SAP Fiori launchpad
/// inside the app. Students log in on SAP's own login page; the app never reads,
/// stores or sends their username or password.
final class ViewController: UIViewController {

    /// The official portal. Change this one line if the address ever changes.
    static let homeURL = URL(string:
        "https://sapfprd.sreenidhi.edu.in:5200/sap/bc/ui2/flp?sap-client=500&sap-language=EN#Shell-home")!

    /// Plays the click sound when a tile, button, link or menu option is tapped (not on scroll / empty space).
    static let tapJS = """
    (function(){if(window.__snistTap)return;window.__snistTap=true;
    var sel='a,button,select,input[type=button],input[type=submit],input[type=checkbox],input[type=radio],'+
    '[role=button],[role=link],[role=menuitem],[role=tab],[role=option],[role=checkbox],[role=radio],'+
    '[role=switch],[role=treeitem],.sapMGT,.sapUshellTile,.sapMLIBActionable';
    document.addEventListener('click',function(e){try{var t=e.target;
    if(t&&t.closest&&t.closest(sel)&&window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.tap){
    window.webkit.messageHandlers.tap.postMessage(1);}}catch(x){}},true);})();
    """

    private static let brand = UIColor(named: "Brand") ?? UIColor(red: 0x2A/255, green: 0x16/255, blue: 0x59/255, alpha: 1)
    private static let gold = UIColor(red: 0xD4/255, green: 0xAF/255, blue: 0x37/255, alpha: 1)
    private static let softGold = UIColor(red: 0xF3/255, green: 0xD3/255, blue: 0x6B/255, alpha: 1)
    private static let royal = UIColor(red: 0x5B/255, green: 0x2C/255, blue: 0x9E/255, alpha: 1)

    private var webView: WKWebView!
    private var popups: [(container: UIView, web: WKWebView)] = []   // "new windows" opened by tiles
    private var progressObservers: [NSKeyValueObservation] = []
    private let progressBar = UIProgressView(progressViewStyle: .bar)
    private let errorView = UIView()

    private var tapSound: SystemSoundID = 0
    private var lastTap: TimeInterval = 0
    private var downloadedFile: URL?

    // Intro
    private let introView = UIView()
    private let glowHost = UIView()
    private let glowLayer = CAGradientLayer()
    private let logoView = UIImageView()
    private let shineLayer = CAGradientLayer()
    private let introSubtitle = UILabel()
    private var introMinDone = false
    private var pageReady = false

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    // MARK: - Setup

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Self.brand
        loadTapSound()

        webView = makeWebView(configuration: makeConfiguration())
        view.addSubview(webView)
        pinToSafeArea(webView)

        setupProgressBar()
        setupErrorView()
        setupIntro()

        webView.load(URLRequest(url: Self.homeURL))
        startIntro()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        glowLayer.frame = glowHost.bounds
    }

    private func makeConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        let content = WKUserContentController()
        content.add(WeakScriptHandler(self), name: "tap")
        content.addUserScript(WKUserScript(source: Self.tapJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        config.userContentController = content
        config.websiteDataStore = .default()                 // keeps students logged in
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.allowsInlineMediaPlayback = true
        config.applicationNameForUserAgent = "Version/17.0 Mobile/15E148 Safari/604.1"  // look like Safari
        return config
    }

    private func makeWebView(configuration: WKWebViewConfiguration) -> WKWebView {
        let w = WKWebView(frame: .zero, configuration: configuration)
        w.navigationDelegate = self
        w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = true        // swipe from the edge to go back
        w.translatesAutoresizingMaskIntoConstraints = false
        w.backgroundColor = UIColor(white: 0.97, alpha: 1)
        if #available(iOS 16.4, *) { w.isInspectable = true } // Safari > Develop for debugging
        progressObservers.append(w.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
            self?.updateProgress(for: wv)
        })
        return w
    }

    private func pinToSafeArea(_ v: UIView) {
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: g.topAnchor),
            v.bottomAnchor.constraint(equalTo: g.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: g.leadingAnchor),
            v.trailingAnchor.constraint(equalTo: g.trailingAnchor),
        ])
    }

    /// The page the student is looking at: the newest popup, or the launchpad.
    private func current() -> WKWebView { popups.last?.web ?? webView }

    // MARK: - Loading bar

    private func setupProgressBar() {
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.progressTintColor = Self.royal
        progressBar.trackTintColor = .clear
        view.addSubview(progressBar)
        NSLayoutConstraint.activate([
            progressBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            progressBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 3),
        ])
    }

    private func updateProgress(for wv: WKWebView) {
        guard wv === current() else { return }
        let p = Float(wv.estimatedProgress)
        progressBar.isHidden = p >= 1
        progressBar.setProgress(p, animated: true)
    }

    // MARK: - "Can't reach the portal" screen

    private func setupErrorView() {
        errorView.translatesAutoresizingMaskIntoConstraints = false
        errorView.backgroundColor = UIColor(white: 0.97, alpha: 1)
        errorView.isHidden = true
        view.addSubview(errorView)
        pinToSafeArea(errorView)

        let icon = UIImageView(image: UIImage(systemName: "wifi.slash"))
        icon.tintColor = .gray
        icon.contentMode = .scaleAspectFit
        icon.heightAnchor.constraint(equalToConstant: 56).isActive = true

        let title = UILabel()
        title.text = "Can't reach the portal"
        title.font = .boldSystemFont(ofSize: 20)
        title.textColor = UIColor(white: 0.2, alpha: 1)

        let body = UILabel()
        body.text = "Check your internet connection. If you're online, the college server may be down for a moment."
        body.font = .systemFont(ofSize: 15)
        body.textColor = .gray
        body.numberOfLines = 0
        body.textAlignment = .center

        let retry = UIButton(type: .system)
        retry.setTitle("Try again", for: .normal)
        retry.titleLabel?.font = .boldSystemFont(ofSize: 16)
        retry.backgroundColor = Self.royal
        retry.setTitleColor(.white, for: .normal)
        retry.layer.cornerRadius = 10
        retry.contentEdgeInsets = UIEdgeInsets(top: 10, left: 28, bottom: 10, right: 28)
        retry.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [icon, title, body, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        errorView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: errorView.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: errorView.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: errorView.trailingAnchor, constant: -32),
        ])
    }

    @objc private func retryTapped() {
        errorView.isHidden = true
        let w = current()
        if w.url == nil || w.url?.absoluteString.hasPrefix("about:") == true {
            w.load(URLRequest(url: Self.homeURL))
        } else {
            w.reload()
        }
    }

    // MARK: - Popup windows (tiles that open "a new window")

    private func openPopup(configuration: WKWebViewConfiguration) -> WKWebView {
        let container = UIView()
        container.backgroundColor = Self.brand
        container.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(container, belowSubview: progressBar)   // under loading bar / error / intro
        pinToSafeArea(container)

        let bar = UIView()
        bar.backgroundColor = Self.brand
        bar.translatesAutoresizingMaskIntoConstraints = false

        let back = UIButton(type: .system)
        back.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        back.tintColor = .white
        back.addTarget(self, action: #selector(popupBackTapped), for: .touchUpInside)

        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.tintColor = .white
        close.addTarget(self, action: #selector(popupCloseTapped), for: .touchUpInside)

        for b in [back, close] { b.translatesAutoresizingMaskIntoConstraints = false; bar.addSubview(b) }

        let popup = makeWebView(configuration: configuration)
        container.addSubview(bar)
        container.addSubview(popup)

        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: container.topAnchor),
            bar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 44),
            back.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 8),
            back.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            back.widthAnchor.constraint(equalToConstant: 44),
            back.heightAnchor.constraint(equalToConstant: 44),
            close.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -8),
            close.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),
            popup.topAnchor.constraint(equalTo: bar.bottomAnchor),
            popup.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            popup.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            popup.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        popups.append((container, popup))
        return popup
    }

    @objc private func popupBackTapped() {
        let w = current()
        if w.canGoBack { w.goBack() } else { closePopup(w) }
    }

    @objc private func popupCloseTapped() { closePopup(current()) }

    private func closePopup(_ web: WKWebView) {
        guard let i = popups.firstIndex(where: { $0.web === web }) else { return }
        let p = popups.remove(at: i)
        p.web.stopLoading()
        p.container.removeFromSuperview()
        errorView.isHidden = true
        progressBar.isHidden = true
    }

    // MARK: - Tap sound

    private func loadTapSound() {
        if let url = Bundle.main.url(forResource: "tap", withExtension: "wav") {
            AudioServicesCreateSystemSoundID(url as CFURL, &tapSound)
        }
    }

    fileprivate func playTap() {
        guard tapSound != 0 else { return }
        let now = Date().timeIntervalSince1970
        guard now - lastTap > 0.09 else { return }         // one sound per tap
        lastTap = now
        AudioServicesPlaySystemSound(tapSound)            // stays silent when the ring/silent switch is on silent
    }

    // MARK: - Opening animation (logo pop, gold glow, flowing shine)

    private func setupIntro() {
        introView.backgroundColor = Self.brand
        introView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(introView)
        NSLayoutConstraint.activate([
            introView.topAnchor.constraint(equalTo: view.topAnchor),
            introView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            introView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            introView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        glowHost.translatesAutoresizingMaskIntoConstraints = false
        glowLayer.type = .radial
        glowLayer.colors = [Self.softGold.withAlphaComponent(0.75).cgColor,
                            Self.gold.withAlphaComponent(0.30).cgColor,
                            Self.gold.withAlphaComponent(0.0).cgColor]
        glowLayer.locations = [0, 0.45, 1]
        glowLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        glowLayer.endPoint = CGPoint(x: 1, y: 1)
        glowHost.layer.addSublayer(glowLayer)
        introView.addSubview(glowHost)

        logoView.image = UIImage(named: "Logo")
        logoView.contentMode = .scaleAspectFill
        logoView.layer.cornerRadius = 132 * 16 / 72
        logoView.layer.masksToBounds = true
        logoView.translatesAutoresizingMaskIntoConstraints = false
        introView.addSubview(logoView)

        shineLayer.colors = [UIColor(white: 1, alpha: 0).cgColor,
                             UIColor(white: 1, alpha: 0.7).cgColor,
                             UIColor(white: 1, alpha: 0).cgColor]
        shineLayer.startPoint = CGPoint(x: 0, y: 0.5)
        shineLayer.endPoint = CGPoint(x: 1, y: 0.5)
        shineLayer.bounds = CGRect(x: 0, y: 0, width: 44, height: 220)
        shineLayer.position = CGPoint(x: -60, y: 66)       // waits off to the left
        shineLayer.setAffineTransform(CGAffineTransform(rotationAngle: 20 * .pi / 180))
        logoView.layer.addSublayer(shineLayer)

        introSubtitle.text = "Sreenidhi · SAP Student Services"
        introSubtitle.textColor = Self.softGold
        introSubtitle.font = .systemFont(ofSize: 14, weight: .medium)
        introSubtitle.translatesAutoresizingMaskIntoConstraints = false
        introView.addSubview(introSubtitle)

        NSLayoutConstraint.activate([
            logoView.centerXAnchor.constraint(equalTo: introView.centerXAnchor),
            logoView.centerYAnchor.constraint(equalTo: introView.centerYAnchor, constant: -20),
            logoView.widthAnchor.constraint(equalToConstant: 132),
            logoView.heightAnchor.constraint(equalToConstant: 132),
            glowHost.centerXAnchor.constraint(equalTo: logoView.centerXAnchor),
            glowHost.centerYAnchor.constraint(equalTo: logoView.centerYAnchor),
            glowHost.widthAnchor.constraint(equalToConstant: 230),
            glowHost.heightAnchor.constraint(equalToConstant: 230),
            introSubtitle.centerXAnchor.constraint(equalTo: introView.centerXAnchor),
            introSubtitle.topAnchor.constraint(equalTo: glowHost.bottomAnchor, constant: 0),
        ])
    }

    private func startIntro() {
        // 1. Logo pops in
        logoView.alpha = 0
        logoView.transform = CGAffineTransform(scaleX: 0.55, y: 0.55)
        UIView.animate(withDuration: 0.65, delay: 0, usingSpringWithDamping: 0.55,
                       initialSpringVelocity: 0.8, options: []) {
            self.logoView.alpha = 1
            self.logoView.transform = .identity
        }

        // 2. Gold glow fades in, then keeps breathing
        glowHost.alpha = 0
        glowHost.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
        UIView.animate(withDuration: 0.7, delay: 0.2, options: [.curveEaseOut]) {
            self.glowHost.alpha = 1
            self.glowHost.transform = .identity
        } completion: { _ in
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 1.0
            scale.toValue = 1.12
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1.0
            fade.toValue = 0.65
            let pulse = CAAnimationGroup()
            pulse.animations = [scale, fade]
            pulse.duration = 0.9
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.glowHost.layer.add(pulse, forKey: "pulse")
        }

        // 3. Shine flows across the logo, once
        let flow = CABasicAnimation(keyPath: "position.x")
        flow.fromValue = -35
        flow.toValue = 132 + 35
        flow.duration = 0.9
        flow.beginTime = CACurrentMediaTime() + 0.35
        flow.repeatCount = 1
        flow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        shineLayer.add(flow, forKey: "flow")

        // 4. Subtitle rises in
        introSubtitle.alpha = 0
        introSubtitle.transform = CGAffineTransform(translationX: 0, y: 14)
        UIView.animate(withDuration: 0.5, delay: 0.55, options: []) {
            self.introSubtitle.alpha = 1
            self.introSubtitle.transform = .identity
        }

        // Show at least 1.3 s, at most 4 s
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { self.introMinDone = true; self.maybeHideIntro() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { self.pageReady = true; self.maybeHideIntro() }
    }

    private func maybeHideIntro() {
        guard introView.superview != nil, introMinDone, pageReady else { return }
        UIView.animate(withDuration: 0.38, animations: {
            self.introView.alpha = 0
            self.introView.transform = CGAffineTransform(scaleX: 1.06, y: 1.06)
        }, completion: { _ in
            self.glowHost.layer.removeAllAnimations()
            self.introView.removeFromSuperview()
        })
    }

    // MARK: - Helpers

    private func present(_ alert: UIAlertController, orElse fallback: @escaping () -> Void) {
        if presentedViewController == nil, viewIfLoaded?.window != nil {
            present(alert, animated: true)
        } else {
            fallback()
        }
    }

    private func toast(_ text: String) {
        let a = UIAlertController(title: nil, message: text, preferredStyle: .alert)
        present(a, orElse: {})
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { a.dismiss(animated: true) }
    }
}

// MARK: - Navigation

extension ViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else {
            decisionHandler(.allow); return
        }
        // Web pages (portal, SBI payment gateway and its redirects) stay in the app.
        if ["http", "https", "about", "blob", "data", "javascript"].contains(scheme) {
            decisionHandler(navigationAction.shouldPerformDownload ? .download : .allow)
            return
        }
        // UPI, phone, email, maps links → the right app on the iPhone.
        decisionHandler(.cancel)
        UIApplication.shared.open(url) { ok in
            if !ok { self.toast("No app on this iPhone can open that link.") }
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if let http = navigationResponse.response as? HTTPURLResponse,
           let cd = http.value(forHTTPHeaderField: "Content-Disposition"),
           cd.lowercased().contains("attachment") {
            decisionHandler(.download); return
        }
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if webView === current() { errorView.isHidden = true }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === self.webView { pageReady = true; maybeHideIntro() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleLoadError(error, in: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleLoadError(error, in: webView)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    private func handleLoadError(_ error: Error, in web: WKWebView) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        if ns.domain == "WebKitErrorDomain" && (ns.code == 102 || ns.code == 204) { return } // download / handled
        if web === self.webView { pageReady = true; maybeHideIntro() }
        guard web === current() else { return }
        errorView.isHidden = false
    }
    // SSL errors are NOT overridden — a bad certificate is never silently accepted.
}

// MARK: - New windows and JavaScript alerts

extension ViewController: WKUIDelegate {

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        return openPopup(configuration: configuration)
    }

    func webViewDidClose(_ webView: WKWebView) {
        closePopup(webView)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(a, orElse: completionHandler)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(a, orElse: { completionHandler(false) })
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
        present(a, orElse: { completionHandler(nil) })
    }
}

// MARK: - Downloads (fee receipts, grade sheets) → saved in Files › On My iPhone › SNIST Portal

extension ViewController: WKDownloadDelegate, QLPreviewControllerDataSource {

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var dest = docs.appendingPathComponent(suggestedFilename)
        var n = 1
        while FileManager.default.fileExists(atPath: dest.path) {
            dest = docs.appendingPathComponent("\(n)-\(suggestedFilename)")
            n += 1
        }
        downloadedFile = dest
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {
        // A popup opened only to download a file is left blank — close it.
        if let top = popups.last?.web, top.url == nil || top.url?.absoluteString == "about:blank" {
            closePopup(top)
        }
        guard downloadedFile != nil else { return }
        let preview = QLPreviewController()
        preview.dataSource = self
        if presentedViewController == nil { present(preview, animated: true) }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        toast("Couldn't download this file.")
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
        downloadedFile == nil ? 0 : 1
    }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        downloadedFile! as NSURL
    }
}

// MARK: - Messages from the page (tap sound)

extension ViewController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "tap" { playTap() }
    }
}

/// Avoids a memory leak: WebKit holds script handlers strongly.
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
