#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// 隐藏的 WKWebView 作为"同源请求通道"：
// 与 crld.caiyicloud.com 同源，自动带 WAF cookie、自动过阿里云 JS 挑战
@interface WebBridge : NSObject

+ (instancetype)shared;

// 探测到 H5 实际使用的网关版本时回调（用于日志提示）
// 探测到版本：newVer 新值 / oldVer 切换前的值
@property (nonatomic, copy) void (^onVersionDetected)(NSString *newVer, NSString *oldVer);
// 4 次探测都拿不到版本时的回调
@property (nonatomic, copy) void (^onVersionProbeFailed)(NSString *currentVer);

- (void)attachTo:(UIView *)host;
- (void)loadHome;
- (BOOL)ready;

// GET 请求（JSON）
- (void)get:(NSString *)path
     params:(NSDictionary *)params
 completion:(void (^)(id json, NSString *raw))done;

// POST 请求（JSON body）
- (void)post:(NSString *)path
      params:(NSDictionary *)params
        body:(NSDictionary *)body
  completion:(void (^)(id json, NSString *raw))done;

@end
