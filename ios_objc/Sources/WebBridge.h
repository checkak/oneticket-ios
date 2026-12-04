#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// 用一个隐藏的 WKWebView 作为"同源请求通道"：
// 与 crld.caiyicloud.com 同源 → 自动带 WAF cookie、自动过阿里云 JS 挑战
@interface WebBridge : NSObject

+ (instancetype)shared;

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
