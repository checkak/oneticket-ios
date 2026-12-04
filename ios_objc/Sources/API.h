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

// 通用请求
- (void)request:(NSString *)path
         method:(NSString *)method
         params:(NSDictionary *)params
           body:(NSDictionary *)body
     completion:(void (^)(id json, NSInteger code, NSString *raw, NSError *err))done;

// 业务
- (void)search:(NSString *)kw completion:(void (^)(NSArray *items, NSError *err))done;
- (void)sessions:(NSString *)showId completion:(void (^)(NSArray *items, NSError *err))done;
- (void)seatPlans:(NSString *)showId session:(NSString *)sessionId
       completion:(void (^)(NSArray *items, NSError *err))done;
- (void)createOrder:(NSString *)showId session:(NSString *)sessionId sku:(NSString *)skuId
              price:(double)price qty:(NSInteger)qty audience:(NSString *)audId
         completion:(void (^)(NSInteger code, NSString *raw))done;

@end
