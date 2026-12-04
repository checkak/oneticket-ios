#import "API.h"
#import "WebBridge.h"

NSString *const GW_HOST = @"https://crld.caiyicloud.com";
NSString *const GW_MERCHANT = @"6942616f50ef5900011a1d2e";
NSString *const GW_APPID = @"wx70c418a86bc52a9f";
NSString *const GW_SITE = @"6a4213e529259500017a12a3";
NSString *const GW_CITY = @"BL1132";
NSString *const GW_VER = @"4.71.9";

static NSString *const kUA = @"Mozilla/5.0 (iPhone; CPU iPhone OS 16_2 like Mac OS X) "
                             @"AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 "
                             @"MicroMessenger/8.0.44 NetType/WIFI Language/zh_CN miniProgram/wx70c418a86bc52a9f";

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
    if (![tok hasPrefix:@"Bearer "]) tok = [tok stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.token = tok;
    if (ck.length) self.cookie = ck;
    [self saveAuth];
    return YES;
}

- (NSDictionary *)commonParams {
    return @{@"currency": @"CNY", @"lang": @"zh", @"terminalSrc": @"WEIXIN_MINI",
             @"utcOffset": @"480", @"ver": GW_VER, @"src": @"weixin_mini",
             @"merchantId": GW_MERCHANT, @"appId": GW_APPID,
             @"siteId": GW_SITE, @"cityId": GW_CITY};
}

- (void)request:(NSString *)path method:(NSString *)method params:(NSDictionary *)params
           body:(NSDictionary *)body
     completion:(void (^)(id, NSInteger, NSString *, NSError *))done {

    NSMutableDictionary *q = [[self commonParams] mutableCopy];
    if (params) [q addEntriesFromDictionary:params];

    NSMutableArray *pairs = [NSMutableArray array];
    for (NSString *k in q) {
        NSString *v = [NSString stringWithFormat:@"%@", q[k]];
        [pairs addObject:[NSString stringWithFormat:@"%@=%@",
                          [k stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]],
                          [v stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]]]];
    }
    NSString *urlStr = [NSString stringWithFormat:@"%@%@?%@", GW_HOST, path, [pairs componentsJoinedByString:@"&"]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    req.HTTPMethod = method;
    req.timeoutInterval = 12;
    [req setValue:_token ?: @"" forHTTPHeaderField:@"access-token"];
    if (_cookie.length) [req setValue:_cookie forHTTPHeaderField:@"Cookie"];
    [req setValue:kUA forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    [req setValue:[NSString stringWithFormat:@"%@/", GW_HOST] forHTTPHeaderField:@"referer"];
    if (body) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        req.HTTPBody = d;
    }

    [[[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (err) { done(nil, 0, @"", err); return; }
        NSInteger code = [(NSHTTPURLResponse *)resp statusCode];
        NSString *raw = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"";
        id json = nil;
        if (data) json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        done(json, code, raw ?: @"", nil);
    }] resume];
}

- (void)search:(NSString *)kw completion:(void (^)(NSArray *, NSError *))done {
    NSDictionary *p = @{@"keyword": kw ?: @"", @"length": @"20", @"offset": @"0",
                        @"pageType": @"SEARCH_PAGE", @"backendCategoryCode": @"ALL"};
    [self request:@"/cyy_gatewayapi/home/pub/v3/show_list/search" method:@"GET" params:p body:nil
      completion:^(id json, NSInteger code, NSString *raw, NSError *err) {
        if (err) { done(nil, err); return; }
        NSArray *arr = nil;
        if ([json isKindOfClass:[NSDictionary class]]) {
            id d = json[@"data"];
            if ([d isKindOfClass:[NSDictionary class]]) arr = d[@"searchData"];
        }
        done([arr isKindOfClass:[NSArray class]] ? arr : @[], nil);
    }];
}

- (void)sessions:(NSString *)showId completion:(void (^)(NSArray *, NSError *))done {
    NSString *path = [NSString stringWithFormat:@"/cyy_gatewayapi/show/pub/v5/show/%@/sessions", showId];
    [self request:path method:@"GET" params:@{@"source": @"FROM_QUICK_ORDER"} body:nil
      completion:^(id json, NSInteger code, NSString *raw, NSError *err) {
        if (err) { done(nil, err); return; }
        id d = [json isKindOfClass:[NSDictionary class]] ? json[@"data"] : nil;
        done([d isKindOfClass:[NSArray class]] ? d : @[], nil);
    }];
}

- (void)seatPlans:(NSString *)showId session:(NSString *)sessionId
       completion:(void (^)(NSArray *, NSError *))done {
    NSString *path = [NSString stringWithFormat:
        @"/cyy_gatewayapi/show/pub/v5/show/%@/session/%@/seat_plans", showId, sessionId];
    [self request:path method:@"GET" params:@{@"source": @"FROM_QUICK_ORDER"} body:nil
      completion:^(id json, NSInteger code, NSString *raw, NSError *err) {
        if (err) { done(nil, err); return; }
        NSArray *arr = nil;
        if ([json isKindOfClass:[NSDictionary class]]) {
            id d = json[@"data"];
            if ([d isKindOfClass:[NSDictionary class]]) arr = d[@"seatPlans"];
        }
        done([arr isKindOfClass:[NSArray class]] ? arr : @[], nil);
    }];
}

- (void)audiences:(void (^)(NSArray *, NSString *, NSError *))done {
    // 小程序接口校验小程序 token；H5 登录态可能只对 /cyy_buyerapi 生效
    // → 依次探测候选路径，谁能取到数据就用谁
    NSArray *paths = @[
        @"/cyy_gatewayapi/user/buyer/v3/user_audiences",
        @"/cyy_buyerapi/buyer/v1/user_audiences",
        @"/cyy_gatewayapi/user/buyer/v1/user_audiences",
        @"/cyy_buyerapi/buyer/v1/audiences",
        @"/cyy_buyerapi/buyer/v2/user_audiences",
        @"/cyy_gatewayapi/user/buyer/v3/audiences",
    ];
    [self tryAudience:paths index:0 diag:@"" done:done];
}

- (void)tryAudience:(NSArray *)paths index:(NSInteger)i diag:(NSString *)diag
               done:(void (^)(NSArray *, NSString *, NSError *))done {
    if (i >= paths.count) {
        done(@[], diag, nil);
        return;
    }
    NSString *p = paths[i];
    NSString *shortPath = [p stringByReplacingOccurrencesOfString:@"/user/buyer" withString:@""];
    [[WebBridge shared] get:p params:@{@"length": @"50", @"offset": @"0"}
                 completion:^(id j, NSString *raw) {
        NSArray *arr = nil;
        NSString *cm = @"";
        if ([j isKindOfClass:[NSDictionary class]]) {
            id d = j[@"data"];
            if ([d isKindOfClass:[NSArray class]]) arr = d;
            cm = j[@"comments"] ?: @"";
            if (!cm.length) cm = [NSString stringWithFormat:@"code%@", j[@"statusCode"] ?: @"-"];
        }
        NSString *next = [diag stringByAppendingFormat:@"%@→%@；", shortPath, cm.length ? cm : @"空"];
        if (arr.count > 0) { done(arr, next, nil); return; }
        [self tryAudience:paths index:i + 1 diag:next done:done];
    }];
}

- (void)createOrder:(NSString *)showId session:(NSString *)sessionId sku:(NSString *)skuId
              price:(double)price audiences:(NSArray *)audIds
         completion:(void (^)(NSDictionary *, NSInteger, NSString *))done {
    NSString *p = [NSString stringWithFormat:@"%.2f", price];

    // 每个观演人一张票；未选观演人则一张游客票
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
        @"src": @"weixin_mini", @"merchantId": GW_MERCHANT, @"ver": GW_VER, @"appId": GW_APPID,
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
    [self request:@"/cyy_gatewayapi/trade/buyer/order/cart/v1/create_order"
           method:@"POST" params:nil body:body
       completion:^(id json, NSInteger code, NSString *raw, NSError *err) {
        id j = [json isKindOfClass:[NSDictionary class]] ? json : nil;
        done(j, code, raw ?: (err ? err.localizedDescription : @""));
    }];
}

@end
