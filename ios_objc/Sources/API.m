#import "API.h"
#import "WebBridge.h"

NSString *const GW_HOST = @"https://crld.caiyicloud.com";
NSString *const GW_MERCHANT = @"6942616f50ef5900011a1d2e";
NSString *const GW_APPID = @"wx70c418a86bc52a9f";
NSString *const GW_SITE = @"6a4213e529259500017a12a3";
NSString *const GW_CITY = @"BL1132";
NSString *const GW_VER = @"4.71.12";     // H5 实测版本号（WEB 端，2026-12 平台已升级）

static NSString *const kUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                             @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";

@implementation API

+ (NSString *)currentVer {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:@"h5_ver"];
    // 严格校验：必须是 4.x.y 形式（H5 里有些内部接口用 ver=1.0.0，会被误抓）
    if (v.length >= 5 && v.length <= 12 && [v hasPrefix:@"4."]) {
        NSArray *parts = [v componentsSeparatedByString:@"."];
        if (parts.count == 3) return v;
    }
    return GW_VER;
}

// 探测到的原始缓存值（诊断用，可能是脏值）
+ (NSString *)cachedVerRaw {
    return [[NSUserDefaults standardUserDefaults] stringForKey:@"h5_ver"] ?: @"(空)";
}

// 清掉自动探测的版本缓存，回到内置值
+ (void)resetCachedVer {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"h5_ver"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (instancetype)shared {
    static API *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[API alloc] init]; [inst loadAuth]; });
    return inst;
}

- (void)loadAuth {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    self.token = [d stringForKey:@"token"] ?: @"";
    self.cookie = [d stringForKey:@"cookie"] ?: @"";
}

- (void)saveAuth {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:self.token ?: @"" forKey:@"token"];
    [d setObject:self.cookie ?: @"" forKey:@"cookie"];
    [d synchronize];
}

- (BOOL)importCurl:(NSString *)text {
    NSString *tok = nil, *ck = nil;
    NSRange r = [text rangeOfString:@"access-token:" options:NSCaseInsensitiveSearch];
    if (r.location != NSNotFound) {
        NSString *rest = [text substringFromIndex:NSMaxRange(r)];
        NSArray *parts = [rest componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        for (NSString *p in parts) { if (p.length > 10) { tok = p; break; } }
    }
    if (tok.length == 0) {
        NSRange r2 = [text rangeOfString:@"access-token=" options:NSCaseInsensitiveSearch];
        if (r2.location != NSNotFound) {
            NSString *rest = [text substringFromIndex:NSMaxRange(r2)];
            NSRange amp = [rest rangeOfString:@"&"];
            tok = (amp.location == NSNotFound) ? rest : [rest substringToIndex:amp.location];
        }
    }
    NSRange rc = [text rangeOfString:@"cookie:" options:NSCaseInsensitiveSearch];
    if (rc.location != NSNotFound) {
        NSString *rest = [text substringFromIndex:NSMaxRange(rc)];
        NSRange nl = [rest rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]];
        ck = (nl.location == NSNotFound) ? rest : [rest substringToIndex:nl.location];
        ck = [ck stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    if (tok.length == 0) return NO;
    self.token = [tok stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (ck.length) self.cookie = ck;
    [self saveAuth];
    return YES;
}

#pragma mark - 全部走 WebBridge（浏览器环境，绕 WAF）
// 当前登录账号昵称
- (void)profile:(void (^)(NSString *, NSError *))done {
    [[WebBridge shared] get:@"/cyy_gatewayapi/user/buyer/v3/profile" params:@{}
                 completion:^(id j, NSString *raw) {
        NSString *nick = nil;
        if ([j isKindOfClass:[NSDictionary class]]) {
            NSDictionary *d = j[@"data"];
            if ([d isKindOfClass:[NSDictionary class]]) {
                id v = d[@"nickname"] ?: d[@"nickName"] ?: d[@"userName"]
                     ?: d[@"userNickname"] ?: d[@"name"] ?: d[@"mobile"];
                if ([v isKindOfClass:[NSString class]] && [v length]) nick = v;
            }
        }
        done(nick, nil);
    }];
}

- (void)search:(NSString *)kw completion:(void (^)(NSArray *, NSError *))done {
    NSDictionary *p = @{@"keyword": kw ?: @"", @"length": @"20", @"offset": @"0",
                        @"pageType": @"SEARCH_PAGE", @"backendCategoryCode": @"ALL",
                        @"cityId": GW_CITY, @"siteId": GW_SITE};
    [[WebBridge shared] get:@"/cyy_gatewayapi/home/pub/v3/show_list/search" params:p
                 completion:^(id j, NSString *raw) {
        if (!j) { done(nil, [NSError errorWithDomain:@"API" code:-1
                            userInfo:@{NSLocalizedDescriptionKey: raw ?: @"空"} ]); return; }
        NSDictionary *d = [j isKindOfClass:[NSDictionary class]] ? j[@"data"] : nil;
        if (![d isKindOfClass:[NSDictionary class]]) { done(@[], nil); return; }

        NSMutableArray *out = [NSMutableArray array];
        // ① 项目名搜索 → searchData
        NSArray *sd = d[@"searchData"];
        if ([sd isKindOfClass:[NSArray class]]) [out addObjectsFromArray:sd];

        // ② 艺人名搜索 → tours[].shows[]（这才是"搜艺人搜不到"的根因）
        NSArray *tours = d[@"tours"];
        if ([tours isKindOfClass:[NSArray class]]) {
            for (NSDictionary *t in tours) {
                if (![t isKindOfClass:[NSDictionary class]]) continue;
                NSString *tourName = t[@"tourName"];
                NSString *tourPoster = t[@"tourPosterUrl"];
                NSArray *shows = t[@"shows"];
                if ([shows isKindOfClass:[NSArray class]] && shows.count) {
                    for (NSDictionary *s in shows) {
                        if (![s isKindOfClass:[NSDictionary class]]) continue;
                        NSMutableDictionary *m = [s mutableCopy];
                        if (!m[@"showName"] && tourName) m[@"showName"] = tourName;
                        if (!m[@"showPoster"] && tourPoster) m[@"showPoster"] = tourPoster;
                        [out addObject:m];
                    }
                } else if (tourName) {
                    [out addObject:t];   // 只有巡演、没有具体场次
                }
            }
        }
        done(out, nil);
    }];
}

- (void)sessions:(NSString *)showId completion:(void (^)(NSArray *, NSError *))done {
    NSString *path = [NSString stringWithFormat:@"/cyy_gatewayapi/show/pub/v5/show/%@/sessions", showId];
    [[WebBridge shared] get:path params:@{@"source": @"FROM_QUICK_ORDER", @"isQueryShowBasicInfo": @"true"}
                 completion:^(id j, NSString *raw) {
        if (!j) { done(nil, [NSError errorWithDomain:@"API" code:-1
                            userInfo:@{NSLocalizedDescriptionKey: raw ?: @"空"}]); return; }
        id d = [j isKindOfClass:[NSDictionary class]] ? j[@"data"] : nil;
        done([d isKindOfClass:[NSArray class]] ? d : @[], nil);
    }];
}

// 开售倒计时：dynamic 接口的 countdownSessionVOS 里带场次级开售时间
// 开售倒计时：返回
//   __status   场次售卖状态（PENDING / PRE_SALE / LACK_OF_TICKET ...）
//   __topDesc  顶层开售时间文本（如 "12.10 17:17"）
//   __topTime  顶层开售时间戳（毫秒）
//   <sessionId> 该场次的开售时间文本
- (void)countdown:(NSString *)showId
       completion:(void (^)(NSDictionary *, NSError *))done {
    NSString *path = [NSString stringWithFormat:@"/cyy_gatewayapi/show/pub/v5/show/%@/dynamic", showId];
    // source=FROM_QUICK_ORDER：快速下单场景才会返回 saleTime/saleTimeDesc
    [[WebBridge shared] get:path params:@{@"source": @"FROM_QUICK_ORDER"}
                 completion:^(id j, NSString *raw) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        if ([j isKindOfClass:[NSDictionary class]]) {
            NSDictionary *d = j[@"data"];
            if ([d isKindOfClass:[NSDictionary class]]) {
                // 场次售卖状态
                id st = d[@"showDetailStatus"];
                if ([st isKindOfClass:[NSString class]] && [st length]) out[@"__status"] = st;

                // 顶层开售时间（三开/多轮放票时只有这里有值）
                id tdesc = d[@"saleTimeDesc"];
                id tms = d[@"saleTime"];
                if ([tdesc isKindOfClass:[NSString class]] && [tdesc length]) out[@"__topDesc"] = tdesc;
                if ([tms isKindOfClass:[NSNumber class]]) out[@"__topTime"] = tms;

                // 逐场次开售时间（字段名是 saleShowSessionId）
                NSArray *cds = d[@"countdownSessionVOS"];
                if ([cds isKindOfClass:[NSArray class]]) {
                    for (NSDictionary *c in cds) {
                        if (![c isKindOfClass:[NSDictionary class]]) continue;
                        NSString *sid = c[@"saleShowSessionId"] ?: c[@"bizShowSessionId"]
                                      ?: c[@"sessionId"] ?: c[@"showSessionId"];
                        if (!sid.length) continue;

                        NSString *desc = c[@"saleTimeDesc"];
                        if (![desc isKindOfClass:[NSString class]] || !desc.length) {
                            id tv = c[@"saleTime"];
                            double ms = [tv respondsToSelector:@selector(doubleValue)] ? [tv doubleValue] : 0;
                            if (ms > 0) {
                                NSDate *dt = [NSDate dateWithTimeIntervalSince1970:ms / 1000.0];
                                NSDateFormatter *f = [[NSDateFormatter alloc] init];
                                f.dateFormat = @"MM.dd HH:mm";
                                desc = [f stringFromDate:dt];
                            }
                        }
                        if ([desc isKindOfClass:[NSString class]] && desc.length) out[sid] = desc;
                    }
                }
            }
        }
        // 诊断用：把原始响应前 300 字符带出去，便于定位「为什么没拿到 saleTime」
        out[@"__raw"] = (raw.length > (NSUInteger)300) ? [raw substringToIndex:300] : (raw ?: @"");
        done(out, nil);
    }];
}


- (void)seatPlans:(NSString *)showId session:(NSString *)sessionId
       completion:(void (^)(NSArray *, NSError *))done {
    NSString *path = [NSString stringWithFormat:
        @"/cyy_gatewayapi/show/pub/v5/show/%@/session/%@/seat_plans", showId, sessionId];
    [[WebBridge shared] get:path params:@{@"source": @"FROM_QUICK_ORDER"}
                 completion:^(id j, NSString *raw) {
        if (!j) { done(nil, [NSError errorWithDomain:@"API" code:-1
                            userInfo:@{NSLocalizedDescriptionKey: raw ?: @"空"}]); return; }
        NSDictionary *d = [j isKindOfClass:[NSDictionary class]] ? j[@"data"] : nil;
        NSArray *arr = [d isKindOfClass:[NSDictionary class]] ? d[@"seatPlans"] : nil;
        done([arr isKindOfClass:[NSArray class]] ? arr : @[], nil);
    }];
}

// 观演人：H5 实测必须带 bizId(sessionId) + bizType=SHOW_SESSION，且用 WEB 端参数
- (void)audiencesForSession:(NSString *)sessionId
                 completion:(void (^)(NSArray *, NSString *, NSError *))done {
    NSDictionary *p = @{@"offset": @"0", @"length": @"500",
                        @"bizId": sessionId ?: @"", @"bizType": @"SHOW_SESSION"};
    [[WebBridge shared] get:@"/cyy_gatewayapi/user/buyer/v3/user_audiences" params:p
                 completion:^(id j, NSString *raw) {
        if (!j) { done(@[], raw ?: @"空", nil); return; }
        NSArray *arr = nil;
        if ([j isKindOfClass:[NSDictionary class]]) {
            id d = j[@"data"];
            if ([d isKindOfClass:[NSArray class]]) arr = d;
            NSString *cm = j[@"comments"] ?: @"";
            if (!arr.count) {
                done(@[], [NSString stringWithFormat:@"code%@ %@", j[@"statusCode"] ?: @"-", cm], nil);
                return;
            }
        }
        done(arr ?: @[], @"ok", nil);
    }];
}

- (void)audiences:(void (^)(NSArray *, NSString *, NSError *))done {
    [self audiencesForSession:nil completion:done];
}

// 雪花 ID：前端生成（13 位毫秒 + 9 位序号），pre_order / create_order 必须用同一个
- (NSString *)genTicketId {
    long long ms = (long long)([[NSDate date] timeIntervalSince1970] * 1000.0);
    int seq = 100000000 + arc4random_uniform(899999999);
    return [NSString stringWithFormat:@"%lld%d", ms, seq];
}

// 两步下单：pre_order 拿 deliverMethod → create_order
- (void)createOrder:(NSString *)showId session:(NSString *)sessionId sku:(NSString *)skuId
              price:(double)price audiences:(NSArray *)audIds
         completion:(void (^)(NSDictionary *, NSInteger, NSString *))done {
    NSString *ticketId = [self genTicketId];
    NSString *priceStr = [NSString stringWithFormat:@"%.2f", price];
    NSMutableArray *auds = [NSMutableArray array];
    if (audIds.count == 0) [auds addObject:@""];
    else [auds addObjectsFromArray:audIds];
    NSInteger qty = (NSInteger)auds.count;

    // ---------- ① pre_order ----------
    NSDictionary *preBody = @{
        @"src": @"WEB", @"ver": GW_VER,
        @"orders": @[@{@"groupId": @"default",
                       @"items": @[@{@"sku": @{@"skuId": skuId ?: @"", @"skuType": @"SINGLE",
                                               @"ticketPrice": @(price), @"qty": @(qty),
                                               @"ticketItems": @[@{@"id": ticketId, @"groupId": @"default"}]},
                                     @"spu": @{@"showId": showId ?: @"", @"sessionId": sessionId ?: @""}}],
                       @"priorityId": @"", @"orderSource": @"COMMON", @"clientCurrency": @"CNY"}],
        @"clientCurrency": @"CNY", @"scene": @"NORMAL", @"orderSource": @"COMMON",
        @"couponQueryParam": @{@"src": @"WEB", @"onlySearchCanUse": @NO}
    };
    [[WebBridge shared] post:@"/cyy_gatewayapi/trade/buyer/order/cart/v1/pre_order"
                      params:@{} body:preBody
                  completion:^(id pj, NSString *praw) {
        // 从 pre_order 取支持的配送方式（真实值：ID_CARD / E_TICKET）
        NSString *deliver = @"ID_CARD";
        NSDictionary *pd = [pj isKindOfClass:[NSDictionary class]] ? pj[@"data"] : nil;
        NSArray *porders = [pd isKindOfClass:[NSDictionary class]] ? pd[@"orders"] : nil;
        if ([porders isKindOfClass:[NSArray class]] && porders.count) {
            NSArray *sd = porders[0][@"supportDeliveries"];
            if ([sd isKindOfClass:[NSArray class]] && sd.count) {
                NSString *nm = sd[0][@"name"];
                if (nm.length) deliver = nm;
            }
        }

        // pre_order 失败就别再发 create_order（省一次请求 + 拿到真实错误）
        NSInteger pcode = [pj isKindOfClass:[NSDictionary class]]
                           ? [pj[@"statusCode"] integerValue] : -1;
        if (pcode != 200) {
            done((id)pj, pcode, praw ?: @"");
            return;
        }

        // ---------- ② create_order ----------
        NSMutableArray *ticketItems = [NSMutableArray array];
        for (NSString *aid in auds) {
            [ticketItems addObject:@{@"id": ticketId, @"groupId": @"default", @"audienceId": aid ?: @""}];
        }
        NSString *total = [NSString stringWithFormat:@"%.2f", price * qty];
        NSDictionary *body = @{
            @"src": @"WEB", @"ver": GW_VER,
            @"addressParam": @{},
            @"locationParam": @{@"locationCityId": GW_CITY, @"bsCityId": GW_CITY},
            @"paymentParam": @{@"totalAmount": total, @"payAmount": total},
            @"priceItemParams": @[@{@"applyTickets": @[], @"priceItemName": @"票款总额",
                                    @"priceItemVal": total, @"priceItemType": @"TICKET_FEE",
                                    @"priceItemSpecies": @"SEAT_PLAN", @"direction": @"INCREASE",
                                    @"priceDisplay": [NSString stringWithFormat:@"¥%.0f", price * qty]}],
            @"orders": @[@{@"items": @[@{@"sku": @{@"skuId": skuId ?: @"", @"skuType": @"SINGLE",
                                                  @"ticketPrice": priceStr, @"qty": @(qty),
                                                  @"ticketItems": ticketItems},
                                        @"spu": @{@"showId": showId ?: @"", @"sessionId": sessionId ?: @"",
                                                  @"promotionVersionHash": @"EMPTY_PROMOTION_HASH",
                                                  @"addPromoVersionHash": @"EMPTY_PROMOTION_HASH"},
                                        @"deliverMethod": deliver}],
                                  @"priorityId": @"", @"sourceOrderId": @"", @"addPurchasePromotionId": @"",
                                  @"scene": @"NORMAL", @"exchangeRate": @1, @"clientCurrency": @"CNY",
                                  @"many2OneAudience": @{}, @"orderSource": @"COMMON", @"groupId": @"default"}],
            @"scene": @"NORMAL", @"clientCurrency": @"CNY", @"orderFrom": @"DEFAULT"
        };
        [[WebBridge shared] post:@"/cyy_gatewayapi/trade/buyer/order/cart/v1/create_order"
                          params:@{} body:body
                      completion:^(id j, NSString *raw) {
            NSDictionary *d = [j isKindOfClass:[NSDictionary class]] ? j : nil;
            NSInteger c = d ? [d[@"statusCode"] integerValue] : 0;
            if (d && c == 0) c = 200;
            done(d, c, raw ?: @"");
        }];
    }];
}

@end
