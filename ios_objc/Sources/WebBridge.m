#import "WebBridge.h"
#import "API.h"
#import <WebKit/WebKit.h>

@interface WebBridge () <WKScriptMessageHandler, WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) NSMutableDictionary *callbacks;
@property (nonatomic, strong) NSMutableArray *pending;
@property (nonatomic, assign) NSInteger seq;
@property (nonatomic, assign) BOOL loaded;
@end

@implementation WebBridge

+ (instancetype)shared {
    static WebBridge *i = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ i = [[WebBridge alloc] init]; });
    return i;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _callbacks = [NSMutableDictionary dictionary];
        _pending = [NSMutableArray array];
        _seq = 1;
        WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
        WKUserContentController *ucc = [[WKUserContentController alloc] init];
        [ucc addScriptMessageHandler:self name:@"bridge"];
        // 关键：页面加载前注入 hook，抓 H5 自己发出的请求里的 ver（自动跟随平台版本）
        NSString *verJS =
            @"(function(){"
            "window.__h5_ver=window.__h5_ver||'';"
            "function grab(u){try{var m=String(u).match(/[?&]ver=(4\.[0-9]+\.[0-9]+)/);"
            "if(m&&m[1]){window.__h5_ver=m[1];}}catch(e){}}"
            "var of=window.fetch;"
            "window.fetch=function(i,init){try{grab((i&&i.url)?i.url:i);}catch(e){}"
            "return of.apply(this,arguments);};"
            "var oo=XMLHttpRequest.prototype.open;"
            "XMLHttpRequest.prototype.open=function(m,u){try{grab(u);}catch(e){}"
            "return oo.apply(this,arguments);};"
            "})();";
        [ucc addUserScript:[[WKUserScript alloc] initWithSource:verJS
                                                  injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                               forMainFrameOnly:NO]];
        cfg.userContentController = ucc;
        _web = [[WKWebView alloc] initWithFrame:CGRectMake(0, 0, 1, 1) configuration:cfg];
        // 与网页端一致的 UA，避免服务端按客户端类型分流返回不同字段
        _web.customUserAgent = @"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                               @"(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
        _web.alpha = 0.02;
        _web.userInteractionEnabled = NO;
        _web.navigationDelegate = self;
    }
    return self;
}

- (void)attachTo:(UIView *)host {
    if (_web.superview != host) {
        [host addSubview:_web];
        _web.translatesAutoresizingMaskIntoConstraints = NO;
        [NSLayoutConstraint activateConstraints:@[
            [_web.widthAnchor constraintEqualToConstant:1],
            [_web.heightAnchor constraintEqualToConstant:1],
            [_web.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
            [_web.bottomAnchor constraintEqualToAnchor:host.bottomAnchor constant:-1],
        ]];
    }
    if (!_loaded) [self loadHome];
}

- (void)loadHome {
    _loaded = NO;
    [_web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:GW_HOST]]];
}

- (BOOL)ready { return _loaded; }

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    _loaded = YES;
    // 页面加载完成后启动网关版本探测（固定 2 秒间隔，最多 4 次）
    __weak typeof(self) ws0 = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        WebBridge *m0 = ws0; if (!m0) return;
        [m0 detectH5VersionAttempt:1];
    });
    NSArray *jobs = [_pending copy];
    [_pending removeAllObjects];
    for (dispatch_block_t b in jobs) b();
}

// 读取 H5 页面实际使用的 ver（由注入脚本记录在 window.__h5_ver）
// 固定间隔 2 秒探测 4 次（只读本地变量，不发请求，无风控影响）
- (void)detectH5VersionAttempt:(NSInteger)attempt {
    __weak typeof(self) ws = self;
    [_web evaluateJavaScript:@"window.__h5_ver || ''" completionHandler:^(id r, NSError *e) {
        WebBridge *me = ws; if (!me) return;
        NSString *v = [r isKindOfClass:[NSString class]] ? (NSString *)r : @"";
        BOOL valid = (v.length >= 5 && v.length <= 12 && [v hasPrefix:@"4."]);
        if (valid) {
            NSArray *parts = [v componentsSeparatedByString:@"."];
            valid = (parts.count == 3);
        }
        if (valid) {
            NSString *before = [API currentVer];       // 切换前的有效值
            NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
            [d setObject:v forKey:@"h5_ver"];
            [d synchronize];
            if (me.onVersionDetected) me.onVersionDetected(v, before);
            return;
        }
        if (attempt < 4) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                WebBridge *m2 = ws; if (!m2) return;
                [m2 detectH5VersionAttempt:attempt + 1];
            });
        } else {
            if (me.onVersionProbeFailed) me.onVersionProbeFailed([API currentVer]);
        }
    }];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    _loaded = NO;
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    _loaded = NO;
}

#pragma mark - WEB 端公共参数（H5 实测：terminalSrc/src=WEB, ver=4.71.7，不带 appId/merchantId）
- (NSString *)queryString:(NSDictionary *)params {
    NSMutableDictionary *q = [@{@"currency": @"CNY", @"lang": @"zh",
                                @"terminalSrc": @"WEB", @"utcOffset": @"480",
                                @"ver": [API currentVer], @"src": @"WEB"} mutableCopy];
    if (params.count) [q addEntriesFromDictionary:params];
    NSMutableArray *pairs = [NSMutableArray array];
    for (NSString *k in q) {
        [pairs addObject:[NSString stringWithFormat:@"%@=%@", k, q[k]]];
    }
    return [pairs componentsJoinedByString:@"&"];
}

- (void)whenReady:(dispatch_block_t)job {
    if (_loaded) { job(); return; }
    [_pending addObject:[job copy]];
    if (_web.URL == nil || ![[_web.URL absoluteString] containsString:@"caiyicloud"]) {
        [self loadHome];
    }
}

#pragma mark - 请求（同源，浏览器环境，自动过 WAF）
- (void)get:(NSString *)path params:(NSDictionary *)params completion:(void (^)(id, NSString *))done {
    NSString *url = [NSString stringWithFormat:@"%@?%@", path, [self queryString:params]];
    NSString *token = [API shared].token ?: @"";
    NSString *js = [NSString stringWithFormat:
        @"(function(){var u='%@';var tk='%@';"
        "var o=(location.origin||'');"
        "if(o.indexOf('caiyicloud')<0){window.webkit.messageHandlers.bridge.postMessage({k:'__CB__',t:'ERR not_on_site '+o});return;}"
        "fetch(u,{credentials:'include',headers:{'access-token':tk,'src':'WEB','terminal-src':'WEB','utc-offset':'480','ver':'%@'}})"
        ".then(function(r){return r.text();})"
        ".then(function(t){window.webkit.messageHandlers.bridge.postMessage({k:'__CB__',t:t});})"
        ".catch(function(e){window.webkit.messageHandlers.bridge.postMessage({k:'__CB__',t:'ERR '+e});});})();",
        url, token, [API currentVer]];
    [self run:js completion:done];
}

- (void)post:(NSString *)path params:(NSDictionary *)params body:(NSDictionary *)body
  completion:(void (^)(id, NSString *))done {
    NSString *url = [NSString stringWithFormat:@"%@?%@", path, [self queryString:params]];
    NSString *token = [API shared].token ?: @"";
    NSString *bodyJSON = @"{}";
    if (body) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        if (d) bodyJSON = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    }
    bodyJSON = [bodyJSON stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    bodyJSON = [bodyJSON stringByReplacingOccurrencesOfString:@"'" withString:@"\\'"];
    NSString *js = [NSString stringWithFormat:
        @"(function(){var u='%@';var tk='%@';var b='%@';"
        "var o=(location.origin||'');"
        "if(o.indexOf('caiyicloud')<0){window.webkit.messageHandlers.bridge.postMessage({k:'__CB__',t:'ERR not_on_site '+o});return;}"
        "fetch(u,{method:'POST',credentials:'include',headers:{'access-token':tk,'src':'WEB','terminal-src':'WEB','utc-offset':'480','ver':'%@','content-type':'application/json'},body:b})"
        ".then(function(r){return r.text();})"
        ".then(function(t){window.webkit.messageHandlers.bridge.postMessage({k:'__CB__',t:t});})"
        ".catch(function(e){window.webkit.messageHandlers.bridge.postMessage({k:'__CB__',t:'ERR '+e});});})();",
        url, token, bodyJSON, [API currentVer]];
    __weak typeof(self) wsP = self;
    [self run:js completion:^(id j, NSString *raw) {
        WebBridge *me = wsP; if (!me) return;
        if (j == nil) {
            // 请求失败：把实际发出去的 URL / BODY / 服务端原文一并带出
            NSString *diag = [NSString stringWithFormat:@"URLOK[%@]\nBODY[%@]\nRAW[%@]",
                              url, bodyJSON, raw ?: @""];
            done(nil, diag);
        } else {
            done(j, raw);
        }
    }];
}

- (void)run:(NSString *)jsJson completion:(void (^)(id, NSString *))done {
    NSString *key = [NSString stringWithFormat:@"cb%ld", (long)(_seq++)];
    self.callbacks[key] = [done copy];
    NSString *script = [jsJson stringByReplacingOccurrencesOfString:@"__CB__" withString:key];
    __weak typeof(self) ws = self;
    [self whenReady:^{
        [ws.web evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
            if (!error) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                void (^cb)(id, NSString *) = ws.callbacks[key];
                if (cb) cb(nil, [NSString stringWithFormat:@"JS错误 %@", error.localizedDescription]);
                [ws.callbacks removeObjectForKey:key];
            });
        }];
    }];
}

#pragma mark - message
- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m {
    NSDictionary *d = m.body;
    if (![d isKindOfClass:[NSDictionary class]]) return;
    NSString *k = d[@"k"];
    NSString *t = d[@"t"];
    if (![k isKindOfClass:[NSString class]] || ![t isKindOfClass:[NSString class]]) return;
    void (^cb)(id, NSString *) = self.callbacks[k];
    if (!cb) return;
    [self.callbacks removeObjectForKey:k];
    id json = nil;
    if (t.length) {
        json = [NSJSONSerialization JSONObjectWithData:[t dataUsingEncoding:NSUTF8StringEncoding]
                                               options:0 error:nil];
    }
    dispatch_async(dispatch_get_main_queue(), ^{ cb(json, t); });
}

@end
