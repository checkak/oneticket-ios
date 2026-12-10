//
//  API.h —— 网关客户端（WebBridge 同源请求，绕 WAF）
//
#import <Foundation/Foundation.h>

extern NSString *const GW_HOST;
extern NSString *const GW_MERCHANT;
extern NSString *const GW_APPID;
extern NSString *const GW_SITE;
extern NSString *const GW_CITY;
extern NSString *const GW_VER;

@interface API : NSObject

@property (nonatomic, strong) NSString *token;
@property (nonatomic, strong) NSString *cookie;

+ (instancetype)shared;

// 当前网关版本：优先用从 H5 自动探测到的值，否则用内置常量
+ (NSString *)currentVer;
+ (NSString *)cachedVerRaw;
+ (void)resetCachedVer;

- (void)loadAuth;
- (void)saveAuth;
- (BOOL)importCurl:(NSString *)text;

- (void)profile:(void (^)(NSString *nickname, NSError *err))done;

- (void)search:(NSString *)kw completion:(void (^)(NSArray *items, NSError *err))done;
- (void)sessions:(NSString *)showId completion:(void (^)(NSArray *items, NSError *err))done;

// 开售倒计时：返回 { sessionId: "MM-dd HH:mm" }（countdownSessionVOS 为空则为空字典）
- (void)countdown:(NSString *)showId
       completion:(void (^)(NSDictionary *sessionSaleTimes, NSError *err))done;
- (void)seatPlans:(NSString *)showId session:(NSString *)sessionId
       completion:(void (^)(NSArray *items, NSError *err))done;

// 观演人：H5 实测需要 bizId(sessionId) + bizType=SHOW_SESSION
- (void)audiencesForSession:(NSString *)sessionId
                 completion:(void (^)(NSArray *items, NSString *diag, NSError *err))done;
- (void)audiences:(void (^)(NSArray *items, NSString *diag, NSError *err))done;

// 下单：audIds 为空则单张游客票；否则一人一票
- (void)createOrder:(NSString *)showId session:(NSString *)sessionId sku:(NSString *)skuId
              price:(double)price audiences:(NSArray *)audIds
         completion:(void (^)(NSDictionary *json, NSInteger httpCode, NSString *raw))done;

@end
