#import "RootVC.h"
#import "API.h"

@interface RootVC () {
    UITableView *_table;
    UITextView *_log;
    UILabel *_hint;
    NSArray *_rows;          // 当前列表：dict
    NSString *_mode;         // shows / sessions / plans
    NSString *_showId;
    NSString *_showName;
    NSString *_sessionId;
    NSString *_sessionName;
    NSInteger _threshold;
    NSInteger _intervalMs;
    BOOL _autoOrder;
    NSTimer *_timer;
    NSMutableArray *_logs;
    NSMutableSet *_fired;
}
@end

@implementation RootVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"壹票达助手";
    self.view.backgroundColor = [UIColor whiteColor];
    _rows = @[]; _logs = [NSMutableArray array]; _fired = [NSMutableSet set];
    _threshold = 1; _intervalMs = 1000; _autoOrder = NO; _mode = @"none";

    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    CGFloat navH = self.navigationController.navigationBar.frame.size.height + 20;

    _hint = [[UILabel alloc] initWithFrame:CGRectMake(12, navH + 4, W - 24, 22)];
    _hint.font = [UIFont systemFontOfSize:12];
    _hint.textColor = [UIColor grayColor];
    _hint.text = @"未登录：点「登录」粘贴 cURL 或 token";
    [self.view addSubview:_hint];

    CGFloat tableH = (H - navH) * 0.52;
    _table = [[UITableView alloc] initWithFrame:CGRectMake(0, navH + 30, W, tableH)
                                          style:UITableViewStylePlain];
    _table.dataSource = self;
    _table.delegate = self;
    [self.view addSubview:_table];

    _log = [[UITextView alloc] initWithFrame:CGRectMake(0, navH + 30 + tableH, W,
                                                        H - navH - 30 - tableH - 100)];
    _log.editable = NO;
    _log.font = [UIFont fontWithName:@"Menlo" size:10];
    _log.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    _log.textColor = [UIColor colorWithRed:0.2 green:1 blue:0.3 alpha:1];
    [self.view addSubview:_log];

    NSArray *titles = @[@"搜索", @"登录", @"监控", @"停止", @"清空"];
    UIToolbar *tb = [[UIToolbar alloc] initWithFrame:CGRectMake(0, H - 88, W, 44)];
    NSMutableArray *items = [NSMutableArray array];
    for (NSInteger i = 0; i < titles.count; i++) {
        UIBarButtonItem *it = [[UIBarButtonItem alloc] initWithTitle:titles[i]
                                                              style:UIBarButtonItemStylePlain
                                                             target:self
                                                             action:@selector(onToolbar:)];
        it.tag = i;
        [items addObject:it];
        if (i != titles.count - 1) [items addObject:[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil]];
    }
    tb.items = items;
    [self.view addSubview:tb];

    [self log:@"Token 已加载 %s", [API shared].token.length ? "✅" : "❌"];
    [self log:@"网关 %@", GW_HOST];
}

- (void)log:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"[%@] %@", [f stringFromDate:[NSDate date]], s];
    [_logs addObject:line];
    if (_logs.count > 300) [_logs removeObjectAtIndex:0];
    _log.text = [_logs componentsJoinedByString:@"\n"];
    if (_log.text.length) {
        NSRange r = NSMakeRange(_log.text.length - 1, 1);
        [_log scrollRangeToVisible:r];
    }
}

#pragma mark - toolbar
- (void)onToolbar:(UIBarButtonItem *)it {
    switch (it.tag) {
        case 0: [self askSearch]; break;
        case 1: [self askLogin]; break;
        case 2: [self startMonitor]; break;
        case 3: [self stopMonitor]; break;
        default: [_logs removeAllObjects]; _log.text = @""; break;
    }
}

- (void)askSearch {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"搜索演出"
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = @"音乐会"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"搜索" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        NSString *kw = ac.textFields.firstObject.text ?: @"";
        [self log:@"搜索「%@」...", kw];
        [[API shared] search:kw completion:^(NSArray *items, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (err) { [self log:@"失败 %@", err.localizedDescription]; return; }
                self->_rows = items; self->_mode = @"shows";
                [self->_table reloadData];
                [self log:@"得到 %lu 条", (unsigned long)items.count];
            });
        }];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)askLogin {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"登录"
        message:@"粘贴抓包 cURL（含 access-token）" preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"curl ... 或 access-token"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        NSString *t = ac.textFields.firstObject.text ?: @"";
        if ([[API shared] importCurl:t]) {
            [self log:@"登录成功，token %lu 字符", (unsigned long)[API shared].token.length];
            self->_hint.text = @"已登录";
        } else {
            [self log:@"解析失败：没找到 access-token"];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - 列表
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _rows.count; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"c";
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                              reuseIdentifier:cid];
    NSDictionary *d = _rows[ip.row];
    if ([_mode isEqualToString:@"shows"]) {
        cell.textLabel.text = d[@"showName"];
        NSString *st = d[@"showStatus"] ?: @"";
        id priceVO = d[@"minOriginalPriceVO"];
        NSString *price = [priceVO isKindOfClass:[NSDictionary class]] ? priceVO[@"yuanNum"] : @"";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  ¥%@  %@", st, price, d[@"showDate"] ?: @""];
    } else if ([_mode isEqualToString:@"sessions"]) {
        cell.textLabel.text = d[@"sessionName"];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"限购 %@", d[@"limitation"] ?: @""];
    } else {
        cell.textLabel.text = d[@"seatPlanName"];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"seatPlanId %@  可购 %@",
                                     d[@"seatPlanId"] ?: @"", d[@"canBuyCount"] ?: @0];
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *d = _rows[ip.row];
    if ([_mode isEqualToString:@"shows"]) {
        _showId = d[@"showId"]; _showName = d[@"showName"];
        _hint.text = _showName;
        [self log:@"加载 %@", _showName];
        [[API shared] sessions:_showId completion:^(NSArray *items, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (err) { [self log:@"场次失败 %@", err.localizedDescription]; return; }
                self->_rows = items; self->_mode = @"sessions";
                [self->_table reloadData];
                [self log:@"场次 %lu 个", (unsigned long)items.count];
            });
        }];
    } else if ([_mode isEqualToString:@"sessions"]) {
        _sessionId = d[@"bizShowSessionId"]; _sessionName = d[@"sessionName"];
        [self log:@"场次 %@", _sessionName];
        [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (err) { [self log:@"票档失败 %@", err.localizedDescription]; return; }
                self->_rows = items; self->_mode = @"plans";
                [self->_table reloadData];
                [self log:@"票档 %lu 个", (unsigned long)items.count];
            });
        }];
    } else {
        [self log:@"选中 %@ ¥%@", d[@"seatPlanName"], d[@"originalPrice"]];
    }
}

#pragma mark - 监控
- (void)startMonitor {
    if (!_showId || !_sessionId) { [self log:@"先选演出和场次"]; return; }
    [_timer invalidate];
    [self log:@"监控已启动（间隔 %ldms 阈值 %ld）", (long)_intervalMs, (long)_threshold];
    _timer = [NSTimer scheduledTimerWithTimeInterval:_intervalMs / 1000.0
                                             target:self selector:@selector(tick)
                                           userInfo:nil repeats:YES];
}

- (void)stopMonitor {
    [_timer invalidate]; _timer = nil;
    [self log:@"监控已停止"];
}

- (void)tick {
    __weak typeof(self) weakSelf = self;
    [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self_ = weakSelf; if (!self_) return;
            if (err) { [self_ log:@"轮询失败 %@", err.localizedDescription]; return; }
            self_->_rows = items; [self_->_table reloadData];
            for (NSDictionary *p in items) {
                NSInteger cnt = [p[@"canBuyCount"] integerValue];
                BOOL stop = [p[@"isStopSale"] boolValue];
                NSString *pid = p[@"seatPlanId"];
                if (cnt >= self_->_threshold && !stop && ![self_->_fired containsObject:pid]) {
                    [self_->_fired addObject:pid];
                    [self_ log:@"%@ 可购 %ld 张，提交订单...", p[@"seatPlanName"], (long)cnt];
                    if (self_->_autoOrder) {
                        [[API shared] createOrder:self_->_showId session:self_->_sessionId sku:pid
                                            price:[p[@"originalPrice"] doubleValue]
                                              qty:self_->_threshold audience:@""
                                       completion:^(NSInteger code, NSString *raw) {
                            dispatch_async(dispatch_get_main_queue(), ^{
                                NSString *head = raw.length ? [raw substringToIndex:MIN((NSUInteger)40, raw.length)] : @"";
                                if (code == 200) {
                                    [self_ log:@"✅ 下单成功 %@", head];
                                } else {
                                    [self_ log:@"⚠️ 被拦 %ld %@", (long)code, head];
                                }
                            });
                        }];
                    }
                }
            }
        });
    }];
}

@end
