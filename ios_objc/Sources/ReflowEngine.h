#import <Foundation/Foundation.h>

// 回流监控引擎（单例）——脱离页面生命周期，下拉关闭回流页后仍然继续跑
@interface ReflowEngine : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) BOOL running;
@property (nonatomic, strong) NSMutableArray<NSString *> *logs;

// 运行参数
@property (nonatomic, copy) NSString *showId;
@property (nonatomic, copy) NSString *sessionId;
@property (nonatomic, strong) NSArray *audienceIds;
// 只盯这些票档（按点击顺序）；空 = 全部票档
@property (nonatomic, strong) NSArray<NSString *> *planIds;
@property (nonatomic, assign) NSInteger threshold;
@property (nonatomic, assign) NSInteger intervalMs;
@property (nonatomic, assign) NSInteger retryN;
@property (nonatomic, assign) BOOL autoBuy;

// 日志出口：RootVC 实现 engineLog:kind:（kind 0=普通 1=绿 5=红）
@property (nonatomic, weak) id sink;
// UI 刷新回调（回流页设置，关闭时置 nil）
@property (nonatomic, copy) void (^onUpdate)(void);

- (void)start;
- (void)stop;

@end
