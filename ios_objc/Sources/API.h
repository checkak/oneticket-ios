//
//  API.h —— 网关客户端（与 yipiaoda.py 一致）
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

- (void)loadAuth;
- (void)saveAuth;
- (BOOL)importCurl:(NSString *)text;

- (void)request:(NSString *)path
         method:(NSString *)method
         params:(NSDictionary *)params
           body:(NSDictionary *)body
     completion:(void (^)(id json, NSInteger code, NSString *raw, NSError *err))done;

- (void)search:(NSString *)kw completion:(void (^)(NSArray *items, NSError *err))done;
- (void)sessions:(NSString *)showId completion:(void (^)(NSArray *items, NSError *err))done;
- (void)seatPlans:(NSString *)showId session:(NSString *)sessionId
       completion:(void (^)(NSArray *items, NSError *err))done;
- (void)tryAudience:(NSArray *)paths index:(NSInteger)i diag:(NSString *)diag
               done:(void (^)(NSArray *items, NSString *diag, NSError *err))done;

- (void)audiences:(void (^)(NSArray *items, NSString *diag, NSError *err))done;

// 下单：audIds 为空则按游客单张下单；否则每个观演人一张票
- (void)createOrder:(NSString *)showId session:(NSString *)sessionId sku:(NSString *)skuId
              price:(double)price audiences:(NSArray *)audIds
         completion:(void (^)(NSDictionary *json, NSInteger httpCode, NSString *raw))done;

@end
