//
//  RootVC.m —— 电脑复刻版布局（单屏）：顶部按钮行 / 搜索 / 演出表 / 场次 / 票档表 / 观演人 / 参数 / 日志
//
#import "RootVC.h"
#import "API.h"
#import "LoginWebVC.h"
#import "ScheduleVC.h"
#import "WebBridge.h"

@interface RootVC () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate> {
    UIScrollView *_scroll;
    UIStackView *_stack;
    UILabel *_hint;
    UITextField *_kw;
    UITableView *_showTable;
    UILabel *_sessionLabel;
    UITableView *_planTable;
    UIStackView *_audRow;
    UITextField *_thrField;
    UITextField *_ivField;
    UISwitch *_autoSwitch;
    UITextView *_log;
    NSArray *_shows;
    NSArray *_sessions;
    NSArray *_plans;
    NSArray *_audiences;
    NSMutableSet *_pickedAud;
    NSString *_showId, *_showName, *_sessionId, *_sessionName;
    NSInteger _threshold, _intervalMs;
    NSTimer *_timer, *_clockTimer;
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
    _shows = @[]; _sessions = @[]; _plans = @[]; _audiences = @[];
    _pickedAud = [NSMutableSet set]; _logs = [NSMutableArray array]; _fired = [NSMutableSet set];
    _threshold = 1; _intervalMs = 1000;

    [[WebBridge shared] attachTo:self.view];

    // ---------- 顶部按钮行 ----------
    UIScrollView *bar = [[UIScrollView alloc] init];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.showsHorizontalScrollIndicator = NO;
    bar.backgroundColor = [UIColor colorWithWhite:0.96 alpha:1];
    [self.view addSubview:bar];

    UIStackView *barStack = [[UIStackView alloc] init];
    barStack.translatesAutoresizingMaskIntoConstraints = NO;
    barStack.axis = UILayoutConstraintAxisHorizontal;
    barStack.spacing = 4;
    barStack.alignment = UIStackViewAlignmentCenter;
    [bar addSubview:barStack];

    NSArray *titles = @[@"搜索", @"登录", @"监控", @"停止", @"观演人", @"定时", @"清空"];
    for (NSInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13];
        b.tag = i;
        [b addTarget:self action:@selector(onBarButton:) forControlEvents:UIControlEventTouchUpInside];
        b.contentEdgeInsets = UIEdgeInsetsMake(6, 10, 6, 10);
        [b.heightAnchor constraintEqualToConstant:34].active = YES;
        [b.widthAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
        [barStack addArrangedSubview:b];
    }

    // ---------- 中部滚动区 ----------
    _scroll = [[UIScrollView alloc] init];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:_scroll];

    _stack = [[UIStackView alloc] init];
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 6;
    _stack.alignment = UIStackViewAlignmentFill;
    [_scroll addSubview:_stack];

    // 搜索行
    UIStackView *searchRow = [self hStack];
    _kw = [[UITextField alloc] init];
    _kw.placeholder = @"搜索演出 / 艺人";
    _kw.text = @"音乐会";
    _kw.borderStyle = UITextBorderStyleRoundedRect;
    _kw.font = [UIFont systemFontOfSize:14];
    _kw.delegate = self;
    _kw.returnKeyType = UIReturnKeySearch;
    _kw.translatesAutoresizingMaskIntoConstraints = NO;
    [_kw.heightAnchor constraintEqualToConstant:34].active = YES;
    UIButton *goBtn = [self smallButton:@"搜索" action:@selector(doSearch)];
    [searchRow addArrangedSubview:_kw];
    [searchRow addArrangedSubview:goBtn];
    [goBtn.widthAnchor constraintEqualToConstant:56].active = YES;
    [_stack addArrangedSubview:searchRow];

    // 演出列表
    _showTable = [self makeTable:1 height:150];
    [_stack addArrangedSubview:[self caption:@"演出（点行加载 - 显示全部）"]];
    [_stack addArrangedSubview:_showTable];

    // 场次行
    UIStackView *sessRow = [self hStack];
    _sessionLabel = [[UILabel alloc] init];
    _sessionLabel.font = [UIFont systemFontOfSize:13];
    _sessionLabel.text = @"场次：未选择";
    _sessionLabel.numberOfLines = 1;
    UIButton *sessBtn = [self smallButton:@"切换场次" action:@selector(pickSession)];
    [sessRow addArrangedSubview:_sessionLabel];
    [sessRow addArrangedSubview:sessBtn];
    [sessBtn.widthAnchor constraintEqualToConstant:76].active = YES;
    [_stack addArrangedSubview:sessRow];

    // 票档列表
    _planTable = [self makeTable:2 height:170];
    [_stack addArrangedSubview:[self caption:@"票档 / 可购数量"]];
    [_stack addArrangedSubview:_planTable];

    // 观演人
    [_stack addArrangedSubview:[self caption:@"观演人（点名字切换）"]];
    _audRow = [self hStack];
    _audRow.alignment = UIStackViewAlignmentLeading;
    _audRow.distribution = UIStackViewDistributionFillProportionally;
    [_stack addArrangedSubview:_audRow];

    // 参数行
    UIStackView *paramRow = [self hStack];
    UILabel *l1 = [self miniLabel:@"阈值"];
    _thrField = [self miniField:@"1" width:38];
    UILabel *l2 = [self miniLabel:@"间隔ms"];
    _ivField = [self miniField:@"1000" width:62];
    _autoSwitch = [[UISwitch alloc] init];
    _autoSwitch.transform = CGAffineTransformMakeScale(0.8, 0.8);
    UILabel *l3 = [self miniLabel:@"自动下单"];
    [paramRow addArrangedSubview:l1];
    [paramRow addArrangedSubview:_thrField];
    [paramRow addArrangedSubview:l2];
    [paramRow addArrangedSubview:_ivField];
    [paramRow addArrangedSubview:l3];
    [paramRow addArrangedSubview:_autoSwitch];
    [_stack addArrangedSubview:paramRow];

    // 启动按钮
    UIButton *runBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    runBtn.backgroundColor = [UIColor colorWithRed:0.18 green:0.62 blue:0.28 alpha:1];
    [runBtn setTitle:@"▶ 启动监控" forState:UIControlStateNormal];
    [runBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    runBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    runBtn.layer.cornerRadius = 8;
    runBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [runBtn.heightAnchor constraintEqualToConstant:40].active = YES;
    [runBtn addTarget:self action:@selector(toggleMonitor) forControlEvents:UIControlEventTouchUpInside];
    [_stack addArrangedSubview:runBtn];

    // ---------- 日志 ----------
    _log = [[UITextView alloc] init];
    _log.translatesAutoresizingMaskIntoConstraints = NO;
    _log.editable = NO;
    _log.font = [UIFont fontWithName:@"Menlo" size:9];
    _log.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    _log.textColor = [UIColor colorWithRed:0.2 green:1 blue:0.3 alpha:1];
    [self.view addSubview:_log];

    _hint = [[UILabel alloc] init];
    _hint.translatesAutoresizingMaskIntoConstraints = NO;
    _hint.font = [UIFont systemFontOfSize:11];
    _hint.textColor = [UIColor grayColor];
    _hint.text = @"未选演出";
    [self.view addSubview:_hint];

    // ---------- 约束 ----------
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [bar.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.heightAnchor constraintEqualToConstant:40],

        [barStack.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:8],
        [barStack.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-8],
        [barStack.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [barStack.heightAnchor constraintEqualToConstant:34],

        [_hint.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:2],
        [_hint.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [_hint.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [_hint.heightAnchor constraintEqualToConstant:16],

        [_scroll.topAnchor constraintEqualToAnchor:_hint.bottomAnchor constant:2],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:8],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8],
        [_scroll.bottomAnchor constraintEqualToAnchor:_log.topAnchor constant:-4],

        [_stack.topAnchor constraintEqualToAnchor:_scroll.topAnchor],
        [_stack.leadingAnchor constraintEqualToAnchor:_scroll.leadingAnchor],
        [_stack.trailingAnchor constraintEqualToAnchor:_scroll.trailingAnchor],
        [_stack.bottomAnchor constraintEqualToAnchor:_scroll.bottomAnchor],
        [_stack.widthAnchor constraintEqualToAnchor:_scroll.widthAnchor],

        [_log.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_log.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_log.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_log.heightAnchor constraintEqualToConstant:210],
    ]];

    [self log:@"Token %@  v1.1", [API shared].token.length ? @"已加载 ✅" : @"未加载 ❌"];
    [self log:@"网关 %@", GW_HOST];
}

#pragma mark - 小工具
- (UIStackView *)hStack {
    UIStackView *s = [[UIStackView alloc] init];
    s.axis = UILayoutConstraintAxisHorizontal;
    s.spacing = 6;
    s.alignment = UIStackViewAlignmentCenter;
    return s;
}

- (UILabel *)caption:(NSString *)t {
    UILabel *l = [[UILabel alloc] init];
    l.text = t;
    l.font = [UIFont boldSystemFontOfSize:11];
    l.textColor = [UIColor darkGrayColor];
    return l;
}

- (UILabel *)miniLabel:(NSString *)t {
    UILabel *l = [[UILabel alloc] init];
    l.text = t;
    l.font = [UIFont systemFontOfSize:12];
    return l;
}

- (UITextField *)miniField:(NSString *)v width:(CGFloat)w {
    UITextField *f = [[UITextField alloc] init];
    f.text = v;
    f.borderStyle = UITextBorderStyleRoundedRect;
    f.font = [UIFont systemFontOfSize:12];
    f.keyboardType = UIKeyboardTypeNumberPad;
    [f.widthAnchor constraintEqualToConstant:w].active = YES;
    [f.heightAnchor constraintEqualToConstant:28].active = YES;
    return f;
}

- (UIButton *)smallButton:(NSString *)t action:(SEL)a {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:t forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13];
    b.backgroundColor = [UIColor colorWithRed:0.91 green:0.27 blue:0.12 alpha:1];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.layer.cornerRadius = 6;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.heightAnchor constraintEqualToConstant:34].active = YES;
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UITableView *)makeTable:(NSInteger)tag height:(CGFloat)h {
    UITableView *t = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    t.tag = tag;
    t.dataSource = self;
    t.delegate = self;
    t.rowHeight = 38;
    t.translatesAutoresizingMaskIntoConstraints = NO;
    [t.heightAnchor constraintEqualToConstant:h].active = YES;
    t.layer.borderColor = [UIColor colorWithWhite:0.9 alpha:1].CGColor;
    t.layer.borderWidth = 1;
    t.layer.cornerRadius = 6;
    return t;
}

#pragma mark - 日志
- (void)log:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss";
    [_logs addObject:[NSString stringWithFormat:@"[%@] %@", [f stringFromDate:[NSDate date]], s]];
    if (_logs.count > 300) [_logs removeObjectAtIndex:0];
    _log.text = [_logs componentsJoinedByString:@"\n"];
    if (_log.text.length) [_log scrollRangeToVisible:NSMakeRange(_log.text.length - 1, 1)];
}

- (NSString *)fmtTime:(NSDate *)d {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss";
    return [f stringFromDate:d];
}

- (void)refreshHint {
    NSString *aud = _pickedAud.count ? [NSString stringWithFormat:@" · 观演人 %lu", (unsigned long)_pickedAud.count] : @"";
    NSString *tm = _fireDate ? [NSString stringWithFormat:@" · 定时 %@", [self fmtTime:_fireDate]] : @"";
    _hint.text = [NSString stringWithFormat:@"%@%@%@", _showName ?: @"未选演出", aud, tm];
}

#pragma mark - 顶部按钮
- (void)onBarButton:(UIButton *)b {
    switch (b.tag) {
        case 0: [self doSearch]; break;
        case 1: [self askLogin]; break;
        case 2: [self startMonitor]; break;
        case 3: [self stopMonitor]; break;
        case 4: [self reloadAudiences]; break;
        case 5: [self askSchedule]; break;
        default: [_logs removeAllObjects]; _log.text = @""; break;
    }
}

#pragma mark - 搜索
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    if (tf == _kw) [self doSearch];
    return YES;
}

- (void)doSearch {
    [_kw resignFirstResponder];
    NSString *kw = _kw.text.length ? _kw.text : @"音乐会";
    [self log:@"搜索「%@」...", kw];
    [[API shared] search:kw completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { [self log:@"搜索失败 %@", err.localizedDescription]; return; }
            self->_shows = items;
            [self->_showTable reloadData];
            [self log:@"得到 %lu 条", (unsigned long)items.count];
        });
    }];
}

#pragma mark - 列表
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return tv.tag == 1 ? _shows.count : _plans.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"c";
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                              reuseIdentifier:cid];
    cell.textLabel.font = [UIFont systemFontOfSize:13];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:10];

    if (tv.tag == 1) {
        NSDictionary *d = _shows[ip.row];
        cell.textLabel.text = d[@"showName"];
        id vo = d[@"minOriginalPriceVO"];
        NSString *price = [vo isKindOfClass:[NSDictionary class]] ? vo[@"yuanNum"] : @"";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  ¥%@  %@", d[@"showStatus"] ?: @"", price, d[@"showDate"] ?: @""];
    } else {
        NSDictionary *d = _plans[ip.row];
        NSString *pid = d[@"seatPlanId"] ?: @"";
        cell.textLabel.text = [NSString stringWithFormat:@"%@   可购 %@", d[@"seatPlanName"] ?: @"", d[@"canBuyCount"] ?: @0];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  ¥%@", pid, d[@"originalPrice"] ?: @""];
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (tv.tag == 1) {
        NSDictionary *d = _shows[ip.row];
        _showId = d[@"showId"]; _showName = d[@"showName"];
        [self refreshHint];
        [self log:@"加载 %@", _showName];
        [[API shared] sessions:_showId completion:^(NSArray *items, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (err) { [self log:@"场次失败 %@", err.localizedDescription]; return; }
                self->_sessions = items;
                [self log:@"场次 %lu 个", (unsigned long)items.count];
                if (items.count) [self useSession:items[0]];
            });
        }];
        [self reloadAudiences];
    } else {
        NSDictionary *d = _plans[ip.row];
        [self log:@"选中 %@ ¥%@", d[@"seatPlanName"], d[@"originalPrice"]];
    }
}

- (void)useSession:(NSDictionary *)s {
    _sessionId = s[@"bizShowSessionId"];
    _sessionName = s[@"sessionName"];
    _sessionLabel.text = [NSString stringWithFormat:@"场次：%@", _sessionName ?: @"-"];
    [self log:@"场次 %@", _sessionName];
    [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { [self log:@"票档失败 %@", err.localizedDescription]; return; }
            self->_plans = items;
            [self->_planTable reloadData];
            [self log:@"票档 %lu 个", (unsigned long)items.count];
        });
    }];
}

- (void)pickSession {
    if (_sessions.count == 0) { [self log:@"先选一场演出"]; return; }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"选择场次"
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *s in _sessions) {
        NSString *nm = s[@"sessionName"] ?: @"-";
        [ac addAction:[UIAlertAction actionWithTitle:nm style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *a) { [self useSession:s]; }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - 观演人
- (void)reloadAudiences {
    [self log:@"拉取观演人..."];
    [[API shared] audiences:^(NSArray *items, NSString *diag, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { [self log:@"观演人错误 %@", err.localizedDescription]; return; }
            self->_audiences = items ?: @[];
            if (self->_audiences.count == 0) {
                NSString *head = diag.length ? [diag substringToIndex:MIN((NSUInteger)110, diag.length)] : @"(空响应)";
                [self log:@"观演人 0 位｜原始返回：%@", head];
            } else {
                [self log:@"观演人 %lu 位", (unsigned long)self->_audiences.count];
            }
            [self renderAudienceButtons];
            [self refreshHint];
        });
    }];
}

- (void)renderAudienceButtons {
    for (UIView *v in _audRow.arrangedSubviews) {
        [_audRow removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    if (_audiences.count == 0) {
        UILabel *l = [[UILabel alloc] init];
        l.text = @"（无，去网页「我的→观演人」添加）";
        l.font = [UIFont systemFontOfSize:11];
        l.textColor = [UIColor grayColor];
        [_audRow addArrangedSubview:l];
        return;
    }
    for (NSDictionary *a in _audiences) {
        NSString *aid = a[@"id"] ?: @"";
        BOOL on = [_pickedAud containsObject:aid];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:[NSString stringWithFormat:@"%@ %@", on ? @"✅" : @"⬜️", a[@"name"] ?: @"-"]
           forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12];
        b.tag = [_audiences indexOfObject:a];
        [b addTarget:self action:@selector(toggleAud:) forControlEvents:UIControlEventTouchUpInside];
        b.contentEdgeInsets = UIEdgeInsetsMake(4, 8, 4, 8);
        b.layer.borderColor = [UIColor colorWithWhite:0.85 alpha:1].CGColor;
        b.layer.borderWidth = 1;
        b.layer.cornerRadius = 6;
        [b.heightAnchor constraintEqualToConstant:30].active = YES;
        [_audRow addArrangedSubview:b];
    }
}

- (void)toggleAud:(UIButton *)b {
    NSDictionary *a = _audiences[b.tag];
    NSString *aid = a[@"id"] ?: @"";
    if ([_pickedAud containsObject:aid]) [_pickedAud removeObject:aid];
    else [_pickedAud addObject:aid];
    [self renderAudienceButtons];
    [self log:@"已选观演人 %lu 位", (unsigned long)_pickedAud.count];
    [self refreshHint];
}

#pragma mark - 登录
- (void)askLogin {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"登录"
        message:@"推荐网页登录（自动带 WAF cookie）" preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"🌐 网页登录（推荐）" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [self openWebLogin]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"📋 粘贴 cURL / token" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [self askPasteLogin]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"⤴️ 导出当前 token" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [self exportToken]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)openWebLogin {
    LoginWebVC *vc = [[LoginWebVC alloc] init];
    __weak typeof(self) ws = self;
    vc.onDone = ^(NSString *token, NSString *cookie) {
        [API shared].token = token ?: @"";
        if (cookie.length) [API shared].cookie = cookie;
        [[API shared] saveAuth];
        [ws log:@"网页登录成功 token %lu / cookie %lu",
             (unsigned long)[API shared].token.length, (unsigned long)[API shared].cookie.length];
        [[WebBridge shared] loadHome];
        [ws refreshHint];
        [ws reloadAudiences];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)askPasteLogin {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"登录"
        message:@"粘贴 cURL（含 access-token）或 token" preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"curl ... / access-token ...";
        tf.text = [API shared].token.length ? [API shared].token : @"";
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        if ([[API shared] importCurl:ac.textFields.firstObject.text ?: @""]) {
            [self log:@"登录成功 token %lu", (unsigned long)[API shared].token.length];
            [[WebBridge shared] loadHome];
            [self refreshHint];
        } else {
            [self log:@"解析失败：没找到 access-token"];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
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
        [self log:@"token 已复制（%lu 字符）", (unsigned long)tk.length];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"复制 token+Cookie" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string =
            [NSString stringWithFormat:@"access-token: %@\nCookie: %@", tk, ck];
        [self log:@"token + cookie 已复制"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - 定时
- (void)askSchedule {
    ScheduleVC *vc = [[ScheduleVC alloc] init];
    vc.initialDate = _fireDate ?: [NSDate date];
    __weak typeof(self) ws = self;
    vc.onPick = ^(NSDate *fire) {
        RootVC *me = ws; if (!me) return;
        me->_fireDate = fire;
        [me log:@"定时已设定 %@", [me fmtTime:fire]];
        [me refreshHint];
        [me->_clockTimer invalidate];
        me->_clockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:me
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

#pragma mark - 监控
- (void)toggleMonitor {
    if (_timer) [self stopMonitor];
    else [self startMonitor];
}

- (void)startMonitor {
    if (!_showId || !_sessionId) { [self log:@"先选演出和场次"]; return; }
    _threshold = [_thrField.text integerValue] ?: 1;
    _intervalMs = MAX([_ivField.text integerValue], 300);
    [_timer invalidate];
    [self log:@"监控已启动 间隔 %ldms 阈值 %ld 观演人 %lu",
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
            me->_plans = items;
            [me->_planTable reloadData];
            for (NSDictionary *p in items) {
                NSInteger cnt = [p[@"canBuyCount"] integerValue];
                BOOL stop = [p[@"isStopSale"] boolValue];
                NSString *pid = p[@"seatPlanId"];
                if (cnt >= me->_threshold && !stop && ![me->_fired containsObject:pid]) {
                    [me->_fired addObject:pid];
                    [me log:@"%@ 可购 %ld 张，提交订单...", p[@"seatPlanName"], (long)cnt];
                    if (me->_autoSwitch.isOn) {
                        NSArray *auds = [me->_pickedAud allObjects] ?: @[];
                        [[API shared] createOrder:me->_showId session:me->_sessionId sku:pid
                                            price:[p[@"originalPrice"] doubleValue]
                                        audiences:auds
                                       completion:^(NSDictionary *json, NSInteger code, NSString *raw) {
                            dispatch_async(dispatch_get_main_queue(), ^{
                                NSString *head = raw.length ? [raw substringToIndex:MIN((NSUInteger)80, raw.length)] : @"";
                                NSInteger biz = json ? [json[@"statusCode"] integerValue] : -1;
                                NSString *cm = json[@"comments"] ?: @"";
                                if (code == 200 && biz == 200) {
                                    [me log:@"✅ 下单成功(%@) %@", cm, head];
                                } else if (code == 200) {
                                    [me log:@"⏳ 业务码 %ld %@ %@", (long)biz, cm, head];
                                } else {
                                    [me log:@"⚠️ HTTP %ld %@", (long)code, head];
                                }
                            });
                        }];
                        return;   // 一轮只下一单
                    }
                }
            }
        });
    }];
}

@end
