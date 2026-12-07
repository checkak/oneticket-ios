#import "ReflowEngine.h"
#import "API.h"
#import <AudioToolbox/AudioToolbox.h>

@interface ReflowEngine () {
    NSTimer *_timer;
    NSMutableDictionary *_lastStock;
    NSMutableDictionary *_lastTry;
    BOOL _submitting;
    NSInteger _hits;
    NSTimeInterval _lastErrAt;
    BOOL _baselineReady;
}
@end

@implementation ReflowEngine

+ (instancetype)shared {
    static ReflowEngine *i = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ i = [[ReflowEngine alloc] init]; });
    return i;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _logs = [NSMutableArray array];
        _lastStock = [NSMutableDictionary dictionary];
        _lastTry = [NSMutableDictionary dictionary];
        _threshold = 1;
        _intervalMs = 300;
        _retryN = 3;
    }
    return self;
}

- (BOOL)running { return _timer != nil; }

#pragma mark - 日志
- (void)emit:(NSString *)text kind:(NSInteger)kind {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss.SSS";
    NSString *line = [NSString stringWithFormat:@"[%@] %@", [f stringFromDate:[NSDate date]], text];
    [_logs addObject:line];
    if (_logs.count > 200) [_logs removeObjectAtIndex:0];

    id s = self.sink;
    SEL sel = NSSelectorFromString(@"engineLog:kind:");
    if (s && [s respondsToSelector:sel]) {
        NSMethodSignature *sig = [s methodSignatureForSelector:sel];
        if (sig) {
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:s];
            [inv setSelector:sel];
            NSString *arg1 = line;
            NSInteger arg2 = kind;
            [inv setArgument:&arg1 atIndex:2];
            [inv setArgument:&arg2 atIndex:3];
            [inv invoke];
        }
    }
    if (self.onUpdate) self.onUpdate();
}

- (void)beep {
    AudioServicesPlaySystemSound(1007);
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
}

#pragma mark - 启停
- (void)start {
    if (_timer) return;
    if (!_showId.length || !_sessionId.length) {
        [self emit:@"缺少演出/场次信息，请回主页重新选" kind:5];
        return;
    }
    [_lastStock removeAllObjects];
    [_lastTry removeAllObjects];
    _submitting = NO;
    _hits = 0;
    _baselineReady = NO;

    [self emit:[NSString stringWithFormat:@"回流监控已启动 间隔 %ldms 阈值 %ld 连抢 %ld 次 盯 %lu 档 观演人 %lu",
                (long)_intervalMs, (long)_threshold, (long)_retryN,
                (unsigned long)(_planIds.count ? _planIds.count : 0), (unsigned long)_audienceIds.count]
          kind:1];
    if (self.onUpdate) self.onUpdate();

    _timer = [NSTimer scheduledTimerWithTimeInterval:MAX(_intervalMs, 150) / 1000.0
                                             target:self selector:@selector(tick)
                                           userInfo:nil repeats:YES];
    [self tick];
}

- (void)stop {
    if (!_timer) return;
    [_timer invalidate]; _timer = nil;
    [self emit:[NSString stringWithFormat:@"回流监控已停止（累计命中 %ld 次）", (long)_hits] kind:5];
    if (self.onUpdate) self.onUpdate();
}

#pragma mark - 轮询
// 只盯用户勾选的票档（按点击顺序）；没勾则扫全部
- (NSArray *)orderedCandidates:(NSArray *)items {
    if (_planIds.count == 0) return items;
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *want in _planIds) {
        for (NSDictionary *p in items) {
            if ([p[@"seatPlanId"] isEqualToString:want]) { [out addObject:p]; break; }
        }
    }
    return out;
}

- (void)tick {
    __weak typeof(self) ws = self;
    [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            ReflowEngine *me = ws; if (!me || !me->_timer) return;
            if (err) {
                NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
                if (now - me->_lastErrAt > 5.0) {
                    me->_lastErrAt = now;
                    [me emit:[NSString stringWithFormat:@"轮询失败 %@", err.localizedDescription] kind:5];
                }
                return;
            }
            if (me->_submitting) return;

            // 首次只建基线，不触发（避免把「本来就有票」误判为回流）
            if (!me->_baselineReady) {
                for (NSDictionary *p in items) {
                    NSString *pid0 = p[@"seatPlanId"];
                    if (pid0) me->_lastStock[pid0] = @([p[@"canBuyCount"] integerValue]);
                }
                me->_baselineReady = YES;
                [me emit:@"回流监控已就绪，开始监测 0→N 变化" kind:1];
                return;
            }

            for (NSDictionary *p in [me orderedCandidates:items]) {
                NSString *pid = p[@"seatPlanId"];
                NSInteger cnt = [p[@"canBuyCount"] integerValue];
                BOOL stop = [p[@"isStopSale"] boolValue];
                NSInteger old = [me->_lastStock[pid] integerValue];
                me->_lastStock[pid] = @(cnt);

                // 未开售的票档不下单（业务码 22035014 就是它）
                // 注意：预售场次的 saleStarted 可能为 false，但预售是可以下单的，
                // 所以只在「整场 PENDING」时由界面拦住，这里只做最小保护：完全无货且未开售才跳过。
                id startedObj = p[@"saleStarted"];
                if (startedObj && ![startedObj boolValue] && cnt == 0) continue;

                BOOL reflow = (!stop && old == 0 && cnt > 0 && cnt >= me->_threshold);
                if (!reflow) continue;

                me->_hits++;
                [me emit:[NSString stringWithFormat:@"🔥 回流票 %@ %ld 张（0 → %ld）",
                          p[@"seatPlanName"], (long)cnt, (long)cnt] kind:5];
                [me beep];

                NSDate *last = me->_lastTry[pid];
                if (last && -[last timeIntervalSinceNow] < 2.0) continue;
                me->_lastTry[pid] = [NSDate date];

                if (!me->_autoBuy) {
                    [me emit:@"未开自动下单，仅提醒不抢" kind:5];
                    continue;
                }

                me->_submitting = YES;
                [me trySubmit:p attempt:1];
                return;
            }
        });
    }];
}

- (void)trySubmit:(NSDictionary *)plan attempt:(NSInteger)n {
    if (!_timer) { _submitting = NO; return; }   // 已停止，排队中的重试不再提交
    NSString *skuId = plan[@"seatPlanId"];
    if (!skuId.length) { _submitting = NO; return; }

    if (n > _retryN) {
        [self emit:[NSString stringWithFormat:@"本轮 %ld 次均未成功，等下一次回流", (long)_retryN] kind:5];
        _submitting = NO;
        return;
    }

    [self emit:[NSString stringWithFormat:@"⚡ 提交 %ld/%ld %@", (long)n, (long)_retryN, plan[@"seatPlanName"]] kind:5];
    __weak typeof(self) ws = self;
    [[API shared] createOrder:_showId session:_sessionId sku:skuId
                        price:[plan[@"originalPrice"] doubleValue]
                    audiences:_audienceIds
                   completion:^(NSDictionary *json, NSInteger code, NSString *raw) {
        dispatch_async(dispatch_get_main_queue(), ^{
            ReflowEngine *me = ws; if (!me) return;
            NSInteger biz = json ? [json[@"statusCode"] integerValue] : -1;
            NSString *cm = json[@"comments"] ?: @"";

            if (code == 200 && biz == 200) {
                NSArray *ords = json[@"data"][@"orders"];
                NSString *no = ([ords isKindOfClass:[NSArray class]] && ords.count)
                                ? (ords[0][@"orderNumber"] ?: @"") : @"";
                [me emit:[NSString stringWithFormat:@"✅ 回流抢到 订单号 %@", no.length ? no : @"(见返回)"] kind:5];
                [me emit:@"请立刻去「我的-订单」付款" kind:5];
                [me beep];
                me->_submitting = NO;
                [me stop];
                return;
            }

            if (biz == 22035014) {
                [me emit:@"该演出还未开售，暂停下单（重试无意义），继续监测" kind:5];
                me->_submitting = NO;
                return;
            }

            if (biz == 3300) {
                [me emit:[NSString stringWithFormat:@"⏳ 业务码 3300「%@」→ 已进排队，停止提交", cm] kind:5];
                [me emit:@"请到「我的-订单」查看排队状态" kind:5];
                me->_submitting = NO;
                [me stop];
                return;
            }

            if (code == 469 || code == 429) {
                [me emit:[NSString stringWithFormat:@"🚫 频控 %ld，已停止回流监控，请 30 秒后再启动", (long)code] kind:5];
                me->_submitting = NO;
                [me stop];
                return;
            }

            if (n >= me->_retryN) {
                [me emit:[NSString stringWithFormat:@"✗ 第 %ld 次失败 %ld %@，本轮放弃", (long)n, (long)biz, cm] kind:5];
                me->_submitting = NO;
                return;
            }
            double gap = 2.0 + arc4random_uniform(800) / 1000.0;
            [me emit:[NSString stringWithFormat:@"✗ 第 %ld 次失败 %@，%.1fs 后重试", (long)n, cm, gap] kind:5];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(gap * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                ReflowEngine *m2 = ws; if (!m2) return;
                [m2 trySubmit:plan attempt:n + 1];
            });
        });
    }];
}

@end
