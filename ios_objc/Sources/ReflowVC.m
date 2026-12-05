//
//  ReflowVC.m —— 回流模式（独立页面，只抓 0→N 的回流票，与常规监控互不干扰）
//
#import "ReflowVC.h"
#import "API.h"
#import "Theme.h"
#import <AudioToolbox/AudioToolbox.h>

@interface ReflowVC () <UITextFieldDelegate> {
    UILabel *_info;
    UILabel *_hint;
    UITextField *_thrField;
    UITextField *_ivField;
    UITextField *_retryField;
    UISwitch *_autoSwitch;
    UIButton *_runBtn;
    UILabel *_summary;
    UITextView *_log;
    UIView *_logCard;
    NSMutableArray *_logs;
    NSMutableDictionary *_lastStock;
    NSMutableDictionary *_lastTry;
    NSTimer *_timer;
    BOOL _submitting;
    NSInteger _thr;
    NSInteger _iv;
    NSInteger _retryN;
    NSInteger _reflowHits;
}
@end

@implementation ReflowVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"今日有票";
    self.view.backgroundColor = [Theme paper];
    _logs = [NSMutableArray array];
    _lastStock = [NSMutableDictionary dictionary];
    _lastTry = [NSMutableDictionary dictionary];
    _thr = 1;
    _iv = 300;                     // 回流模式默认更快

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(close)];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = [Theme cardGap];
    [scroll addSubview:stack];

    // ---------- 标题 ----------
    UILabel *title = [[UILabel alloc] init];
    title.text = @"回流模式";
    title.font = [Theme display];
    title.textColor = [Theme ink];
    [stack addArrangedSubview:title];

    // ---------- 任务卡 ----------
    UIView *taskCard = [[UIView alloc] init];
    [Theme stylePebble:taskCard];
    _info = [[UILabel alloc] init];
    _info.translatesAutoresizingMaskIntoConstraints = NO;
    _info.numberOfLines = 0;
    _info.font = [Theme body];
    _info.textColor = [Theme text];
    _info.hidden = YES;   // 信息统一由下方四行摘要承担
    [taskCard addSubview:_info];

    // 摘要行：城市 艺人 时间 观演人 票档 + 价格×N（红）
    _summary = [[UILabel alloc] init];
    _summary.translatesAutoresizingMaskIntoConstraints = NO;
    _summary.numberOfLines = 0;
    [taskCard addSubview:_summary];
    [NSLayoutConstraint activateConstraints:@[
        [_info.topAnchor constraintEqualToAnchor:taskCard.topAnchor constant:18],
        [_info.leadingAnchor constraintEqualToAnchor:taskCard.leadingAnchor constant:18],
        [_info.trailingAnchor constraintEqualToAnchor:taskCard.trailingAnchor constant:-18],
        [_summary.topAnchor constraintEqualToAnchor:taskCard.topAnchor constant:18],
        [_summary.leadingAnchor constraintEqualToAnchor:taskCard.leadingAnchor constant:18],
        [_summary.trailingAnchor constraintEqualToAnchor:taskCard.trailingAnchor constant:-18],
        [_summary.bottomAnchor constraintEqualToAnchor:taskCard.bottomAnchor constant:-18],
    ]];
    [stack addArrangedSubview:taskCard];

    // ---------- 参数卡 ----------
    UIView *paramCard = [[UIView alloc] init];
    [Theme stylePebble:paramCard];
    [stack addArrangedSubview:paramCard];

    UILabel *ph = [[UILabel alloc] init];
    ph.translatesAutoresizingMaskIntoConstraints = NO;
    ph.text = @"回流参数";
    ph.font = [Theme sectionHead];
    ph.textColor = [Theme ink];
    [paramCard addSubview:ph];

    UILabel *l1 = [self label:@"库存阈值"];
    UILabel *l2 = [self label:@"间隔(ms)"];
    UILabel *l3 = [self label:@"自动下单"];
    _thrField = [self field:@"1" width:56];
    _ivField = [self field:@"300" width:66];
    UILabel *l4 = [self label:@"连抢次数"];
    _retryField = [self field:@"3" width:48];
    _autoSwitch = [[UISwitch alloc] init];
    _autoSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    _autoSwitch.onTintColor = [Theme ink];

    _runBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _runBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_runBtn setTitle:@"🔥 启动回流监控" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:_runBtn];
    _runBtn.layer.cornerRadius = 22;
    [_runBtn.heightAnchor constraintEqualToConstant:44].active = YES;
    [_runBtn addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];

    for (UIView *v in @[l1, l2, l3, l4, _thrField, _ivField, _retryField, _autoSwitch, _runBtn]) [paramCard addSubview:v];

    UILabel *rule = [[UILabel alloc] init];
    rule.translatesAutoresizingMaskIntoConstraints = NO;
    rule.backgroundColor = [Theme hairline];
    [paramCard addSubview:rule];

    [NSLayoutConstraint activateConstraints:@[
        [ph.topAnchor constraintEqualToAnchor:paramCard.topAnchor constant:16],
        [ph.leadingAnchor constraintEqualToAnchor:paramCard.leadingAnchor constant:18],

        [rule.topAnchor constraintEqualToAnchor:ph.bottomAnchor constant:10],
        [rule.leadingAnchor constraintEqualToAnchor:paramCard.leadingAnchor constant:18],
        [rule.trailingAnchor constraintEqualToAnchor:paramCard.trailingAnchor constant:-18],
        [rule.heightAnchor constraintEqualToConstant:1],

        [l1.leadingAnchor constraintEqualToAnchor:paramCard.leadingAnchor constant:18],
        [l1.topAnchor constraintEqualToAnchor:rule.bottomAnchor constant:16],
        [_thrField.centerYAnchor constraintEqualToAnchor:l1.centerYAnchor],
        [_thrField.leadingAnchor constraintEqualToAnchor:l1.trailingAnchor constant:8],

        [l2.leadingAnchor constraintEqualToAnchor:_thrField.trailingAnchor constant:16],
        [l2.centerYAnchor constraintEqualToAnchor:l1.centerYAnchor],
        [_ivField.centerYAnchor constraintEqualToAnchor:l1.centerYAnchor],
        [_ivField.leadingAnchor constraintEqualToAnchor:l2.trailingAnchor constant:8],

        [l3.leadingAnchor constraintEqualToAnchor:paramCard.leadingAnchor constant:18],
        [l3.topAnchor constraintEqualToAnchor:l1.bottomAnchor constant:22],
        [_autoSwitch.centerYAnchor constraintEqualToAnchor:l3.centerYAnchor],
        [_autoSwitch.leadingAnchor constraintEqualToAnchor:l3.trailingAnchor constant:10],

        [l4.leadingAnchor constraintEqualToAnchor:_autoSwitch.trailingAnchor constant:16],
        [l4.centerYAnchor constraintEqualToAnchor:l3.centerYAnchor],
        [_retryField.centerYAnchor constraintEqualToAnchor:l3.centerYAnchor],
        [_retryField.leadingAnchor constraintEqualToAnchor:l4.trailingAnchor constant:8],

        [_runBtn.leadingAnchor constraintEqualToAnchor:paramCard.leadingAnchor constant:18],
        [_runBtn.trailingAnchor constraintEqualToAnchor:paramCard.trailingAnchor constant:-18],
        [_runBtn.topAnchor constraintEqualToAnchor:l3.bottomAnchor constant:24],
        [_runBtn.bottomAnchor constraintEqualToAnchor:paramCard.bottomAnchor constant:-18],
    ]];

    // ---------- 日志 ----------
    _logCard = [[UIView alloc] init];
    _logCard.translatesAutoresizingMaskIntoConstraints = NO;
    [Theme addBasaltGradient:_logCard];
    [stack addArrangedSubview:_logCard];

    UILabel *lh = [[UILabel alloc] init];
    lh.translatesAutoresizingMaskIntoConstraints = NO;
    lh.text = @"回流日志";
    lh.font = [Theme meta];
    lh.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    [_logCard addSubview:lh];

    _hint = [[UILabel alloc] init];
    _hint.translatesAutoresizingMaskIntoConstraints = NO;
    _hint.font = [Theme meta];
    _hint.textColor = [UIColor colorWithWhite:1 alpha:0.8];
    _hint.textAlignment = NSTextAlignmentRight;
    _hint.text = @"待启动";
    [_logCard addSubview:_hint];

    _log = [[UITextView alloc] init];
    _log.translatesAutoresizingMaskIntoConstraints = NO;
    _log.editable = NO;
    _log.backgroundColor = [UIColor clearColor];
    _log.font = [Theme mono];
    _log.textColor = [UIColor colorWithWhite:0.92 alpha:1];
    [_logCard addSubview:_log];

    [NSLayoutConstraint activateConstraints:@[
        [lh.topAnchor constraintEqualToAnchor:_logCard.topAnchor constant:16],
        [lh.leadingAnchor constraintEqualToAnchor:_logCard.leadingAnchor constant:18],
        [_hint.centerYAnchor constraintEqualToAnchor:lh.centerYAnchor],
        [_hint.trailingAnchor constraintEqualToAnchor:_logCard.trailingAnchor constant:-18],

        [_log.topAnchor constraintEqualToAnchor:lh.bottomAnchor constant:8],
        [_log.leadingAnchor constraintEqualToAnchor:_logCard.leadingAnchor constant:14],
        [_log.trailingAnchor constraintEqualToAnchor:_logCard.trailingAnchor constant:-14],
        [_log.heightAnchor constraintEqualToConstant:220],
        [_log.bottomAnchor constraintEqualToAnchor:_logCard.bottomAnchor constant:-14],
    ]];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],

        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor constant:8],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:[Theme pageMargin]],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-[Theme pageMargin]],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:-24],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-2 * [Theme pageMargin]],
    ]];

    [self renderSummary];
    [self log:@"只抓 0→N 的回流票，与常规监控互不影响"];
}

- (UILabel *)label:(NSString *)t {
    UILabel *l = [[UILabel alloc] init];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.text = t;
    l.font = [Theme body];
    l.textColor = [Theme text];
    return l;
}

- (UITextField *)field:(NSString *)v width:(CGFloat)w {
    UITextField *f = [[UITextField alloc] init];
    f.translatesAutoresizingMaskIntoConstraints = NO;
    f.text = v;
    f.font = [Theme body];
    f.textColor = [Theme ink];
    f.textAlignment = NSTextAlignmentCenter;
    f.backgroundColor = [Theme chip];
    f.layer.cornerRadius = 14;
    f.layer.cornerCurve = kCACornerCurveContinuous;
    f.keyboardType = UIKeyboardTypeNumberPad;
    [f.widthAnchor constraintEqualToConstant:w].active = YES;
    [f.heightAnchor constraintEqualToConstant:32].active = YES;
    return f;
}

// 摘要：四行信息，场次/观演人/票档用红色
- (void)renderSummary {
    NSString *show = _showName ?: @"-";
    NSString *sess = _sessionText ?: (_sessionName ?: @"-");
    NSString *auds = _audienceText ?: @"-";
    NSString *plan = _planText ?: @"-";

    NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];

    void (^add)(NSString *, NSString *, BOOL, CGFloat) = ^(NSString *k, NSString *v, BOOL hot, CGFloat size) {
        UIColor *kc = [Theme secondary];
        UIColor *vc = hot ? [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0] : [Theme ink];
        UIFont *kf = [UIFont systemFontOfSize:size weight:UIFontWeightRegular];
        UIFont *vf = [UIFont systemFontOfSize:size weight:hot ? UIFontWeightBold : UIFontWeightMedium];
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:k
            attributes:@{NSFontAttributeName: kf, NSForegroundColorAttributeName: kc}]];
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:v
            attributes:@{NSFontAttributeName: vf, NSForegroundColorAttributeName: vc}]];
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"
            attributes:@{NSFontAttributeName: kf}]];
    };

    add(@"演出：", show, NO, 14);
    add(@"已选场次：", sess, YES, 14);
    add(@"已选观演人：", auds, YES, 14);
    add(@"已选票档：", plan, YES, 14);

    // 去掉最后多余的换行
    if (as.length) [as deleteCharactersInRange:NSMakeRange(as.length - 1, 1)];
    _summary.attributedText = as;
}

- (void)close {
    [_timer invalidate]; _timer = nil;
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - 日志
- (void)log:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"[%@] %@", [f stringFromDate:[NSDate date]], s];
    [_logs addObject:line];
    if (_logs.count > 150) [_logs removeObjectAtIndex:0];

    BOOL green = ([s containsString:@"回流监控已启动"] || [s containsString:@"冷却结束"]);
    BOOL stopRed = ([s containsString:@"回流监控已停止"]);
    BOOL hot = green ? NO : (stopRed || [s containsString:@"回流票"] || [s containsString:@"命中"]
                             || [s containsString:@"下单"] || [s containsString:@"抢到"]);
    NSMutableAttributedString *as =
        [[NSMutableAttributedString alloc] initWithAttributedString:
            (_log.attributedText ?: [[NSAttributedString alloc] initWithString:@""])];
    [as appendAttributedString:[[NSAttributedString alloc]
        initWithString:[line stringByAppendingString:@"\n"]
            attributes:@{NSForegroundColorAttributeName: green
                            ? [Theme badgeSage]
                            : (hot ? [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0]
                                   : [UIColor colorWithWhite:0.92 alpha:1]),
                         NSFontAttributeName: hot
                            ? ([UIFont fontWithName:@"Menlo-Bold" size:11] ?: [UIFont boldSystemFontOfSize:11])
                            : [Theme mono]}]];
    _log.attributedText = as;
    if (as.length) [_log scrollRangeToVisible:NSMakeRange(as.length - 1, 1)];
}

// 日志：前缀常规色，尾部红色加粗（用于摘要行的「价格×N」）
- (void)logTail:(NSString *)head red:(NSString *)red {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss";
    NSString *ts = [NSString stringWithFormat:@"[%@] ", [f stringFromDate:[NSDate date]]];
    NSString *line = [NSString stringWithFormat:@"%@%@%@", ts, head ?: @"", red ?: @""];
    [_logs addObject:line];
    if (_logs.count > 150) [_logs removeObjectAtIndex:0];

    NSMutableAttributedString *as =
        [[NSMutableAttributedString alloc] initWithAttributedString:
            (_log.attributedText ?: [[NSAttributedString alloc] initWithString:@""])];
    [as appendAttributedString:[[NSAttributedString alloc]
        initWithString:line attributes:@{NSForegroundColorAttributeName: [Theme badgeMist],
                                         NSFontAttributeName: [Theme mono]}]];
    if (red.length) {
        NSRange rr = [line rangeOfString:red options:NSBackwardsSearch];
        if (rr.location != NSNotFound) {
            UIFont *bold = [UIFont fontWithName:@"Menlo-Bold" size:11] ?: [UIFont boldSystemFontOfSize:11];
            [as addAttributes:@{NSForegroundColorAttributeName:
                                    [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0],
                                NSFontAttributeName: bold}
                        range:rr];
        }
    }
    [as appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
    _log.attributedText = as;
    if (as.length) [_log scrollRangeToVisible:NSMakeRange(as.length - 1, 1)];
}

- (void)beep {
    AudioServicesPlaySystemSound(1007);
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
}

#pragma mark - 启停
- (void)toggle {
    if (_timer) { [self stop]; return; }
    if (!_showId.length || !_sessionId.length) { [self log:@"缺少场次信息，回首页选演出"]; return; }
    _thr = MAX([_thrField.text integerValue], 1);
    _iv = MAX([_ivField.text integerValue], 150);
    _retryN = MAX([_retryField.text integerValue], 1);
    [_lastStock removeAllObjects];
    [_lastTry removeAllObjects];
    _reflowHits = 0;
    _submitting = NO;

    [self log:@"回流监控已启动 间隔 %ldms 阈值 %ld 连抢 %ld 次 观演人 %lu",
         (long)_iv, (long)_thr, (long)_retryN, (unsigned long)_audienceIds.count];
    if (_summaryHead.length || _summaryPrice.length) {
        [self logTail:_summaryHead red:_summaryPrice];
    }
    _hint.text = [NSString stringWithFormat:@"运行中 %ldms", (long)_iv];
    [_runBtn setTitle:@"■ 停止回流监控" forState:UIControlStateNormal];
    _runBtn.backgroundColor = [Theme runningBlue];
    [_runBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];

    _timer = [NSTimer scheduledTimerWithTimeInterval:_iv / 1000.0
                                             target:self selector:@selector(tick)
                                           userInfo:nil repeats:YES];
    [self tick];
}

- (void)stop {
    [_timer invalidate]; _timer = nil;
    [_runBtn setTitle:@"🔥 启动回流监控" forState:UIControlStateNormal];
    _runBtn.backgroundColor = [Theme ink];
    [_runBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _hint.text = [NSString stringWithFormat:@"已停止 · 命中 %ld 次", (long)_reflowHits];
    [self log:@"回流监控已停止（累计回流命中 %ld 次）", (long)_reflowHits];
}

#pragma mark - 轮询
- (void)tick {
    __weak typeof(self) ws = self;
    [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            ReflowVC *me = ws; if (!me || !me->_timer) return;
            if (err) { [me log:@"轮询失败 %@", err.localizedDescription]; return; }
            if (me->_submitting) return;

            for (NSDictionary *p in items) {
                NSString *pid = p[@"seatPlanId"];
                NSInteger cnt = [p[@"canBuyCount"] integerValue];
                BOOL stop = [p[@"isStopSale"] boolValue];
                NSInteger old = [me->_lastStock[pid] integerValue];
                me->_lastStock[pid] = @(cnt);

                BOOL reflow = (!stop && old == 0 && cnt > 0 && cnt >= me->_thr);
                if (!reflow) continue;

                me->_reflowHits++;
                [me log:@"🔥 回流票 %@ %ld 张（0 → %ld）", p[@"seatPlanName"], (long)cnt, (long)cnt];
                [me beep];

                NSDate *last = me->_lastTry[pid];
                if (last && -[last timeIntervalSinceNow] < 2.0) continue;
                me->_lastTry[pid] = [NSDate date];

                if (!me->_autoSwitch.isOn) {
                    [me log:@"⚡ 回流命中（自动下单未开，仅提示）"];
                    me->_submitting = NO;
                    continue;
                }

                me->_submitting = YES;
                [me trySubmit:p attempt:1];
                return;   // 一轮只提交一笔
            }
        });
    }];
}

// 智能连抢：最多 N 次，间隔 2.0~2.8s 随机；3300 转排队、469 冷却
- (void)trySubmit:(NSDictionary *)plan attempt:(NSInteger)n {
    NSInteger pid = 0; (void)pid;
    NSString *skuId = plan[@"seatPlanId"];
    if (!skuId.length) { _submitting = NO; return; }

    if (n > _retryN) {
        [self log:@"本轮 %ld 次均未成功，等下一次回流", (long)_retryN];
        _submitting = NO;
        return;
    }

    [self log:@"⚡ 提交 %ld/%ld %@", (long)n, (long)_retryN, plan[@"seatPlanName"]];
    __weak typeof(self) ws = self;
    [[API shared] createOrder:_showId session:_sessionId sku:skuId
                        price:[plan[@"originalPrice"] doubleValue]
                    audiences:_audienceIds
                   completion:^(NSDictionary *json, NSInteger code, NSString *raw) {
        dispatch_async(dispatch_get_main_queue(), ^{
            ReflowVC *me = ws; if (!me) return;
            NSInteger biz = json ? [json[@"statusCode"] integerValue] : -1;
            NSString *cm = json[@"comments"] ?: @"";

            // 成功
            if (code == 200 && biz == 200) {
                NSArray *ords = json[@"data"][@"orders"];
                NSString *no = ([ords isKindOfClass:[NSArray class]] && ords.count)
                                ? (ords[0][@"orderNumber"] ?: @"") : @"";
                [me log:@"✅ 回流抢到 订单号 %@", no.length ? no : @"(见返回)"];
                [me log:@"请立刻去「我的-订单」付款"];
                [me beep];
                me->_submitting = NO;
                [me stop];
                return;
            }

            // 3300 = 已进排队，绝不能再提交（否则重复占额度）
            if (biz == 3300) {
                [me log:@"⏳ 业务码 3300「%@」→ 已进排队，停止提交", cm];
                [me log:@"请到「我的-订单」查看排队状态"];
                me->_submitting = NO;
                [me stop];
                return;
            }

            // 469 / 429 = 频控，冷却 30s
            if (code == 469 || code == 429) {
                [me log:@"🚫 频控 %ld，冷却 30 秒", (long)code];
                me->_submitting = NO;
                [me stop];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    ReflowVC *m2 = ws; if (!m2) return;
                    [m2 log:@"冷却结束，可重新启动回流监控"];
                });
                return;
            }

            // 其他失败 → 带抖动重试
            if (n >= me->_retryN) {
                [me log:@"✗ 第 %ld 次失败 %ld %@，本轮放弃", (long)n, (long)biz, cm];
                me->_submitting = NO;
                return;
            }
            double gap = 2.0 + arc4random_uniform(800) / 1000.0;   // 2.0~2.8s 抖动
            [me log:@"✗ 第 %ld 次失败 %@（业务码 %ld），%.1fs 后重试",
                 (long)n, cm, (long)biz, gap];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(gap * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                ReflowVC *m2 = ws; if (!m2) return;
                [m2 trySubmit:plan attempt:n + 1];
            });
        });
    }];
}

@end
