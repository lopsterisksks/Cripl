import Foundation
import UIKit
import WebKit
import TelegramCore

/// SoundCloud inside the app: the official SoundCloud widget (w.soundcloud.com) in a web view, plus a vinyl that spins
/// while the widget reports PLAY. Audio comes from SoundCloud's own player; nothing is downloaded or re-hosted.
/// WKUserContentController keeps its handler alive, so a direct `self` would never be released. This proxy holds `self` weakly.
private final class PhantomScriptProxy: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        self.target?.userContentController(userContentController, didReceive: message)
    }
}

public final class PhantomPlayerController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate {
    private let trackURL: String
    private let spinEnabled: Bool
    private let vinyl = PhantomVinylView()
    private let web: WKWebView
    private let proxy: PhantomScriptProxy

    public init(trackURL: String, spinEnabled: Bool) {
        self.trackURL = trackURL
        self.spinEnabled = spinEnabled
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // The handler must be registered BEFORE the web view is created: the view copies the configuration.
        let proxy = PhantomScriptProxy()
        config.userContentController.add(proxy, name: "phantom")
        self.proxy = proxy
        self.web = WKWebView(frame: .zero, configuration: config)
        super.init(nibName: nil, bundle: nil)
        self.proxy.target = self
        self.web.navigationDelegate = self
        self.modalPresentationStyle = .pageSheet
    }

    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        self.web.configuration.userContentController.removeScriptMessageHandler(forName: "phantom")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        let palette = PhantomLook.currentPalette
        self.view.backgroundColor = palette.background
        self.vinyl.applyPalette(palette)
        self.view.addSubview(self.vinyl)
        self.web.isOpaque = false
        self.web.backgroundColor = .clear
        self.web.scrollView.isScrollEnabled = false
        self.view.addSubview(self.web)

        guard PhantomStore.isSoundCloudURL(self.trackURL),
              let encoded = self.trackURL.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return }
        let html = """
        <html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>html,body{margin:0;background:transparent}iframe{width:100%;height:166px;border:0}</style></head><body>
        <iframe id="w" allow="autoplay" src="https://w.soundcloud.com/player/?url=\(encoded)&color=%23\(self.hex(palette.accent))&auto_play=false&show_teaser=false"></iframe>
        <script src="https://w.soundcloud.com/player/api.js"></script>
        <script>
        window.onload=function(){var w=SC.Widget(document.getElementById('w'));
        function post(s){window.webkit.messageHandlers.phantom.postMessage(s)}
        w.bind(SC.Widget.Events.PLAY,function(){post('play')});
        w.bind(SC.Widget.Events.PAUSE,function(){post('pause')});
        w.bind(SC.Widget.Events.FINISH,function(){post('pause')});};
        </script></body></html>
        """
        self.web.loadHTMLString(html, baseURL: URL(string: "https://soundcloud.com/"))
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if self.isBeingDismissed || self.presentingViewController == nil {
            // stop the music when the sheet is closed
            self.web.loadHTMLString("", baseURL: nil)
            self.vinyl.stop()
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = self.view.bounds.width
        let side = min(w - 80.0, 260.0)
        self.vinyl.frame = CGRect(x: (w - side) / 2.0, y: 48.0, width: side, height: side)
        self.web.frame = CGRect(x: 12.0, y: self.vinyl.frame.maxY + 28.0, width: w - 24.0, height: 170.0)
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let state = message.body as? String else { return }
        self.vinyl.setSpinning(self.spinEnabled && state == "play")
    }

    /// The sheet only ever shows the SoundCloud widget: the top-level page may not navigate anywhere else.
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let frame = navigationAction.targetFrame, !frame.isMainFrame {
            decisionHandler(.allow)
            return
        }
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "about" {
            decisionHandler(.allow)
        } else if scheme == "https", let host = url.host?.lowercased(), host == "soundcloud.com" || host.hasSuffix(".soundcloud.com") {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
        }
    }

    private func hex(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
