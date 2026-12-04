import SwiftUI
import WebKit

// MARK: - WKWebView 封装：注入 hook，捕获 access-token / cookie
struct WebView: UIViewRepresentable {
    let url: String
    let onToken: (String, String) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true

        let hook = """
        (function(){
          function grab(u, h){
            try {
              var t = '';
              if (h) {
                if (h instanceof Headers) { t = h.get('access-token') || ''; }
                else if (Array.isArray(h)) {
                  for (var i=0;i<h.length;i++){ if(String(h[i][0]).toLowerCase()==='access-token') t=h[i][1]; }
                } else if (typeof h === 'object') {
                  for (var k in h) { if (k.toLowerCase()==='access-token') t=h[k]; }
                }
              }
              if (t) { window.webkit.messageHandlers.token.postMessage({token:t, cookie:document.cookie||''}); }
            } catch(e) {}
          }
          var of = window.fetch;
          window.fetch = function(input, init){
            try { grab(input && input.url ? input.url : input, init && init.headers); } catch(e){}
            return of.apply(this, arguments);
          };
          var ox = XMLHttpRequest.prototype.setRequestHeader;
          XMLHttpRequest.prototype.setRequestHeader = function(k, v){
            try { if (String(k).toLowerCase()==='access-token') {
              window.webkit.messageHandlers.token.postMessage({token:v, cookie:document.cookie||''});
            } } catch(e){}
            return ox.apply(this, arguments);
          };
        })();
        """

        let script = WKUserScript(source: hook, injectionTime: .atDocumentStart,
                                  forMainFrameOnly: false)
        cfg.userContentController.addUserScript(script)
        cfg.userContentController.add(context.coordinator, name: "token")

        let web = WKWebView(frame: .zero, configuration: cfg)
        web.customUserAgent = AppStore.shared.auth.userAgent
        if let u = URL(string: url) { web.load(URLRequest(url: u)) }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onToken: onToken) }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let onToken: (String, String) -> Void
        init(onToken: @escaping (String, String) -> Void) { self.onToken = onToken }

        func userContentController(_ c: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let d = message.body as? [String: Any],
                  let t = d["token"] as? String else { return }
            onToken(t, d["cookie"] as? String ?? "")
        }
    }
}
