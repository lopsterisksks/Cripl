import Foundation
import UIKit
import WebKit
import TelegramCore

private final class PhantomInlineScriptProxy: NSObject, WKScriptMessageHandler {
    weak var target: PhantomInlinePlayer?
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if let state = message.body as? String {
            self.target?.stateChanged(state)
        }
    }
}

/// SoundCloud playing inside the profile row: one hidden web view with the official SoundCloud widget stays alive,
/// the row only draws the vinyl, the title and a play / pause button. Nothing is downloaded or re-hosted.
public final class PhantomInlinePlayer: NSObject {
    public static let shared = PhantomInlinePlayer()
    public static let didChange = Notification.Name("PhantomInlinePlayerDidChange")

    public private(set) var isPlaying = false
    public private(set) var title: String = "SoundCloud"

    private var web: WKWebView?
    private var loadedURL: String?
    private let proxy = PhantomInlineScriptProxy()

    public func prepare(trackURL: String) {
        guard PhantomStore.isSoundCloudURL(trackURL), self.loadedURL != trackURL,
              let encoded = trackURL.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return }
        self.loadedURL = trackURL
        self.isPlaying = false
        self.proxy.target = self
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(self.proxy, name: "phantom")
        let web = WKWebView(frame: CGRect(x: 0.0, y: 0.0, width: 320.0, height: 180.0), configuration: config)
        web.alpha = 0.01
        web.isUserInteractionEnabled = false
        self.web?.removeFromSuperview()
        self.web = web
        UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow }) })
            .first?.insertSubview(web, at: 0)
        let html = """
        <html><head><meta name="viewport" content="width=device-width, initial-scale=1"></head><body style="margin:0">
        <iframe id="w" allow="autoplay" style="width:100%;height:166px;border:0" src="https://w.soundcloud.com/player/?url=\(encoded)&auto_play=false&show_teaser=false"></iframe>
        <script src="https://w.soundcloud.com/player/api.js"></script>
        <script>
        window.onload=function(){var w=SC.Widget(document.getElementById('w'));window.phantomWidget=w;
        function post(s){window.webkit.messageHandlers.phantom.postMessage(s)}
        w.bind(SC.Widget.Events.PLAY,function(){post('play')});
        w.bind(SC.Widget.Events.PAUSE,function(){post('pause')});
        w.bind(SC.Widget.Events.FINISH,function(){post('pause')});
        w.bind(SC.Widget.Events.READY,function(){w.getCurrentSound(function(s){if(s&&s.title){post('title:'+s.title)}})});};
        </script></body></html>
        """
        web.loadHTMLString(html, baseURL: URL(string: "https://soundcloud.com/"))
    }

    public func toggle() {
        self.web?.evaluateJavaScript("window.phantomWidget && window.phantomWidget.toggle();", completionHandler: nil)
    }

    fileprivate func stateChanged(_ state: String) {
        if state.hasPrefix("title:") {
            self.title = String(state.dropFirst(6))
        } else {
            self.isPlaying = (state == "play")
        }
        NotificationCenter.default.post(name: PhantomInlinePlayer.didChange, object: nil)
    }
}
