//
//  ReflowVC.m —— 回流模式页（只做 UI，监控逻辑在 ReflowEngine 单例里，关闭页面不停止）
//
#import "ReflowVC.h"
#import "ReflowEngine.h"
#import "API.h"
#import "Theme.h"

@interface ReflowVC () {
    UILabel *_summary;
    UILabel *_hint;
    UITextField *_thrField;
    UITextField *_ivField;
    UITextField *_retryField;
    UISwitch *_autoSwitch;
    UIButton *_runBtn;
    UITextView *_log;
    UIView *_logCard;
}
@end

@implementation ReflowVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"今日有票";
    self.view.backgroundColor = [Theme paper];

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

    UILabel *title = [[UILabel alloc] init];
    title.text = @"回流模式";
    title.font = [Theme display];
    title.textColor = [Theme ink];
    [stack addArrangedSubview:title];

    // ---------- 信息卡 ----------
    UIView *taskCard = [[UIView alloc] init];
    [Theme stylePebble:taskCard];
    _summary = [[UILabel alloc] init];
    _summary.translatesAutoresizingMaskIntoConstraints = NO;
    _summary.numberOfLines = 0;
    [taskCard addSubview:_summary];
    [NSLayoutConstraint activateConstraints:@[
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

    UIView *rule = [[UIView alloc] init];
    rule.translatesAutoresizingMaskIntoConstraints = NO;
    rule.backgroundColor = [Theme hairline];
    [paramCard addSubview:rule];

    UILabel *l1 = [self label:@"库存阈值"];
    UILabel *l2 = [self label:@"间隔(ms)"];
    UILabel *l3 = [self label:@"自动下单"];
    UILabel *l4 = [self label:@"连抢次数"];
    _thrField = [self field:@"1" width:56];
    _ivField = [self field:@"300" width:66];
    _retryField = [self field:@"3" width:48];
    _autoSwitch = [[UISwitch alloc] init];
    _autoSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    _autoSwitch.onTintColor = [Theme ink];

    _runBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _runBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [Theme styleCapsuleDark:_runBtn];
    _runBtn.layer.cornerRadius = 22;
    [_runBtn.heightAnchor constraintEqualToConstant:44].active = YES;
    [_runBtn addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];

    for (UIView *v in @[l1, l2, l3, l4, _thrField, _ivField, _retryField, _autoSwitch, _runBtn]) {
        [paramCard addSubview:v];
    }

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
    _hint.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    _hint.textAlignment = NSTextAlignmentRight;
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
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:-16],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-2 * [Theme pageMargin]],
    ]];

    // 底部作者署名（与主页一致）
    UILabel *foot = [[UILabel alloc] init];
    foot.text = @"Author：不愿透露姓名的程同学@2026";
    foot.font = [UIFont systemFontOfSize:11];
    foot.textColor = [Theme tertiary];
    foot.textAlignment = NSTextAlignmentCenter;
    foot.adjustsFontSizeToFitWidth = YES;
    foot.minimumScaleFactor = 0.85;
    [foot.heightAnchor constraintEqualToConstant:30].active = YES;
    [stack addArrangedSubview:foot];

    // 绑定引擎刷新
    __weak typeof(self) ws = self;
    [ReflowEngine shared].onUpdate = ^{
        dispatch_async(dispatch_get_main_queue(), ^{ [ws refreshFromEngine]; });
    };
    [self renderSummary];
    [self refreshFromEngine];

    // 引擎未运行时，把当前参数灌进去
    ReflowEngine *e = [ReflowEngine shared];
    if (!e.running) {
        e.showId = _showId;
        e.sessionId = _sessionId;
        e.audienceIds = _audienceIds;
    }
    _thrField.text = [NSString stringWithFormat:@"%ld", (long)MAX(e.threshold, 1)];
    _ivField.text = [NSString stringWithFormat:@"%ld", (long)MAX(e.intervalMs, 300)];
    _retryField.text = [NSString stringWithFormat:@"%ld", (long)MAX(e.retryN, 1)];
    _autoSwitch.on = e.autoBuy;
}

- (void)dealloc {
    if ([ReflowEngine shared].onUpdate) [ReflowEngine shared].onUpdate = nil;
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

// 四行摘要：场次/观演人/票档红色
- (void)renderSummary {
    NSString *show = _showName ?: @"-";
    NSString *sess = _sessionText ?: (_sessionName ?: @"-");
    NSString *auds = _audienceText ?: @"-";
    NSString *plan = _planText ?: @"-";

    NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];
    void (^add)(NSString *, NSString *, BOOL) = ^(NSString *k, NSString *v, BOOL hot) {
        UIColor *kc = [Theme secondary];
        UIColor *vc = hot ? [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0] : [Theme ink];
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:k
            attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:14],
                         NSForegroundColorAttributeName: kc}]];
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:v
            attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:14
                                              weight:hot ? UIFontWeightBold : UIFontWeightMedium],
                         NSForegroundColorAttributeName: vc}]];
        [as appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
    };
    add(@"演出：", show, NO);
    add(@"已选场次：", sess, YES);
    add(@"已选观演人：", auds, YES);
    add(@"已选票档：", plan, YES);
    if (as.length) [as deleteCharactersInRange:NSMakeRange(as.length - 1, 1)];
    _summary.attributedText = as;
}

#pragma mark - 引擎状态同步
- (void)refreshFromEngine {
    ReflowEngine *e = [ReflowEngine shared];
    BOOL run = e.running;
    [_runBtn setTitle:run ? @"■ 停止回流监控" : @"🔥 启动回流监控" forState:UIControlStateNormal];
    _runBtn.backgroundColor = run ? [Theme runningBlue] : [Theme ink];
    [_runBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _hint.text = run ? [NSString stringWithFormat:@"运行中 %ldms", (long)e.intervalMs] : @"已停止";

    // 日志着色
    NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];
    for (NSString *line in e.logs) {
        BOOL green = ([line containsString:@"已启动"] || [line containsString:@"冷却结束"]);
        BOOL red = ([line containsString:@"已停止"] || [line containsString:@"回流票"]
                    || [line containsString:@"命中"] || [line containsString:@"抢到"]
                    || [line containsString:@"提交"] || [line containsString:@"排队"]
                    || [line containsString:@"频控"] || [line containsString:@"失败"]);
        UIColor *c = green ? [Theme badgeSage]
                    : (red ? [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0]
                           : [UIColor colorWithWhite:0.92 alpha:1]);
        UIFont *f = (green || red)
            ? ([UIFont fontWithName:@"Menlo-Bold" size:10] ?: [UIFont boldSystemFontOfSize:10])
            : [Theme mono];
        [as appendAttributedString:[[NSAttributedString alloc]
            initWithString:[line stringByAppendingString:@"\n"]
                attributes:@{NSForegroundColorAttributeName: c, NSFontAttributeName: f}]];
    }
    _log.attributedText = as;
    if (as.length) [_log scrollRangeToVisible:NSMakeRange(as.length - 1, 1)];
}

#pragma mark - 动作
- (void)close {
    // 不停止引擎：关闭页面后回流监控继续运行
    [ReflowEngine shared].onUpdate = nil;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)toggle {
    ReflowEngine *e = [ReflowEngine shared];
    if (e.running) { [e stop]; [self refreshFromEngine]; return; }

    e.showId = _showId;
    e.sessionId = _sessionId;
    e.audienceIds = _audienceIds;
    e.threshold = MAX([_thrField.text integerValue], 1);
    e.intervalMs = MAX([_ivField.text integerValue], 150);
    e.retryN = MAX([_retryField.text integerValue], 1);
    e.autoBuy = _autoSwitch.isOn;
    [e start];
    [self refreshFromEngine];
}

@end
