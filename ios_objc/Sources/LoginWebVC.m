#import "LoginWebVC.h"
#import "API.h"
#import "Theme.h"
#import <WebKit/WebKit.h>

@interface LoginWebVC () <WKScriptMessageHandler, WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) NSString *hookedToken;
@property (nonatomic, strong) NSString *hookedCookie;
@property (nonatomic, strong) UILabel *status;
@end

@implementation LoginWebVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"今日有票";
    self.view.backgroundColor = [Theme paper];

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"取消" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(onCancel)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"完成" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(onFinish)];

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.allowsInlineMediaPlayback = YES;
    WKUserContentController *ucc = [[WKUserContentController alloc] init];
    [ucc addScriptMessageHandler:self name:@"cyy"];
    [ucc addUserScript:[[WKUserScript alloc] initWithSource:[self hookJS]
                                              injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                           forMainFrameOnly:NO]];
    cfg.userContentController = ucc;

    _web = [[WKWebView alloc] initWithFrame:CGRectZero configuration:cfg];
    _web.translatesAutoresizingMaskIntoConstraints = NO;
    _web.navigationDelegate = self;
    [self.view addSubview:_web];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_web.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_web.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_web.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_web.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    [_web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:GW_HOST]]];
}

- (void)dealloc {
    @try { [_web.configuration.userContentController removeScriptMessageHandlerForName:@"cyy"]; }
    @catch (NSException *e) {}
}

- (NSString *)hookJS {
    return @"(function(){"
    "window.__cyy_reqs=[];"
    "function rec(m,u,h){try{"
    "if(!u||String(u).indexOf('/cyy')<0)return;"
    "var names=[];"
    "if(h){"
    "if(h instanceof Headers){h.forEach(function(v,k){names.push(k);});}"
    "else if(Array.isArray(h)){for(var a=0;a<h.length;a++){names.push(String(h[a][0]));}}"
    "else{for(var b in h){names.push(b);}}"
    "}"
    "window.__cyy_reqs.push((m||'GET')+' '+String(u).slice(0,140)+' ['+names.join(',')+']');"
    "if(window.__cyy_reqs.length>60)window.__cyy_reqs.shift();"
    "}catch(e){}}"
    "function push(t,c){try{"
    "if(t){window.__cyy_token=t;}"
    "window.webkit.messageHandlers.cyy.postMessage({token:t||'',cookie:document.cookie||''});"
    "}catch(e){}}"
    "var of=window.fetch;"
    "window.fetch=function(i,init){try{"
    "var u=(i&&i.url)?i.url:i;"
    "rec((init&&init.method)||'GET',u,init&&init.headers);"
    "var h=init&&init.headers;if(h){"
    "if(h instanceof Headers){var t=h.get('access-token');if(t)push(t);}"
    "else if(Array.isArray(h)){for(var j=0;j<h.length;j++){if(String(h[j][0]).toLowerCase()==='access-token')push(h[j][1]);}}"
    "else{for(var k in h){if(String(k).toLowerCase()==='access-token')push(h[k]);}}"
    "}}catch(e){}return of.apply(this,arguments);};"
    "var oo=XMLHttpRequest.prototype.open;"
    "XMLHttpRequest.prototype.open=function(m,u){try{this.__m=m;this.__u=u;rec(m,u,null);}catch(e){}"
    "return oo.apply(this,arguments);};"
    "var ox=XMLHttpRequest.prototype.setRequestHeader;"
    "XMLHttpRequest.prototype.setRequestHeader=function(k,v){try{"
    "if(String(k).toLowerCase()==='access-token')push(v);}catch(e){}"
    "return ox.apply(this,arguments);};"
    "function scan(){try{for(var i=0;i<localStorage.length;i++){"
    "var v=localStorage.getItem(localStorage.key(i))||'';"
    "var mm=v.match(/eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+/);"
    "if(mm&&mm[0].length>60){push(mm[0]);return;}}}catch(e){}}"
    "setInterval(function(){scan();push('','');},1500);"
    "})();";
}

#pragma mark - message
- (void)userContentController:(WKUserContentController *)c
      didReceiveScriptMessage:(WKScriptMessage *)m {
    NSDictionary *d = m.body;
    if (![d isKindOfClass:[NSDictionary class]]) return;
    NSString *t = d[@"token"];
    NSString *ck = d[@"cookie"];
    if ([t isKindOfClass:[NSString class]] && t.length > 20) self.hookedToken = t;
    if ([ck isKindOfClass:[NSString class]] && ck.length > 0) self.hookedCookie = ck;
}

#pragma mark - actions
- (void)onCancel {
    [self.presentingViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)onFinish {
    __weak typeof(self) ws = self;

    // 先把 hook 到的请求清单取出来（用于定位真实私有接口）
    [_web evaluateJavaScript:@"JSON.stringify(window.__cyy_reqs||[])" completionHandler:^(id reqList, NSError *e1) {
        NSString *reqs = [reqList isKindOfClass:[NSString class]] ? reqList : @"[]";

        WKHTTPCookieStore *cs = ws.web.configuration.websiteDataStore.httpCookieStore;
        [cs getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
            NSMutableArray *pairs = [NSMutableArray array];
            for (NSHTTPCookie *c in cookies) {
                if (c.name.length && c.value.length) {
                    [pairs addObject:[NSString stringWithFormat:@"%@=%@", c.name, c.value]];
                }
            }
            NSString *ckAll = [pairs componentsJoinedByString:@"; "];
            if (ws.hookedCookie.length) {
                ckAll = ckAll.length ? [NSString stringWithFormat:@"%@; %@", ckAll, ws.hookedCookie]
                                     : ws.hookedCookie;
            }
            [ws.web evaluateJavaScript:@"window.__cyy_token || ''" completionHandler:^(id res, NSError *e) {
                NSString *tk = [res isKindOfClass:[NSString class]] ? res : @"";
                if (tk.length < 20) tk = ws.hookedToken ?: @"";
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (tk.length < 20) {
                        UIAlertController *ac = [UIAlertController
                            alertControllerWithTitle:@"还没抓到 token"
                                             message:@"请先在网页里完成登录，再点「完成」"
                                      preferredStyle:UIAlertControllerStyleAlert];
                        [ac addAction:[UIAlertAction actionWithTitle:@"知道了"
                                                              style:UIAlertActionStyleDefault handler:nil]];
                        [ws presentViewController:ac animated:YES completion:nil];
                        return;
                    }
                    if (ws.onDiag) ws.onDiag(reqs);      // 只有真拿到 token 才算登录数据获取成功
                    if (ws.onDone) ws.onDone(tk, ckAll ?: @"");
                    [ws.presentingViewController dismissViewControllerAnimated:YES completion:nil];
                });
            }];
        }];
    }];
}

@end
