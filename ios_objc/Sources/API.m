#import "API.h"
#import "WebBridge.h"

NSString *const GW_HOST = @"https://crld.caiyicloud.com";
NSString *const GW_MERCHANT = @"6942616f50ef5900011a1d2e";
NSString *const GW_APPID = @"wx70c418a86bc52a9f";
NSString *const GW_SITE = @"6a4213e529259500017a12a3";
NSString *const GW_CITY = @"BL1132";
NSString *const GW_VER = @"4.71.7";      // H5 实测版本号（WEB 端）

static NSString *const kUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                             @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";

@implementation API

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

- (NSArray *)parseArray:(id)j key:(NSString *)key {
    if (![j isKindOfClass:[NSDictionary class]]) return @[];
    id d = j[key];
    if ([d isKindOfClass:[NSArray class]]) return d;
    if ([d isKindOfClass:[NSDictionary class]]) {
        id inner = d[@"list"];
        if ([inner isKindOfClass:[NSArray class]]) return inner;
    }
    return @[];
}

#pragma mark - 全部走 WebBridge（浏览器环境，绕 WAF）
- (void)search:(NSString *)kw completion:(void (^)(NSArray *, NSError *))done {
    NSDictionary *p = @{@"keyword": kw ?: @"", @"length": @"20", @"offset": @"0",
                        @"pageType": @"SEARCH_PAGE", @"backendCategoryCode": @"ALL",
                        @"cityId": GW_CITY, @"siteId": GW_SITE};
    [[WebBridge shared] get:@"/cyy_gatewayapi/home/pub/v3/show_list/search" params:p
                 completion:^(id j, NSString *raw) {
        if (!j) { done(nil, [NSError errorWithDomain:@"API" code:-1
                            userInfo:@{NSLocalizedDescriptionKey: raw ?: @"空"} ]); return; }
        NSDictionary *d = [j isKindOfClass:[NSDictionary class]] ? j[@"data"] : nil;
        NSArray *arr = [d isKindOfClass:[NSDictionary class]] ? d[@"searchData"] : nil;
        done([arr isKindOfClass:[NSArray class]] ? arr : @[], nil);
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

- (void)createOrder:(NSString *)showId session:(NSString *)sessionId sku:(NSString *)skuId
              price:(double)price audiences:(NSArray *)audIds
         completion:(void (^)(NSDictionary *, NSInteger, NSString *))done {
    NSString *p = [NSString stringWithFormat:@"%.2f", price];
    NSMutableArray *ticketItems = [NSMutableArray array];
    if (audIds.count == 0) {
        [ticketItems addObject:@{@"id": @"", @"groupId": @"default", @"audienceId": @""}];
    } else {
        for (NSString *aid in audIds) {
            [ticketItems addObject:@{@"id": @"", @"groupId": @"default", @"audienceId": aid ?: @""}];
        }
    }
    NSInteger qty = (NSInteger)ticketItems.count;
    NSString *total = [NSString stringWithFormat:@"%.2f", price * qty];
    NSDictionary *body = @{
        @"src": @"WEB", @"ver": GW_VER, @"appId": GW_APPID,
        @"addressParam": @{},
        @"locationParam": @{@"locationCityId": GW_CITY, @"bsCityId": GW_CITY},
        @"paymentParam": @{@"totalAmount": total, @"payAmount": total},
        @"priceItemParams": @[@{@"applyTickets": @[], @"priceItemName": @"票款总额",
                                @"priceItemVal": total, @"priceItemType": @"TICKET_FEE",
                                @"priceItemSpecies": @"SEAT_PLAN", @"direction": @"INCREASE",
                                @"priceDisplay": [NSString stringWithFormat:@"¥%.0f", price * qty]}],
        @"orders": @[@{@"items": @[@{@"sku": @{@"skuId": skuId, @"skuType": @"SINGLE",
                                              @"ticketPrice": p, @"qty": @(qty),
                                              @"ticketItems": ticketItems},
                                    @"spu": @{@"showId": showId, @"sessionId": sessionId,
                                              @"promotionVersionHash": @"EMPTY_PROMOTION_HASH",
                                              @"addPromoVersionHash": @"EMPTY_PROMOTION_HASH"},
                                    @"deliverMethod": @"E_TICKET"}],
                              @"priorityId": @"", @"sourceOrderId": @"", @"addPurchasePromotionId": @"",
                              @"scene": @"NORMAL", @"exchangeRate": @1, @"clientCurrency": @"CNY",
                              @"many2OneAudience": @{}, @"orderSource": @"COMMON", @"groupId": @"default"}],
        @"scene": @"NORMAL", @"clientCurrency": @"CNY", @"orderFrom": @"DEFAULT"
    };
    [[WebBridge shared] post:@"/cyy_gatewayapi/trade/buyer/order/cart/v1/create_order"
                      params:@{} body:body
                  completion:^(id j, NSString *raw) {
        NSDictionary *d = [j isKindOfClass:[NSDictionary class]] ? j : nil;
        NSInteger code = d ? 200 : 0;
        done(d, code, raw ?: @"");
    }];
}

@end
