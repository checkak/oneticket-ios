#import "RootVC.h"
#import "API.h"
#import "LoginWebVC.h"
#import "ScheduleVC.h"

@interface RootVC () {
    UITableView *_table;
    UITextView *_log;
    UILabel *_hint;
    UIToolbar *_toolbar;
    NSArray *_rows;
    NSString *_mode;          // shows / sessions / plans / audiences
    NSString *_showId;
    NSString *_showName;
    NSString *_sessionId;
    NSString *_sessionName;
    NSArray *_audiences;
    NSMutableSet *_pickedAud;
    NSInteger _threshold;
    NSInteger _intervalMs;
    BOOL _autoOrder;
    NSTimer *_timer;
    NSTimer *_clockTimer;
    NSDate *_fireDate;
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
    _pickedAud = [NSMutableSet set]; _audiences = @[];
    _threshold = 1; _intervalMs = 1000; _autoOrder = NO; _mode = @"none";

    // ---- 提示条 ----
    _hint = [[UILabel alloc] init];
    _hint.translatesAutoresizingMaskIntoConstraints = NO;
    _hint.font = [UIFont systemFontOfSize:11];
    _hint.textColor = [UIColor grayColor];
    _hint.text = @"未登录：点「登录」粘贴 cURL 或 token";
    [self.view addSubview:_hint];

    // ---- 列表 ----
    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.translatesAutoresizingMaskIntoConstraints = NO;
    _table.dataSource = self;
    _table.delegate = self;
    _table.rowHeight = 54;
    [self.view addSubview:_table];

    // ---- 日志 ----
    _log = [[UITextView alloc] init];
    _log.translatesAutoresizingMaskIntoConstraints = NO;
    _log.editable = NO;
    _log.font = [UIFont fontWithName:@"Menlo" size:9];
    _log.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    _log.textColor = [UIColor colorWithRed:0.2 green:1 blue:0.3 alpha:1];
    [self.view addSubview:_log];

    // ---- 工具栏 ----
    _toolbar = [[UIToolbar alloc] init];
    _toolbar.translatesAutoresizingMaskIntoConstraints = NO;
    NSArray *titles = @[@"搜索", @"登录", @"监控", @"停止", @"观演人", @"定时", @"清空"];
    NSMutableArray *items = [NSMutableArray array];
    for (NSInteger i = 0; i < titles.count; i++) {
        UIBarButtonItem *it = [[UIBarButtonItem alloc] initWithTitle:titles[i]
                                                              style:UIBarButtonItemStylePlain
                                                             target:self
                                                             action:@selector(onToolbar:)];
        it.tag = i;
        [items addObject:it];
    }
    _toolbar.items = items;
    [self.view addSubview:_toolbar];

    // ---- 约束 ----
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_hint.topAnchor constraintEqualToAnchor:safe.topAnchor constant:4],
        [_hint.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [_hint.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [_hint.heightAnchor constraintEqualToConstant:18],

        [_table.topAnchor constraintEqualToAnchor:_hint.bottomAnchor constant:4],
        [_table.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_table.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_table.heightAnchor constraintEqualToAnchor:self.view.heightAnchor multiplier:0.42],

        [_log.topAnchor constraintEqualToAnchor:_table.bottomAnchor],
        [_log.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_log.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_log.bottomAnchor constraintEqualToAnchor:_toolbar.topAnchor],

        [_toolbar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_toolbar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_toolbar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_toolbar.heightAnchor constraintEqualToConstant:44],
    ]];

    [self log:@"Token %@", [API shared].token.length ? @"已加载 ✅" : @"未加载 ❌"];
    [self log:@"网关 %@", GW_HOST];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    CGRect b = self.view.bounds;
    CGRect s = [UIScreen mainScreen].bounds;
    static BOOL once = NO;
    if (!once) {
        once = YES;
        [self log:@"窗口 %.0fx%.0f / 屏幕 %.0fx%.0f",
              b.size.width, b.size.height, s.size.width, s.size.height];
    }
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
    if (_log.text.length) [_log scrollRangeToVisible:NSMakeRange(_log.text.length - 1, 1)];
}

- (void)refreshHint {
    NSString *aud = _pickedAud.count ? [NSString stringWithFormat:@" · 观演人 %lu", (unsigned long)_pickedAud.count] : @"";
    NSString *tm = @"";
    if (_fireDate) {
        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.dateFormat = @"HH:mm:ss";
        tm = [NSString stringWithFormat:@" · 定时 %@", [f stringFromDate:_fireDate]];
    }
    _hint.text = [NSString stringWithFormat:@"%@%@%@", _showName ?: @"未选演出", aud, tm];
}

#pragma mark - toolbar
- (void)onToolbar:(UIBarButtonItem *)it {
    switch (it.tag) {
        case 0: [self askSearch]; break;
        case 1: [self askLogin]; break;
        case 2: [self startMonitor]; break;
        case 3: [self stopMonitor]; break;
        case 4: [self showAudiences]; break;
        case 5: [self askSchedule]; break;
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
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"登录"
        message:@"推荐用网页登录（自动带上 WAF cookie）；也可粘贴 cURL" 
        preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"🌐 网页登录（推荐）"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) { [self openWebLogin]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"📋 粘贴 cURL / token"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) { [self askPasteLogin]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"⤴️ 导出当前 token"
                                             style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *a) { [self exportToken]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)exportToken {
    NSString *tk = [API shared].token ?: @"";
    NSString *ck = [API shared].cookie ?: @"";
    NSString *msg = [NSString stringWithFormat:@"token：%lu 字符\n%@\n\nCookie：%lu 字符\n%@",
                     (unsigned long)tk.length, tk.length ? tk : @"(空)",
                     (unsigned long)ck.length, ck.length ? ck : @"(空)"];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"导出 token"
        message:msg preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"复制 token" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string = tk;
        [self log:@"token 已复制到剪贴板（%lu 字符）", (unsigned long)tk.length];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"复制 token+Cookie" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string =
            [NSString stringWithFormat:@"access-token: %@\nCookie: %@", tk, ck];
        [self log:@"token + cookie 已复制到剪贴板"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)openWebLogin {
    LoginWebVC *vc = [[LoginWebVC alloc] init];
    __weak typeof(self) ws = self;
    vc.onDone = ^(NSString *token, NSString *cookie) {
        [API shared].token = token ?: @"";
        if (cookie.length) [API shared].cookie = cookie;
        [[API shared] saveAuth];
        [ws log:@"网页登录成功，token %lu 字符 / cookie %lu 字符",
             (unsigned long)[API shared].token.length, (unsigned long)[API shared].cookie.length];
        [ws refreshHint];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)askPasteLogin {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"登录"
        message:@"粘贴抓包 cURL（含 access-token）或直接贴 token"
        preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"curl ... / access-token ...";
        tf.text = [API shared].token.length ? [API shared].token : @"";
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        NSString *t = ac.textFields.firstObject.text ?: @"";
        if ([[API shared] importCurl:t]) {
            [self log:@"登录成功，token %lu 字符", (unsigned long)[API shared].token.length];
            [self refreshHint];
        } else {
            [self log:@"解析失败：没找到 access-token"];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - 观演人
- (void)loadAudiences {
    [[API shared] audiences:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { [self log:@"观演人接口错误 %@", err.localizedDescription]; return; }
            self->_audiences = items;
            if (items.count == 0) {
                [self log:@"该账号暂无观演人：请到壹票达网页「我的 → 观演人」添加实名信息后再试"];
            } else {
                [self log:@"观演人 %lu 位", (unsigned long)items.count];
            }
            [self refreshHint];
        });
    }];
}

- (void)showAudiences {
    if (_audiences.count == 0) {
        [self log:@"正在重新拉取观演人..."];
        [self loadAudiences];
        return;
    }
    _rows = _audiences; _mode = @"audiences";
    [_table reloadData];
    [self log:@"点行切换观演人（✅=已选）"];
}

#pragma mark - 定时
- (void)askSchedule {
    ScheduleVC *vc = [[ScheduleVC alloc] init];
    vc.initialDate = _fireDate ?: [NSDate date];
    __weak typeof(self) ws = self;
    vc.onPick = ^(NSDate *fire) {
        RootVC *me = ws; if (!me) return;
        me->_fireDate = fire;
        [me log:@"定时已设定 %@（到点自动开抢）", [me fmtTime:fire]];
        [me refreshHint];
        [me->_clockTimer invalidate];
        me->_clockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                           target:me
                                                         selector:@selector(clockTick)
                                                         userInfo:nil repeats:YES];
        [me clockTick];
    };
    vc.onClear = ^{
        RootVC *me = ws; if (!me) return;
        [me->_clockTimer invalidate]; me->_clockTimer = nil;
        me->_fireDate = nil;
        [me log:@"定时已撤销"];
        [me refreshHint];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (NSString *)fmtTime:(NSDate *)d {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss";
    return [f stringFromDate:d];
}

- (void)clockTick {
    if (!_fireDate) return;
    if ([_fireDate timeIntervalSinceNow] <= 0) {
        [_clockTimer invalidate]; _clockTimer = nil;
        _fireDate = nil;
        [self log:@"⏰ 定时时间到，自动启动监控"];
        [self refreshHint];
        [self startMonitor];
    }
}

#pragma mark - 列表
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _rows.count; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"c";
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                              reuseIdentifier:cid];
    NSDictionary *d = _rows[ip.row];
    cell.accessoryType = UITableViewCellAccessoryNone;

    if ([_mode isEqualToString:@"shows"]) {
        cell.textLabel.text = d[@"showName"];
        NSString *st = d[@"showStatus"] ?: @"";
        id priceVO = d[@"minOriginalPriceVO"];
        NSString *price = [priceVO isKindOfClass:[NSDictionary class]] ? priceVO[@"yuanNum"] : @"";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  ¥%@  %@", st, price, d[@"showDate"] ?: @""];
    } else if ([_mode isEqualToString:@"sessions"]) {
        cell.textLabel.text = d[@"sessionName"];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"限购 %@", d[@"limitation"] ?: @""];
    } else if ([_mode isEqualToString:@"audiences"]) {
        NSString *aid = d[@"id"] ?: @"";
        cell.textLabel.text = [NSString stringWithFormat:@"%@ (%@岁) %@",
                               d[@"name"] ?: @"", d[@"age"] ?: @"", d[@"idType"] ?: @""];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  id=%@", d[@"idNo"] ?: @"", aid];
        cell.accessoryType = [_pickedAud containsObject:aid]
            ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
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

    if ([_mode isEqualToString:@"audiences"]) {
        NSString *aid = d[@"id"] ?: @"";
        if ([_pickedAud containsObject:aid]) [_pickedAud removeObject:aid];
        else [_pickedAud addObject:aid];
        [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
        [self log:@"观演人已选 %lu 位", (unsigned long)_pickedAud.count];
        [self refreshHint];
        return;
    }

    if ([_mode isEqualToString:@"shows"]) {
        _showId = d[@"showId"]; _showName = d[@"showName"];
        [self refreshHint];
        [self log:@"加载 %@", _showName];
        [[API shared] sessions:_showId completion:^(NSArray *items, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (err) { [self log:@"场次失败 %@", err.localizedDescription]; return; }
                self->_rows = items; self->_mode = @"sessions";
                [self->_table reloadData];
                [self log:@"场次 %lu 个", (unsigned long)items.count];
            });
        }];
        [self loadAudiences];
        [self log:@"提示：实名票请点「观演人」勾选"];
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
    [self log:@"监控已启动（间隔 %ldms 阈值 %ld，观演人 %lu）",
          (long)_intervalMs, (long)_threshold, (unsigned long)_pickedAud.count];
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
            RootVC *me = weakSelf; if (!me) return;
            if (err) { [me log:@"轮询失败 %@", err.localizedDescription]; return; }
            me->_rows = items; [me->_table reloadData];
            for (NSDictionary *p in items) {
                NSInteger cnt = [p[@"canBuyCount"] integerValue];
                BOOL stop = [p[@"isStopSale"] boolValue];
                NSString *pid = p[@"seatPlanId"];
                if (cnt >= me->_threshold && !stop && ![me->_fired containsObject:pid]) {
                    [me->_fired addObject:pid];
                    [me log:@"%@ 可购 %ld 张，提交订单...", p[@"seatPlanName"], (long)cnt];
                    if (me->_autoOrder) {
                        NSArray *auds = [me->_pickedAud allObjects] ?: @[];
                        [[API shared] createOrder:me->_showId session:me->_sessionId sku:pid
                                            price:[p[@"originalPrice"] doubleValue]
                                        audiences:auds
                                       completion:^(NSInteger code, NSString *raw) {
                            dispatch_async(dispatch_get_main_queue(), ^{
                                NSString *head = raw.length ? [raw substringToIndex:MIN((NSUInteger)40, raw.length)] : @"";
                                if (code == 200) [me log:@"✅ 下单成功 %@", head];
                                else [me log:@"⚠️ 被拦 %ld %@", (long)code, head];
                            });
                        }];
                    }
                }
            }
        });
    }];
}

@end
