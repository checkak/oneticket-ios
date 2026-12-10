//
//  RootVC.m —— Basalt Period 风格重构版（V1.4）
//  保留全部功能：搜索 / 网页登录 / 粘贴 / 导出 token / 场次 / 票档 / 观演人 / 监控 / 定时 / 自动下单 / 日志
//
#import "RootVC.h"
#import "API.h"
#import "LoginWebVC.h"
#import "ScheduleVC.h"
#import "ReflowVC.h"
#import "PasteVC.h"
#import "ReflowEngine.h"
#import "WebBridge.h"
#import "Theme.h"
#import <AudioToolbox/AudioToolbox.h>

@interface RootVC () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate> {
    UIScrollView *_scroll;
    UIStackView *_stack;
    UIView *_slab;             // 玄武岩任务板
    UILabel *_slabHead;        // 演出名
    UILabel *_slabMeta;        // 场次/票档/观演人
    UILabel *_slabStock;       // 可购数量
    UIButton *_slabBtn;        // 启动/停止常规监控
    UIButton *_reflowBtn;      // 启动回流模式

    UITextField *_kw;
    UIButton *_searchBtn;

    UITableView *_table;       // 演出 / 票档 共用
    NSInteger _tableMode;      // 0=演出 1=票档
    UILabel *_listHead;
    UILabel *_listCount;

    UIStackView *_audRow;
    UITextField *_thrField;
    UITextField *_ivField;
    UITextField *_maxAttField;      // 每档尝试次数
    UITextField *_gapField;         // 尝试间隔(ms)
    UISwitch *_autoSwitch;
    UILabel *_schedLabel;

    UIView *_logCard;
    UITextView *_log;

    NSArray *_shows, *_sessions, *_plans, *_audiences;
    NSMutableSet *_pickedAud;
    NSString *_showId, *_showName, *_sessionId, *_sessionName;
    NSInteger _threshold, _intervalMs;
    NSTimer *_timer, *_clockTimer;
    NSDate *_fireDate;
    NSMutableArray *_logs;
    NSMutableDictionary *_lastTry;   // seatPlanId -> 上次提交时间（冷却用）
    NSTimeInterval _lastErrAt;       // 轮询错误日志节流
    UIImageView *_poster;
    NSString *_showPoster;
    NSString *_sessionSaleText;   // 票档右侧红字：开抢时间
    NSString *_sessionShortText;  // 票档行中间的演出时间
    UIButton *_sessionBtn;        // 场次下拉
    UIButton *_refreshBtn;        // 刷新票档
    NSMutableArray<NSString *> *_selectedPlans;   // 已选票档（按点击顺序，最多 3 档）
    NSMutableDictionary *_planRetry;              // seatPlanId -> 已尝试次数
    NSInteger _planCursor;                        // 本轮试到第几档
    NSMutableDictionary *_planAttempt;            // pid -> 本轮已试次数
    NSInteger _maxAttempt;                        // 每档尝试次数
    double _attemptGap;                           // 尝试间隔基准（秒）
    BOOL _baselineReady;                          // 首轮只建基线
    UILabel *_selCountLabel;                      // 卡头"已选 N 档"
    NSMutableDictionary *_lastStock;   // seatPlanId -> 上次可购数（回流检测）
    NSLayoutConstraint *_headLeadNarrow, *_headTrailNarrow, *_metaLeadNarrow, *_metaTrailNarrow;
    NSLayoutConstraint *_headLeadWide, *_headTrailWide, *_metaLeadWide, *_metaTrailWide;
    BOOL _submitting;                // 是否有提交在飞行中
    double _sessionBeginMs;          // 当前场次演出开始时间（毫秒），用于校验开售时间
    NSString *_sessionStatus;        // showDetailStatus：PENDING/PRE_SALE/LACK_OF_TICKET
    double _saleTimeMs;              // 下一次开售时间戳（毫秒），0 表示无
}
@end

@implementation RootVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"壹票达";
    self.view.backgroundColor = [Theme paper];
    _shows = @[]; _sessions = @[]; _plans = @[]; _audiences = @[];
    _pickedAud = [NSMutableSet set]; _logs = [NSMutableArray array];
    _lastTry = [NSMutableDictionary dictionary];
    _lastStock = [NSMutableDictionary dictionary];
    _selectedPlans = [NSMutableArray array];
    _planRetry = [NSMutableDictionary dictionary];
    _planAttempt = [NSMutableDictionary dictionary];
    _maxAttempt = 2;          // 每档 2 次
    _attemptGap = 0.6;        // 基准 0.6s，实际 ±200ms 抖动
    _threshold = 1; _intervalMs = 1000; _tableMode = 0;

    [[WebBridge shared] attachTo:self.view];
    [ReflowEngine shared].sink = self;   // 回流引擎日志汇入主页日志

    // H5 自动探测网关版本：探测到新版本时提示一次并自动生效
    __weak typeof(self) wsV = self;
    [WebBridge shared].onVersionDetected = ^(NSString *newVer, NSString *oldVer) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = wsV; if (!me) return;
            if ([newVer isEqualToString:oldVer]) {
                [me log:@"网关没有发生变化，继续使用 %@", newVer];
            } else {
                [me log:@"探测到网关新版本 %@，已切换，老网关 %@", newVer, oldVer];
            }
        });
    };
    [WebBridge shared].onVersionProbeFailed = ^(NSString *curVer) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = wsV; if (!me) return;
            [me log:@"网关版本探测失败（H5 未产生请求），继续使用 %@", curVer];
        });
    };

    _scroll = [[UIScrollView alloc] init];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];

    _stack = [[UIStackView alloc] init];
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = [Theme cardGap];
    [_scroll addSubview:_stack];

    [self buildTop];
    [self buildSlab];
    [self buildActionRow];    // 双按钮：监控抢票 / 回流模式
    [self buildLogCard];      // 日志紧跟「当前任务」深色板
    [self buildSearchCard];
    [self buildListCard];
    [self buildAudienceCard];
    [self buildParamCard];
    [self buildFooter];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],

        [_stack.topAnchor constraintEqualToAnchor:_scroll.topAnchor constant:4],
        [_stack.leadingAnchor constraintEqualToAnchor:_scroll.leadingAnchor constant:[Theme pageMargin]],
        [_stack.trailingAnchor constraintEqualToAnchor:_scroll.trailingAnchor constant:-[Theme pageMargin]],
        [_stack.bottomAnchor constraintEqualToAnchor:_scroll.bottomAnchor constant:-24],
        [_stack.widthAnchor constraintEqualToAnchor:_scroll.widthAnchor constant:-2 * [Theme pageMargin]],
    ]];

    NSString *appVer = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?";
    [self log:@"今日票来🎫 当前版本 V%@", appVer];
    [self log:@"Author：不愿透露姓名的程同学@2026"];
    NSString *cv = [API currentVer];
    NSString *rawv = [API cachedVerRaw];
    if ([rawv isEqualToString:cv] || [rawv isEqualToString:@"(空)"]) {
        [self log:@"网关 ver=%@  UA=Chrome（模拟网页端）", cv];
    } else {
        [self log:@"网关 ver=%@（缓存 %@ 已拒绝）", cv, rawv];
    }

    // Token 状态延后到拿到账号昵称后再打
    if ([API shared].token.length) {
        __weak typeof(self) ws0 = self;
        [[API shared] profile:^(NSString *nick, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                RootVC *me = ws0; if (!me) return;
                if (nick.length) [me log:@"Token 有效，可以抢票（%@）", nick];
                else [me log:@"Token 有效，可以抢票"];
            });
        }];
    } else {
        [self log:@"Token 失效，请重新登录"];
    }
    [self refreshSlab];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    BOOL run = [ReflowEngine shared].running;
    [_reflowBtn setTitle:(run ? @"回流运行中" : @"启动回流模式") forState:UIControlStateNormal];
    _reflowBtn.backgroundColor = run ? [Theme runningBlue] : [Theme ink];
    [_reflowBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (UIView *v in @[_slab ?: [UIView new], _logCard ?: [UIView new]]) {
        for (CALayer *l in v.layer.sublayers) {
            if ([l.name isEqualToString:@"basalt"]) {
                l.frame = v.bounds;
            }
        }
    }
    [CATransaction commit];
}

#pragma mark - 顶部
- (void)buildTop {
    UIView *top = [[UIView alloc] init];
    [top.heightAnchor constraintEqualToConstant:52].active = YES;

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"今日票来🎫";
    title.font = [Theme display];
    title.textColor = [Theme ink];
    [top addSubview:title];

    UIButton *loginBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    loginBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [loginBtn setTitle:@"登录" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:loginBtn];              // 与其他主操作统一：黑底白字
    loginBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    loginBtn.contentEdgeInsets = UIEdgeInsetsMake(8, 18, 8, 18);
    loginBtn.layer.cornerRadius = 17;                 // 高度 34 → 真胶囊
    [loginBtn.heightAnchor constraintEqualToConstant:34].active = YES;
    [loginBtn addTarget:self action:@selector(askLogin) forControlEvents:UIControlEventTouchUpInside];
    [top addSubview:loginBtn];

    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:top.leadingAnchor constant:4],
        [title.topAnchor constraintEqualToAnchor:top.topAnchor constant:2],
        [loginBtn.trailingAnchor constraintEqualToAnchor:top.trailingAnchor constant:-4],
        [loginBtn.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
    ]];
    [_stack addArrangedSubview:top];
}

#pragma mark - 玄武岩任务板
- (void)buildSlab {
    _slab = [[UIView alloc] init];
    _slab.translatesAutoresizingMaskIntoConstraints = NO;
    [Theme addBasaltGradient:_slab];
    [_stack addArrangedSubview:_slab];

    UILabel *eyebrow = [[UILabel alloc] init];
    eyebrow.translatesAutoresizingMaskIntoConstraints = NO;
    eyebrow.text = @"当前任务";
    eyebrow.font = [UIFont systemFontOfSize:15 weight:UIFontWeightHeavy];
    eyebrow.textColor = [UIColor colorWithWhite:1 alpha:0.72];
    [_slab addSubview:eyebrow];

    // 海报（搜索结果里的演出封面）
    _poster = [[UIImageView alloc] init];
    _poster.translatesAutoresizingMaskIntoConstraints = NO;
    _poster.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _poster.contentMode = UIViewContentModeScaleAspectFill;
    _poster.clipsToBounds = YES;
    _poster.layer.cornerRadius = 14;
    _poster.layer.cornerCurve = kCACornerCurveContinuous;
    _poster.hidden = YES;
    [_slab addSubview:_poster];

    _slabHead = [[UILabel alloc] init];
    _slabHead.translatesAutoresizingMaskIntoConstraints = NO;
    _slabHead.text = @"还没有选演出。";
    _slabHead.font = [UIFont systemFontOfSize:19 weight:UIFontWeightBold];   // 折中号：既醒目又能放下长标题
    _slabHead.textColor = [UIColor whiteColor];
    _slabHead.numberOfLines = 3;
    _slabHead.lineBreakMode = NSLineBreakByTruncatingTail;
    _slabHead.textAlignment = NSTextAlignmentCenter;
    [_slab addSubview:_slabHead];

    _slabMeta = [[UILabel alloc] init];
    _slabMeta.translatesAutoresizingMaskIntoConstraints = NO;
    _slabMeta.text = @"搜索一场演出开始";
    _slabMeta.font = [Theme meta];
    _slabMeta.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    _slabMeta.numberOfLines = 2;
    _slabMeta.textAlignment = NSTextAlignmentCenter;
    [_slab addSubview:_slabMeta];

    _slabStock = [[UILabel alloc] init];
    _slabStock.translatesAutoresizingMaskIntoConstraints = NO;
    _slabStock.text = @"";
    _slabStock.font = [Theme itemTitle];
    _slabStock.textColor = [UIColor whiteColor];
    _slabStock.textAlignment = NSTextAlignmentCenter;
    [_slab addSubview:_slabStock];


    // 无海报时：文字占满宽度、居中
    _headLeadNarrow = [_slabHead.leadingAnchor constraintEqualToAnchor:_slab.leadingAnchor constant:20];
    _headTrailNarrow = [_slabHead.trailingAnchor constraintEqualToAnchor:_slab.trailingAnchor constant:-20];
    _metaLeadNarrow = [_slabMeta.leadingAnchor constraintEqualToAnchor:_slab.leadingAnchor constant:20];
    _metaTrailNarrow = [_slabMeta.trailingAnchor constraintEqualToAnchor:_slab.trailingAnchor constant:-20];

    // 有海报时：海报在左，文字在右
    _headLeadWide = [_slabHead.leadingAnchor constraintEqualToAnchor:_poster.trailingAnchor constant:14];
    _headTrailWide = [_slabHead.trailingAnchor constraintEqualToAnchor:_slab.trailingAnchor constant:-18];
    _metaLeadWide = [_slabMeta.leadingAnchor constraintEqualToAnchor:_poster.trailingAnchor constant:14];
    _metaTrailWide = [_slabMeta.trailingAnchor constraintEqualToAnchor:_slab.trailingAnchor constant:-18];

    [NSLayoutConstraint activateConstraints:@[
        [eyebrow.topAnchor constraintEqualToAnchor:_slab.topAnchor constant:16],
        [eyebrow.leadingAnchor constraintEqualToAnchor:_slab.leadingAnchor constant:18],

        [_poster.leadingAnchor constraintEqualToAnchor:_slab.leadingAnchor constant:18],
        [_poster.topAnchor constraintEqualToAnchor:eyebrow.bottomAnchor constant:12],
        [_poster.widthAnchor constraintEqualToConstant:88],
        [_poster.heightAnchor constraintEqualToConstant:88],

        [_slabHead.topAnchor constraintEqualToAnchor:eyebrow.bottomAnchor constant:12],
        _headLeadNarrow, _headTrailNarrow,

        [_slabMeta.topAnchor constraintEqualToAnchor:_slabHead.bottomAnchor constant:8],
        _metaLeadNarrow, _metaTrailNarrow,

        [_slabStock.topAnchor constraintEqualToAnchor:_slabMeta.bottomAnchor constant:6],
        [_slabStock.leadingAnchor constraintEqualToAnchor:_poster.trailingAnchor constant:14],
        [_slabStock.trailingAnchor constraintEqualToAnchor:_slab.trailingAnchor constant:-18],

        [_slabStock.bottomAnchor constraintEqualToAnchor:_slab.bottomAnchor constant:-20],
    ]];

    // 海报高度不足时不会把卡片拉变形
    [_poster.bottomAnchor constraintLessThanOrEqualToAnchor:_slab.bottomAnchor constant:-16].active = YES;
}

#pragma mark - 任务摘要（城市 艺人 时间 观演人 票档 价格×N）
- (NSString *)cityFromShowName:(NSString *)name {
    NSRange a = [name rangeOfString:@"【"];
    NSRange b = [name rangeOfString:@"】"];
    if (a.location != NSNotFound && b.location != NSNotFound && b.location > a.location + 1) {
        return [name substringWithRange:NSMakeRange(a.location + 1, b.location - a.location - 1)];
    }
    return @"";
}

- (NSString *)artistFromShowName:(NSString *)name {
    NSRange b = [name rangeOfString:@"】"];
    if (b.location == NSNotFound) return @"";
    NSString *rest = [name substringFromIndex:NSMaxRange(b)];
    // 截到第一个引号/书名号/逗号
    NSCharacterSet *stop = [NSCharacterSet characterSetWithCharactersInString:@"“”\"《（(，,·"];
    NSRange cut = [rest rangeOfCharacterFromSet:stop];
    if (cut.location != NSNotFound) rest = [rest substringToIndex:cut.location];
    // 去掉开头的年份/横线/数字（如「2026-2027」「2026」）
    NSMutableString *out = [NSMutableString string];
    BOOL head = YES;
    for (NSUInteger i = 0; i < rest.length; i++) {
        unichar c = [rest characterAtIndex:i];
        if (head && ([[NSCharacterSet decimalDigitCharacterSet] characterIsMember:c]
                     || c == '-' || c == 0x2014 || c == ' ')) continue;
        head = NO;
        [out appendFormat:@"%C", c];
    }
    // 艺人段太长说明不是艺人名（是演出名），取前 10 字后加省略
    if (out.length > 12) {
        return [NSString stringWithFormat:@"%@…", [out substringToIndex:10]];
    }
    return out;
}

- (NSString *)pickedAudienceNames {
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *a in _audiences) {
        NSString *aid = a[@"id"];
        if (aid && [_pickedAud containsObject:aid]) {
            [names addObject:a[@"name"] ?: @""];
        }
    }
    return [names componentsJoinedByString:@" "];
}

// 返回 {head, price}：head 是黑色部分，price 是红色部分
- (NSDictionary *)taskSummary {
    NSString *city = [self cityFromShowName:_showName ?: @""];
    NSString *artist = [self artistFromShowName:_showName ?: @""];
    NSString *auds = [self pickedAudienceNames];

    NSDictionary *plan = nil;
    for (NSDictionary *p in _plans) {
        NSString *firstPid = _selectedPlans.firstObject;
        if (firstPid.length && [p[@"seatPlanId"] isEqualToString:firstPid]) { plan = p; break; }
    }
    if (!plan && _plans.count) plan = _plans.firstObject;

    NSString *planName = plan[@"seatPlanName"] ?: @"";
    double price = [plan[@"originalPrice"] doubleValue];
    NSInteger qty = MAX((NSInteger)_pickedAud.count, 1);

    NSMutableArray *parts = [NSMutableArray array];
    if (city.length) [parts addObject:city];
    if (artist.length) [parts addObject:artist];
    if (_sessionName.length) [parts addObject:_sessionName];
    if (auds.length) [parts addObject:auds];

    NSString *head = [parts componentsJoinedByString:@" "];
    if (planName.length) head = [head stringByAppendingFormat:@" %@", planName];

    NSString *priceTail = price > 0
        ? [NSString stringWithFormat:@"%.0f×%ld", price, (long)qty]
        : [NSString stringWithFormat:@"×%ld", (long)qty];
    return @{@"head": head, @"price": priceTail};
}

- (void)logTaskSummary {
    NSDictionary *s = [self taskSummary];
    [self logTail:s[@"head"] red:s[@"price"]];
}

// 日志：前缀常规白，尾部红色加粗
- (void)logTail:(NSString *)head red:(NSString *)red {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss.SSS";
    NSString *ts = [NSString stringWithFormat:@"[%@] ", [f stringFromDate:[NSDate date]]];
    NSString *line = [NSString stringWithFormat:@"%@%@%@", ts, head, red];
    [_logs addObject:line];
    if (_logs.count > 200) [_logs removeObjectAtIndex:0];

    NSMutableAttributedString *as =
        [[NSMutableAttributedString alloc] initWithAttributedString:
            (_log.attributedText ?: [[NSAttributedString alloc] initWithString:@""])];
    [as appendAttributedString:[[NSAttributedString alloc]
        initWithString:line attributes:@{NSForegroundColorAttributeName: [Theme badgeMist],
                                         NSFontAttributeName: [Theme mono]}]];
    NSRange rr = [line rangeOfString:red options:NSBackwardsSearch];
    if (rr.location != NSNotFound) {
        [as addAttributes:@{NSForegroundColorAttributeName:
                                [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0],
                            NSFontAttributeName: ([UIFont fontWithName:@"Menlo-Bold" size:11]
                                                  ?: [UIFont boldSystemFontOfSize:11])}
                    range:rr];
    }
    [as appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"]];
    _log.attributedText = as;
    if (as.length) [_log scrollRangeToVisible:NSMakeRange(as.length - 1, 1)];
}

#pragma mark - 双按钮行（常规监控 / 回流模式）
- (void)buildActionRow {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 12;                       // 两个按钮之间留出间距
    row.distribution = UIStackViewDistributionFillEqually;

    _slabBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_slabBtn setTitle:@"启动监控抢票" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:_slabBtn];
    _slabBtn.layer.cornerRadius = 24;       // 高度 48 → 真胶囊
    [_slabBtn.heightAnchor constraintEqualToConstant:48].active = YES;
    [_slabBtn addTarget:self action:@selector(toggleMonitor) forControlEvents:UIControlEventTouchUpInside];

    _reflowBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_reflowBtn setTitle:@"启动回流模式" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:_reflowBtn];
    _reflowBtn.layer.cornerRadius = 24;
    [_reflowBtn.heightAnchor constraintEqualToConstant:48].active = YES;
    [_reflowBtn addTarget:self action:@selector(openReflow) forControlEvents:UIControlEventTouchUpInside];

    [row addArrangedSubview:_slabBtn];
    [row addArrangedSubview:_reflowBtn];
    [_stack addArrangedSubview:row];
}

#pragma mark - 搜索卡
- (void)buildSearchCard {
    UIView *card = [[UIView alloc] init];
    [Theme stylePebble:card];
    [_stack addArrangedSubview:card];

    UIView *fieldBox = [[UIView alloc] init];
    fieldBox.translatesAutoresizingMaskIntoConstraints = NO;
    fieldBox.backgroundColor = [Theme chip];
    fieldBox.layer.cornerRadius = 20;
    fieldBox.layer.cornerCurve = kCACornerCurveContinuous;
    [card addSubview:fieldBox];

    _kw = [[UITextField alloc] init];
    _kw.translatesAutoresizingMaskIntoConstraints = NO;
    _kw.placeholder = @"搜索演出 / 艺人";
    _kw.text = @"";
    _kw.font = [Theme body];
    _kw.textColor = [Theme ink];
    _kw.delegate = self;
    _kw.returnKeyType = UIReturnKeySearch;
    [fieldBox addSubview:_kw];

    _searchBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _searchBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_searchBtn setTitle:@"搜索" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:_searchBtn];
    _searchBtn.layer.cornerRadius = 20;
    [_searchBtn addTarget:self action:@selector(doSearch) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:_searchBtn];

    [NSLayoutConstraint activateConstraints:@[
        [fieldBox.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [fieldBox.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [fieldBox.heightAnchor constraintEqualToConstant:40],
        [fieldBox.trailingAnchor constraintEqualToAnchor:_searchBtn.leadingAnchor constant:-8],

        [_kw.leadingAnchor constraintEqualToAnchor:fieldBox.leadingAnchor constant:16],
        [_kw.trailingAnchor constraintEqualToAnchor:fieldBox.trailingAnchor constant:-12],
        [_kw.centerYAnchor constraintEqualToAnchor:fieldBox.centerYAnchor],

        [_searchBtn.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [_searchBtn.centerYAnchor constraintEqualToAnchor:fieldBox.centerYAnchor],
        [_searchBtn.widthAnchor constraintEqualToConstant:76],
        [_searchBtn.heightAnchor constraintEqualToConstant:40],

        [_searchBtn.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
    ]];
}

#pragma mark - 列表卡
- (void)buildListCard {
    UIView *card = [[UIView alloc] init];
    [Theme stylePebble:card];
    [_stack addArrangedSubview:card];

    _listHead = [[UILabel alloc] init];
    _listHead.translatesAutoresizingMaskIntoConstraints = NO;
    _listHead.text = @"演出";
    _listHead.font = [Theme sectionHead];
    _listHead.textColor = [Theme ink];
    [card addSubview:_listHead];

    _listCount = [[UILabel alloc] init];
    _listCount.translatesAutoresizingMaskIntoConstraints = NO;
    _listCount.text = @"0";
    _listCount.font = [Theme meta];
    _listCount.textColor = [Theme tertiary];
    _listCount.textAlignment = NSTextAlignmentRight;
    [card addSubview:_listCount];

    // 场次下拉（仅票档模式显示）
    _sessionBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _sessionBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_sessionBtn setTitle:@"选择场次 ▾" forState:UIControlStateNormal];
    _sessionBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    _sessionBtn.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [_sessionBtn setTitleColor:[Theme text] forState:UIControlStateNormal];
    _sessionBtn.backgroundColor = [Theme chip];
    _sessionBtn.layer.cornerRadius = 15;
    _sessionBtn.layer.cornerCurve = kCACornerCurveContinuous;
    _sessionBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
    _sessionBtn.hidden = YES;
    [_sessionBtn addTarget:self action:@selector(pickSession) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:_sessionBtn];

    _selCountLabel = [[UILabel alloc] init];
    _selCountLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _selCountLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    _selCountLabel.textColor = [Theme secondary];
    _selCountLabel.textAlignment = NSTextAlignmentRight;
    _selCountLabel.text = @"点击选票档";
    _selCountLabel.userInteractionEnabled = YES;
    [_selCountLabel addGestureRecognizer:[[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(clearPlanSelection)]];
    [card addSubview:_selCountLabel];

    _refreshBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _refreshBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_refreshBtn setTitle:@"刷新" forState:UIControlStateNormal];
    _refreshBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    [_refreshBtn setTitleColor:[Theme text] forState:UIControlStateNormal];
    _refreshBtn.backgroundColor = [Theme chip];
    _refreshBtn.layer.cornerRadius = 15;
    _refreshBtn.layer.cornerCurve = kCACornerCurveContinuous;
    _refreshBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
    _refreshBtn.hidden = YES;
    [_refreshBtn addTarget:self action:@selector(refreshPlans) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:_refreshBtn];

    UIView *rule = [[UIView alloc] init];
    rule.translatesAutoresizingMaskIntoConstraints = NO;
    rule.backgroundColor = [Theme hairline];
    [card addSubview:rule];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.translatesAutoresizingMaskIntoConstraints = NO;
    _table.dataSource = self;
    _table.delegate = self;
    _table.rowHeight = 62;
    _table.backgroundColor = [UIColor clearColor];
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    [card addSubview:_table];

    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
        initWithTarget:self action:@selector(onLongPressPlans:)];
    lp.minimumPressDuration = 0.45;
    [_table addGestureRecognizer:lp];

    // 场次下拉空间不足时可压缩，优先保证刷新按钮完整
    [_sessionBtn setContentCompressionResistancePriority:UILayoutPriorityDefaultLow
                                                 forAxis:UILayoutConstraintAxisHorizontal];

    [NSLayoutConstraint activateConstraints:@[
        [_listHead.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [_listHead.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [_listCount.centerYAnchor constraintEqualToAnchor:_listHead.centerYAnchor],
        [_listCount.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [_listCount.widthAnchor constraintEqualToConstant:26],

        [_sessionBtn.centerYAnchor constraintEqualToAnchor:_listHead.centerYAnchor],
        [_sessionBtn.trailingAnchor constraintEqualToAnchor:_listCount.leadingAnchor constant:-30],

        [_refreshBtn.centerYAnchor constraintEqualToAnchor:_listHead.centerYAnchor],
        [_refreshBtn.trailingAnchor constraintEqualToAnchor:_listCount.leadingAnchor constant:-8],
        [_refreshBtn.heightAnchor constraintEqualToConstant:30],

        [_selCountLabel.centerYAnchor constraintEqualToAnchor:_listHead.centerYAnchor],
        [_selCountLabel.trailingAnchor constraintEqualToAnchor:_refreshBtn.leadingAnchor constant:-8],
        [_selCountLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:_listHead.trailingAnchor constant:6],

        [_sessionBtn.leadingAnchor constraintGreaterThanOrEqualToAnchor:_listHead.trailingAnchor constant:8],
        [_sessionBtn.heightAnchor constraintEqualToConstant:30],

        [rule.topAnchor constraintEqualToAnchor:_listHead.bottomAnchor constant:10],
        [rule.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [rule.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [rule.heightAnchor constraintEqualToConstant:1],

        [_table.topAnchor constraintEqualToAnchor:rule.bottomAnchor constant:4],
        [_table.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:8],
        [_table.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8],
        [_table.heightAnchor constraintEqualToConstant:200],
        [_table.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
    ]];
}

#pragma mark - 观演人卡
- (void)buildAudienceCard {
    UIView *card = [[UIView alloc] init];
    [Theme stylePebble:card];
    [_stack addArrangedSubview:card];

    UILabel *head = [[UILabel alloc] init];
    head.translatesAutoresizingMaskIntoConstraints = NO;
    head.text = @"观演人";
    head.font = [Theme sectionHead];
    head.textColor = [Theme ink];
    [card addSubview:head];

    UIButton *reload = [UIButton buttonWithType:UIButtonTypeSystem];
    reload.translatesAutoresizingMaskIntoConstraints = NO;
    [reload setTitle:@"重新拉取" forState:UIControlStateNormal];
    [Theme styleCapsuleOutline:reload];
    [reload addTarget:self action:@selector(reloadAudiences) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:reload];

    _audRow = [[UIStackView alloc] init];
    _audRow.translatesAutoresizingMaskIntoConstraints = NO;
    _audRow.axis = UILayoutConstraintAxisVertical;   // 纵向排列
    _audRow.spacing = 8;
    _audRow.alignment = UIStackViewAlignmentFill;
    [card addSubview:_audRow];

    [NSLayoutConstraint activateConstraints:@[
        [head.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [head.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],

        [reload.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [reload.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],

        [_audRow.topAnchor constraintEqualToAnchor:head.bottomAnchor constant:12],
        [_audRow.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [_audRow.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [_audRow.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
    ]];
}

#pragma mark - 参数卡
- (void)buildParamCard {
    UIView *card = [[UIView alloc] init];
    [Theme stylePebble:card];
    [_stack addArrangedSubview:card];

    UILabel *head = [[UILabel alloc] init];
    head.translatesAutoresizingMaskIntoConstraints = NO;
    head.text = @"监控参数";
    head.font = [Theme sectionHead];
    head.textColor = [Theme ink];
    [card addSubview:head];

    UIView *rule = [[UIView alloc] init];
    rule.translatesAutoresizingMaskIntoConstraints = NO;
    rule.backgroundColor = [Theme hairline];
    [card addSubview:rule];

    UILabel *l1 = [self metaLabel:@"库存阈值"];
    UILabel *l2 = [self metaLabel:@"轮询间隔"];
    UILabel *l3 = [self metaLabel:@"自动下单"];
    UILabel *l5 = [self metaLabel:@"每档次数"];
    UILabel *l6 = [self metaLabel:@"尝试间隔"];

    _thrField = [self smallField:@"1" width:56];
    _ivField = [self smallField:@"1000" width:72];
    _maxAttField = [self smallField:@"2" width:44];
    _gapField = [self smallField:@"600" width:58];
    _autoSwitch = [[UISwitch alloc] init];
    _autoSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    _autoSwitch.onTintColor = [Theme ink];

    UIButton *schedBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    schedBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [schedBtn setTitle:@"设定定时" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:schedBtn];
    schedBtn.layer.cornerRadius = 22;                 // 高度 44 → 真胶囊
    [schedBtn.heightAnchor constraintEqualToConstant:44].active = YES;
    [schedBtn addTarget:self action:@selector(askSchedule) forControlEvents:UIControlEventTouchUpInside];

    UILabel *schedLabel = [self metaLabel:@"当前未设置抢票时间哦~"];
    schedLabel.textAlignment = NSTextAlignmentLeft;
    schedLabel.numberOfLines = 1;

    for (UIView *v in @[l1, _thrField, l2, _ivField, l3, _autoSwitch,
                        l5, _maxAttField, l6, _gapField, schedBtn, schedLabel]) {
        [card addSubview:v];
    }
    _schedLabel = schedLabel;

    [NSLayoutConstraint activateConstraints:@[
        [head.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [head.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],

        [rule.topAnchor constraintEqualToAnchor:head.bottomAnchor constant:10],
        [rule.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [rule.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [rule.heightAnchor constraintEqualToConstant:1],

        // 第一行：自动下单
        [l3.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [l3.topAnchor constraintEqualToAnchor:rule.bottomAnchor constant:16],
        [_autoSwitch.centerYAnchor constraintEqualToAnchor:l3.centerYAnchor],
        [_autoSwitch.leadingAnchor constraintEqualToAnchor:l3.trailingAnchor constant:10],

        // 第二行：库存阈值 + 间隔（与上一行拉开 20pt）
        [l1.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [l1.topAnchor constraintEqualToAnchor:l3.bottomAnchor constant:34],
        [_thrField.centerYAnchor constraintEqualToAnchor:l1.centerYAnchor],
        [_thrField.leadingAnchor constraintEqualToAnchor:l1.trailingAnchor constant:8],

        [l2.leadingAnchor constraintEqualToAnchor:_thrField.trailingAnchor constant:16],
        [l2.centerYAnchor constraintEqualToAnchor:l1.centerYAnchor],
        [_ivField.centerYAnchor constraintEqualToAnchor:l1.centerYAnchor],
        [_ivField.leadingAnchor constraintEqualToAnchor:l2.trailingAnchor constant:8],

        // 第三行：每档次数 / 尝试间隔
        [l5.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [l5.topAnchor constraintEqualToAnchor:l1.bottomAnchor constant:18],
        [_maxAttField.centerYAnchor constraintEqualToAnchor:l5.centerYAnchor],
        [_maxAttField.leadingAnchor constraintEqualToAnchor:l5.trailingAnchor constant:8],

        [l6.leadingAnchor constraintEqualToAnchor:_maxAttField.trailingAnchor constant:14],
        [l6.centerYAnchor constraintEqualToAnchor:l5.centerYAnchor],
        [_gapField.centerYAnchor constraintEqualToAnchor:l5.centerYAnchor],
        [_gapField.leadingAnchor constraintEqualToAnchor:l6.trailingAnchor constant:8],

        // 设定定时（与上一行拉开 26pt）
        [schedBtn.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [schedBtn.topAnchor constraintEqualToAnchor:l5.bottomAnchor constant:26],

        // 定时状态：与「设定定时」同一行，右侧留 20pt 间距
        [schedLabel.centerYAnchor constraintEqualToAnchor:schedBtn.centerYAnchor],
        [schedLabel.leadingAnchor constraintEqualToAnchor:schedBtn.trailingAnchor constant:20],
        [schedLabel.trailingAnchor constraintLessThanOrEqualToAnchor:card.trailingAnchor constant:-18],
        [schedBtn.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-20],
    ]];
}

- (UILabel *)metaLabel:(NSString *)t {
    UILabel *l = [[UILabel alloc] init];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.text = t;
    l.font = [Theme body];
    l.textColor = [Theme text];
    return l;
}

- (UITextField *)smallField:(NSString *)v width:(CGFloat)w {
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

#pragma mark - 日志卡
- (void)buildLogCard {
    _logCard = [[UIView alloc] init];
    _logCard.translatesAutoresizingMaskIntoConstraints = NO;
    [Theme addBasaltGradient:_logCard];
    [_stack addArrangedSubview:_logCard];

    UILabel *head = [[UILabel alloc] init];
    head.translatesAutoresizingMaskIntoConstraints = NO;
    head.text = @"实时日志";
    head.font = [Theme meta];
    head.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    [_logCard addSubview:head];

    UIButton *clear = [UIButton buttonWithType:UIButtonTypeSystem];
    clear.translatesAutoresizingMaskIntoConstraints = NO;
    [clear setTitle:@"清空" forState:UIControlStateNormal];
    [clear setTitleColor:[UIColor colorWithWhite:1 alpha:0.8] forState:UIControlStateNormal];
    clear.titleLabel.font = [Theme meta];
    [clear addTarget:self action:@selector(clearLog) forControlEvents:UIControlEventTouchUpInside];
    [_logCard addSubview:clear];

    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    copy.translatesAutoresizingMaskIntoConstraints = NO;
    [copy setTitle:@"复制" forState:UIControlStateNormal];
    [copy setTitleColor:[UIColor colorWithWhite:1 alpha:0.8] forState:UIControlStateNormal];
    copy.titleLabel.font = [Theme meta];
    [copy addTarget:self action:@selector(copyLog) forControlEvents:UIControlEventTouchUpInside];
    [_logCard addSubview:copy];

    _log = [[UITextView alloc] init];
    _log.translatesAutoresizingMaskIntoConstraints = NO;
    _log.editable = NO;
    _log.backgroundColor = [UIColor clearColor];
    _log.font = [Theme mono];
    _log.textColor = [UIColor colorWithWhite:0.92 alpha:1];
    [_logCard addSubview:_log];

    [NSLayoutConstraint activateConstraints:@[
        [head.topAnchor constraintEqualToAnchor:_logCard.topAnchor constant:16],
        [head.leadingAnchor constraintEqualToAnchor:_logCard.leadingAnchor constant:18],
        [copy.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [copy.trailingAnchor constraintEqualToAnchor:_logCard.trailingAnchor constant:-64],
        [clear.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [clear.trailingAnchor constraintEqualToAnchor:_logCard.trailingAnchor constant:-18],

        [_log.topAnchor constraintEqualToAnchor:head.bottomAnchor constant:8],
        [_log.leadingAnchor constraintEqualToAnchor:_logCard.leadingAnchor constant:14],
        [_log.trailingAnchor constraintEqualToAnchor:_logCard.trailingAnchor constant:-14],
        [_log.heightAnchor constraintEqualToConstant:170],
        [_log.bottomAnchor constraintEqualToAnchor:_logCard.bottomAnchor constant:-14],
    ]];
}

- (void)copyLog {
    [UIPasteboard generalPasteboard].string = [_logs componentsJoinedByString:@"\n"];

}

#pragma mark - 页脚
- (void)buildFooter {
    UILabel *foot = [[UILabel alloc] init];
    foot.text = @"Author：不愿透露姓名的程同学@2026";
    foot.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    foot.textColor = [Theme tertiary];
    foot.textAlignment = NSTextAlignmentCenter;
    foot.numberOfLines = 1;
    foot.adjustsFontSizeToFitWidth = YES;
    foot.minimumScaleFactor = 0.85;
    [foot.heightAnchor constraintEqualToConstant:34].active = YES;
    [_stack addArrangedSubview:foot];
}

#pragma mark - 列表数据源
- (void)tableView:(UITableView *)tv willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)ip {
    // 票档列表最后一行不画分隔线
    UIView *sep = [cell.contentView viewWithTag:1004];
    if (sep) {
        NSInteger total = (_tableMode == 0) ? _shows.count : _plans.count;
        sep.hidden = (ip.row == total - 1);
    }
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return _tableMode == 0 ? _shows.count : _plans.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"c";
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                              reuseIdentifier:cid];
    cell.backgroundColor = [UIColor clearColor];
    cell.contentView.backgroundColor = [UIColor clearColor];
    cell.textLabel.font = [Theme itemTitle];
    cell.textLabel.textColor = [Theme ink];
    cell.detailTextLabel.font = [Theme meta];
    cell.detailTextLabel.textColor = [Theme secondary];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    if (_tableMode == 0) {
        NSDictionary *d = _shows[ip.row];
        cell.textLabel.attributedText = nil;
        cell.textLabel.text = d[@"showName"];
        UILabel *mHide = [cell.contentView viewWithTag:1002];
        UILabel *sHide = [cell.contentView viewWithTag:1003];
        mHide.hidden = YES;
        sHide.hidden = YES;
        UIView *sepHide = [cell.contentView viewWithTag:1004];
        if (sepHide) sepHide.hidden = YES;
        self->_refreshBtn.hidden = YES;
        self->_selCountLabel.hidden = YES;
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];
        UIView *hideBar = [cell.contentView viewWithTag:1001];
        if (hideBar) hideBar.hidden = YES;
        self->_sessionBtn.hidden = YES;
        id vo = d[@"minOriginalPriceVO"];
        NSString *price = [vo isKindOfClass:[NSDictionary class]] ? vo[@"yuanNum"] : @"";
        NSString *st = d[@"showStatus"] ?: @"";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@   ¥%@起   %@", st, price, d[@"showDate"] ?: @""];
        UILabel *hideTag = [cell.contentView viewWithTag:999];
        if (hideTag) hideTag.hidden = YES;
    } else {
        NSDictionary *d = _plans[ip.row];
        // 三段：票档名 · 演出时间 · 限购(含余票提示)
        NSString *nameStr = [NSString stringWithFormat:@"%@", d[@"seatPlanName"] ?: @""];
        NSString *timeStr = _sessionShortText.length ? _sessionShortText : @"";

        NSInteger limitN = [d[@"limitation"] integerValue];
        NSInteger canBuyN = [d[@"canBuyCount"] integerValue];
        NSString *limitStr;
        NSString *warnStr = nil;
        if (limitN <= 0) {
            limitStr = [NSString stringWithFormat:@"可购 %ld", (long)canBuyN];
        } else if (canBuyN == 0) {
            limitStr = [NSString stringWithFormat:@"限购 %ld 张", (long)limitN];
            warnStr = @"· 售罄";
        } else if (canBuyN < limitN) {
            limitStr = [NSString stringWithFormat:@"限购 %ld 张", (long)limitN];
            warnStr = [NSString stringWithFormat:@"· 仅剩 %ld", (long)canBuyN];
        } else {
            limitStr = [NSString stringWithFormat:@"限购 %ld 张", (long)limitN];
        }

        // ---- 两行排版，避免长票档名与右侧状态挤压重叠 ----
        // 第一行：票档名 + 时间段（超长自动省略）
        UILabel *main = [cell.contentView viewWithTag:1002];
        if (!main) {
            main = [[UILabel alloc] init];
            main.tag = 1002;
            main.translatesAutoresizingMaskIntoConstraints = NO;
            main.numberOfLines = 1;
            main.lineBreakMode = NSLineBreakByTruncatingTail;
            [cell.contentView addSubview:main];
        }
        // 第二行：限购/售罄 + 票档ID + 价格
        UILabel *sub = [cell.contentView viewWithTag:1003];
        if (!sub) {
            sub = [[UILabel alloc] init];
            sub.tag = 1003;
            sub.translatesAutoresizingMaskIntoConstraints = NO;
            sub.numberOfLines = 1;
            sub.lineBreakMode = NSLineBreakByTruncatingMiddle;
            sub.font = [UIFont systemFontOfSize:11];
            sub.textColor = [Theme secondary];
            [cell.contentView addSubview:sub];
        }

        // 主标题富文本：名字(黑粗) + 时间(灰)
        NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];
        [as appendAttributedString:[[NSAttributedString alloc]
            initWithString:nameStr attributes:@{NSFontAttributeName: [Theme itemTitle],
                                                NSForegroundColorAttributeName: [Theme ink]}]];
        if (timeStr.length) {
            [as appendAttributedString:[[NSAttributedString alloc]
                initWithString:[NSString stringWithFormat:@"  %@", timeStr]
                    attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:12],
                                 NSForegroundColorAttributeName: [Theme secondary]}]];
        }
        main.attributedText = as;
        cell.textLabel.text = @"";
        cell.textLabel.attributedText = nil;
        cell.detailTextLabel.text = @"";

        // 副行：限购 + 售罄/仅剩（红） + ID + 价格
        NSMutableAttributedString *subAs = [[NSMutableAttributedString alloc]
            initWithString:limitStr attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightMedium],
                                                 NSForegroundColorAttributeName: [Theme text]}];
        if (warnStr.length) {
            [subAs appendAttributedString:[[NSAttributedString alloc]
                initWithString:[NSString stringWithFormat:@" %@", warnStr]
                    attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightBold],
                                 NSForegroundColorAttributeName:
                                     [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0]}]];
        }
        [subAs appendAttributedString:[[NSAttributedString alloc]
            initWithString:[NSString stringWithFormat:@"  · ¥%@", d[@"originalPrice"] ?: @""]
                attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:11],
                             NSForegroundColorAttributeName: [Theme tertiary]}]];
        sub.attributedText = subAs;

        // ---- 选中态：浅灰底 + 左侧序号徽章（①②③ 表示抢票顺序）----
        NSString *pidNow = d[@"seatPlanId"];
        NSInteger order = [_selectedPlans indexOfObject:pidNow];
        BOOL sel = (order != NSNotFound);
        cell.backgroundColor = sel ? [Theme chip] : [UIColor clearColor];
        cell.contentView.backgroundColor = sel ? [Theme chip] : [UIColor clearColor];

        UILabel *badge = [cell.contentView viewWithTag:1001];
        if (!badge) {
            badge = [[UILabel alloc] init];
            badge.tag = 1001;
            badge.translatesAutoresizingMaskIntoConstraints = NO;
            badge.font = [UIFont boldSystemFontOfSize:11];
            badge.textColor = [UIColor whiteColor];
            badge.backgroundColor = [Theme ink];
            badge.textAlignment = NSTextAlignmentCenter;
            badge.layer.cornerRadius = 10;
            badge.layer.cornerCurve = kCACornerCurveContinuous;
            badge.layer.masksToBounds = YES;
            [cell.contentView addSubview:badge];
            [NSLayoutConstraint activateConstraints:@[
                [badge.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:8],
                [badge.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
                [badge.widthAnchor constraintEqualToConstant:20],
                [badge.heightAnchor constraintEqualToConstant:20],
            ]];
        }
        badge.hidden = !sel;
        badge.text = sel ? [NSString stringWithFormat:@"%ld", (long)(order + 1)] : @"";

        // 右侧红字：开抢时间（黑框位置）
        UILabel *tag = [cell.contentView viewWithTag:999];
        if (!tag) {
            tag = [[UILabel alloc] init];
            tag.tag = 999;
            tag.translatesAutoresizingMaskIntoConstraints = NO;
            tag.font = [UIFont boldSystemFontOfSize:11];
            tag.textColor = [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0];
            tag.textAlignment = NSTextAlignmentRight;
            [tag setContentCompressionResistancePriority:UILayoutPriorityRequired
                                                 forAxis:UILayoutConstraintAxisHorizontal];
            [cell.contentView addSubview:tag];
            [NSLayoutConstraint activateConstraints:@[
                [tag.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-12],
                [tag.heightAnchor constraintEqualToConstant:18],
                [tag.centerYAnchor constraintEqualToAnchor:main.centerYAnchor],
            ]];
        }
        tag.hidden = NO;
        NSString *saleTxt = _sessionSaleText.length ? _sessionSaleText : @"";
        tag.text = [NSString stringWithFormat:@" %@ ", saleTxt];

        // 状态胶囊配色：每种状态一套背景+字色（Basalt 淡彩色系）
        UIColor *tagBg, *tagFg;
        if ([saleTxt containsString:@"暂未开售"] || [saleTxt containsString:@"缺票"]) {
            tagBg = [Theme chip];                                              // 灰
            tagFg = [UIColor colorWithWhite:0.42 alpha:1];
        } else if ([saleTxt containsString:@"预售中"]) {
            tagBg = [Theme badgeSand];                                         // 沙色
            tagFg = [UIColor colorWithRed:0.47 green:0.35 blue:0.16 alpha:1.0];
        } else if ([saleTxt containsString:@"开售"] || [saleTxt containsString:@"开抢"]) {
            tagBg = [UIColor colorWithRed:1.0 green:0.85 blue:0.83 alpha:1.0]; // 浅红
            tagFg = [UIColor colorWithRed:0.70 green:0.15 blue:0.10 alpha:1.0];
        } else {
            tagBg = [Theme badgeSage];                                         // 已开售 → 鼠尾草绿
            tagFg = [UIColor colorWithRed:0.13 green:0.29 blue:0.18 alpha:1.0];
        }
        tag.backgroundColor = tagBg;
        tag.textColor = tagFg;
        tag.font = [UIFont boldSystemFontOfSize:10];
        tag.textAlignment = NSTextAlignmentCenter;
        tag.layer.cornerRadius = 9;
        tag.layer.cornerCurve = kCACornerCurveContinuous;
        tag.layer.masksToBounds = YES;

        // ---- 约束：主标题/副标题右侧让位给状态标签 ----
        static NSString *kLayoutKey = @"layout";
        if (![cell.restorationIdentifier isEqualToString:kLayoutKey]) {
            cell.restorationIdentifier = kLayoutKey;
            [NSLayoutConstraint activateConstraints:@[
                // 主标题：左 16，右侧到状态标签左侧 -8
                [main.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:34],
                [main.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:9],
                [main.trailingAnchor constraintLessThanOrEqualToAnchor:tag.leadingAnchor constant:-8],
                // 副标题：左 16，右侧到 cell 右 -12
                [sub.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:34],
                [sub.topAnchor constraintEqualToAnchor:main.bottomAnchor constant:2],
                [sub.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-12],
            ]];
        }
        main.hidden = NO;
        sub.hidden = NO;

        // 行间分隔线（发丝线，左侧缩进 16）
        UIView *sep = [cell.contentView viewWithTag:1004];
        if (!sep) {
            sep = [[UIView alloc] init];
            sep.tag = 1004;
            sep.translatesAutoresizingMaskIntoConstraints = NO;
            sep.backgroundColor = [Theme hairline];
            [cell.contentView addSubview:sep];
            [NSLayoutConstraint activateConstraints:@[
                [sep.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16],
                [sep.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
                [sep.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
                [sep.heightAnchor constraintEqualToConstant:1],
            ]];
        }
        sep.hidden = NO;
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (_tableMode == 1) {
        NSDictionary *d = _plans[ip.row];
        NSString *pid = d[@"seatPlanId"];
        NSString *nm = d[@"seatPlanName"] ?: @"";
        if (!pid.length) return;

        if ([_selectedPlans containsObject:pid]) {
            [_selectedPlans removeObject:pid];
            [self log:@"取消 %@（剩 %lu 档）", nm, (unsigned long)_selectedPlans.count];
        } else {
            if (_selectedPlans.count >= 3) {
                [self log:@"最多选 3 档，再选会抢到不一定想要的价位"];
                return;
            }
            [_selectedPlans addObject:pid];          // 记录点击顺序
            [self log:@"选中 %@（第 %lu 档）", nm, (unsigned long)_selectedPlans.count];
        }
        [_planRetry removeAllObjects];               // 选择变化后重置重试计数
        [self refreshSelCountLabel];
        [tv reloadData];
        [self refreshSlab];
        return;
    }
    NSDictionary *d = _shows[ip.row];
    _showId = d[@"showId"]; _showName = d[@"showName"];
    // 海报字段在不同接口里名字不同，逐个兜底
    id pv = d[@"showPoster"] ?: d[@"poster"] ?: d[@"showPosterUrl"] ?: d[@"tourPosterUrl"] ?: d[@"posterUrl"];
    _showPoster = [pv isKindOfClass:[NSString class]] ? pv : nil;
    [self refreshSlab];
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
}

#pragma mark - 功能（与 v1.3 一致）
- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    if (tf == _kw) [self doSearch];
    return YES;
}

- (void)doSearch {
    [_kw resignFirstResponder];
    if ([API shared].token.length == 0) {
        [self log:@"请先登录后再搜索（未登录无法抢票）"];
        [self askLogin];
        return;
    }
    NSString *kw = [_kw.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!kw.length) { [self log:@"请输入演出名或艺人名"]; return; }
    [self log:@"搜索「%@」...", kw];
    [[API shared] search:kw completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { [self log:@"搜索失败 %@", err.localizedDescription]; return; }
            self->_shows = items; self->_tableMode = 0;
            self->_listHead.text = @"演出";
            self->_listCount.text = [NSString stringWithFormat:@"%lu", (unsigned long)items.count];
            [self->_table reloadData];
            [self log:@"得到 %lu 条", (unsigned long)items.count];
        });
    }];
}

- (void)useSession:(NSDictionary *)s {
    _sessionId = s[@"bizShowSessionId"];
    _sessionName = s[@"sessionName"];
    _sessionBeginMs = [s[@"beginDateTime"] doubleValue];   // 演出开始时间（≠开售时间）
    _sessionSaleText = nil;
    [_selectedPlans removeAllObjects];          // 换场次后清空票档选择
    [_planRetry removeAllObjects];
    [self refreshSelCountLabel];
    [_lastStock removeAllObjects];              // 换场次重置回流基线
    _sessionShortText = [self shortTime:_sessionName];
    if (_sessionName.length) {
        [_sessionBtn setTitle:[NSString stringWithFormat:@"%@ ▾", _sessionShortText ?: _sessionName]
                     forState:UIControlStateNormal];
        _sessionBtn.hidden = NO;
    }
    [self refreshSlab];
    [self log:@"场次 %@", _sessionName];

    // 拉一次倒计时，拿到本场开抢时间（countdownSessionVOS 为空 = 已开售）
    __weak typeof(self) ws = self;
    [[API shared] countdown:_showId completion:^(NSDictionary *times, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = ws; if (!me || !me->_sessionId) return;
            [me applySaleStatus:times];
            NSString *t = times[me->_sessionId] ?: times[@"__topDesc"];
            if ([t isKindOfClass:[NSString class]] && t.length) {
                [me log:@"开售时间 %@（状态 %@）", t, times[@"__status"] ?: @"-"];
            } else {
                NSString *raw = times[@"__raw"] ?: @"";
                [me log:@"未取到开售时间（状态 %@，响应 %lu 字符）",
                     times[@"__status"] ?: @"-", (unsigned long)raw.length];
                if (raw.length) {
                    NSString *head = raw.length > 200 ? [raw substringToIndex:200] : raw;
                    [me log:@"动态响应：%@", head];
                }
            }
            [me->_table reloadData];
        });
    }];

    [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { [self log:@"票档失败 %@", err.localizedDescription]; return; }
            self->_plans = items; self->_tableMode = 1;
            self->_listHead.text = @"票档";
            self->_sessionBtn.hidden = (self->_sessionName.length == 0);
            self->_refreshBtn.hidden = NO;
            [self refreshSelCountLabel];
            self->_listCount.text = [NSString stringWithFormat:@"%lu", (unsigned long)items.count];
            [self->_table reloadData];
            [self log:@"票档 %lu 个", (unsigned long)items.count];
            [self reloadAudiences];
        });
    }];
}

// "2026-12-31 周四 21:20" → "12-31 21:20"
- (NSString *)shortTime:(NSString *)s {
    if (!s.length) return @"";
    NSString *datePart = nil, *timePart = nil;
    NSArray *toks = [s componentsSeparatedByString:@" "];
    for (NSString *t in toks) {
        if ([t containsString:@"-"] && t.length >= 8 && !datePart) datePart = t;
        if ([t containsString:@":"] && !timePart) timePart = t;
    }
    if (datePart.length >= 10 && timePart.length >= 5) {
        return [NSString stringWithFormat:@"%@ %@", [datePart substringFromIndex:5], timePart];
    }
    return s;
}

// 手动刷新票档（不重置选中，只更新可购/限购/开售状态）
- (void)refreshPlans {
    if (!_showId.length || !_sessionId.length) {
        [self log:@"请先选演出和场次"];
        return;
    }
    [self log:@"刷新票档..."];
    __weak typeof(self) ws = self;
    [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = ws; if (!me) return;
            if (err) { [me log:@"刷新失败 %@", err.localizedDescription]; return; }
            me->_plans = items;
            me->_tableMode = 1;
            me->_listHead.text = @"票档";
            me->_listCount.text = [NSString stringWithFormat:@"%lu", (unsigned long)items.count];
            me->_sessionBtn.hidden = (me->_sessionName.length == 0);
            me->_refreshBtn.hidden = NO;
            [me->_table reloadData];
            [me log:@"票档已刷新（%lu 个）", (unsigned long)items.count];
        });
    }];
    // 顺带刷新开售状态与倒计时
    [[API shared] countdown:_showId completion:^(NSDictionary *times, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = ws; if (!me) return;
            [me applySaleStatus:times];
            [me->_table reloadData];
        });
    }];
}

// 统一解析场次售卖状态（useSession / refreshPlans 共用）
// 实测状态：PENDING=暂未开售 / PRE_SALE=预售中(可买) / LACK_OF_TICKET=缺票(已开售无票)
- (void)applySaleStatus:(NSDictionary *)times {
    NSString *status = times[@"__status"] ?: @"";
    _sessionStatus = status;

    // 开售时间：优先场次级，其次顶层
    NSString *t = times[_sessionId];
    if (![t isKindOfClass:[NSString class]] || !t.length) t = times[@"__topDesc"];

    id tms = times[@"__topTime"];
    double ms = [tms respondsToSelector:@selector(doubleValue)] ? [tms doubleValue] : 0;
    _saleTimeMs = ms;
    BOOL future = (ms > 0 && (ms / 1000.0) > [[NSDate date] timeIntervalSince1970]);

    if (future) {
        _sessionSaleText = [NSString stringWithFormat:@"%@ 开售", t.length ? t : @"待定"];
    } else if ([status isEqualToString:@"PENDING"]) {
        _sessionSaleText = @"暂未开售";
    } else if ([status isEqualToString:@"LACK_OF_TICKET"]) {
        _sessionSaleText = @"缺票";
    } else if ([status containsString:@"PRE_SALE"]) {
        _sessionSaleText = @"预售中";
    } else if (status.length) {
        _sessionSaleText = @"已开售";
    } else {
        BOOL any = NO;
        for (NSDictionary *pp in _plans) {
            if ([pp[@"canBuyCount"] integerValue] > 0) { any = YES; break; }
        }
        _sessionSaleText = any ? @"已开售" : @"缺票";
    }
}

// 清空所有已选票档
- (void)clearPlanSelection {
    if (_selectedPlans.count == 0) return;
    [_selectedPlans removeAllObjects];
    [_planRetry removeAllObjects];
    [self refreshSelCountLabel];
    [_table reloadData];
    [self refreshSlab];
    [self log:@"已清空票档选择"];
}

// 卡头"已选 N 档"
- (void)refreshSelCountLabel {
    if (_selectedPlans.count == 0) {
        _selCountLabel.text = @"点击选票档";
        _selCountLabel.textColor = [Theme secondary];
    } else {
        _selCountLabel.text = [NSString stringWithFormat:@"已选 %lu 档 · 清空",
                               (unsigned long)_selectedPlans.count];
        _selCountLabel.textColor = [Theme ink];
    }
}

// 长按票档：显示抢票顺序说明
- (void)onLongPressPlans:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (_tableMode != 1) return;

    NSString *order = @"还没有选票档";
    if (_selectedPlans.count) {
        NSMutableArray *parts = [NSMutableArray array];
        for (NSUInteger i = 0; i < _selectedPlans.count; i++) {
            NSString *pid = _selectedPlans[i];
            NSString *nm = @"";
            for (NSDictionary *p in _plans) {
                if ([p[@"seatPlanId"] isEqualToString:pid]) { nm = p[@"seatPlanName"] ?: @""; break; }
            }
            [parts addObject:[NSString stringWithFormat:@"%lu %@", (unsigned long)(i + 1), nm]];
        }
        order = [parts componentsJoinedByString:@" → "];
    }

    NSString *msg = [NSString stringWithFormat:
        @"%@\n\n抢票会按你的点击顺序依次尝试，每档 1 次快扫，也可只选单一票价抢票", order];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"抢票顺序"
        message:msg preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    if (_selectedPlans.count) {
        [ac addAction:[UIAlertAction actionWithTitle:@"清空选择" style:UIAlertActionStyleDestructive
            handler:^(UIAlertAction *a) { [self clearPlanSelection]; }]];
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)pickSession {
    if (_sessions.count == 0) { [self log:@"先选一场演出"]; return; }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"选择场次"
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *s in _sessions) {
        [ac addAction:[UIAlertAction actionWithTitle:s[@"sessionName"] ?: @"-"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { [self useSession:s]; }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)reloadAudiences {
    [self log:@"拉取观演人..."];
    [[API shared] audiencesForSession:_sessionId completion:^(NSArray *items, NSString *diag, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) { [self log:@"观演人错误 %@", err.localizedDescription]; return; }
            self->_audiences = items ?: @[];
            if (self->_audiences.count == 0) {
                [self log:@"未获取到观演人，请添加观演人后再来拉取数据"];
            } else {
                [self log:@"观演人 %lu 位", (unsigned long)self->_audiences.count];
            }
            [self renderAudienceChips];
            [self refreshSlab];
        });
    }];
}

- (void)renderAudienceChips {
    for (UIView *v in _audRow.arrangedSubviews) {
        [_audRow removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    if (_audiences.count == 0) {
        UILabel *l = [[UILabel alloc] init];
        l.text = @"无观演人（去网页「我的→观演人」添加）";
        l.font = [Theme meta];
        l.textColor = [Theme secondary];
        [_audRow addArrangedSubview:l];
        return;
    }
    for (NSDictionary *a in _audiences) {
        NSString *aid = a[@"id"] ?: @"";
        BOOL on = [_pickedAud containsObject:aid];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:a[@"name"] ?: @"-" forState:UIControlStateNormal];
        if (on) [Theme styleCapsuleDark:b];
        else [Theme styleCapsuleOutline:b];
        b.layer.cornerRadius = 15;                    // 高度 30 → 真胶囊
        [b.heightAnchor constraintEqualToConstant:30].active = YES;
        b.tag = [_audiences indexOfObject:a];
        [b addTarget:self action:@selector(toggleAud:) forControlEvents:UIControlEventTouchUpInside];
        [_audRow addArrangedSubview:b];
    }
}

- (void)toggleAud:(UIButton *)b {
    NSDictionary *a = _audiences[b.tag];
    NSString *aid = a[@"id"] ?: @"";
    if ([_pickedAud containsObject:aid]) [_pickedAud removeObject:aid];
    else [_pickedAud addObject:aid];
    [self renderAudienceChips];
    [self log:@"已选观演人 %lu 位", (unsigned long)_pickedAud.count];
    [self refreshSlab];
}

- (void)askLogin {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"今日有票"
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"登录" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [self openWebLogin]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"粘贴账号数据" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [self askPasteLogin]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"重置网关版本" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        [API resetCachedVer];
        [self log:@"网关版本已重置为 %@", [API currentVer]];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"导出当前数据" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [self exportToken]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

// 登录成功日志（带昵称，括号部分红色）；昵称拿不到时按 0.6s / 1.5s 重试
- (void)logLoginSuccessWithRetry:(NSInteger)left {
    __weak typeof(self) ws = self;
    [[API shared] profile:^(NSString *nick, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = ws; if (!me) return;
            if (nick.length) {
                [me logTail:@"登录成功，数据拉取成功（"
                        red:[NSString stringWithFormat:@"用户：%@）", nick]];
            } else if (left > 0) {
                double delay = (left == 2) ? 0.6 : 1.5;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    RootVC *m2 = ws; if (!m2) return;
                    [m2 logLoginSuccessWithRetry:left - 1];
                });
            } else {
                [me logTail:@"登录成功，数据拉取成功（" red:@"用户：未知）"];
            }
        });
    }];
}

- (void)openWebLogin {
    LoginWebVC *vc = [[LoginWebVC alloc] init];
    __weak typeof(self) ws = self;
    // hook 到的 /cyy_ 请求清单 → 打到日志，用来定位真实私有接口
    vc.onDiag = ^(NSString *reqJson) {
        NSData *d = [reqJson dataUsingEncoding:NSUTF8StringEncoding];
        NSArray *arr = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        [ws log:@"登录数据获取成功并记录"];
    };
    vc.onDone = ^(NSString *token, NSString *cookie) {
        [API shared].token = token ?: @"";
        if (cookie.length) [API shared].cookie = cookie;
        [[API shared] saveAuth];
        // 先让 WebBridge 带上新登录态，再拉昵称（否则可能拿不到）
        [[WebBridge shared] loadHome];
        [ws logLoginSuccessWithRetry:2];
        [ws reloadAudiences];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)askPasteLogin {
    PasteVC *vc = [[PasteVC alloc] init];
    __weak typeof(self) ws = self;
    vc.onImported = ^{
        [ws log:@"导入账号数据成功"];
        [[WebBridge shared] loadHome];
        [ws logLoginSuccessWithRetry:2];
        [ws reloadAudiences];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        if (nav.sheetPresentationController) {
            nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                                                        UISheetPresentationControllerDetent.largeDetent];
            nav.sheetPresentationController.prefersGrabberVisible = YES;
        }
    }
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)exportToken {
    NSString *tk = [API shared].token ?: @"";
    NSString *ck = [API shared].cookie ?: @"";
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"导出 token"
        message:[NSString stringWithFormat:@"token %lu 字符 / cookie %lu 字符",
                 (unsigned long)tk.length, (unsigned long)ck.length]
        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"复制 token" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string = tk;
        [self log:@"token 已复制"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"复制 token+Cookie" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
        [UIPasteboard generalPasteboard].string =
            [NSString stringWithFormat:@"access-token: %@\nCookie: %@", tk, ck];
        [self log:@"token+cookie 已复制"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

// 打开定时设置页（统一入口）
- (void)presentScheduleWithInitial:(NSDate *)fire {
    ScheduleVC *vc = [[ScheduleVC alloc] init];
    vc.initialDate = fire ?: [NSDate date];
    __weak typeof(self) ws = self;
    vc.onPick = ^(NSDate *d) {
        RootVC *me = ws; if (!me) return;
        me->_fireDate = d;
        [me log:@"定时已设定 %@%@", [me fmtTime:d],
             ([me anyPlanOnSale] ? @"" : @"（到点自动启动监控）")];
        [me refreshSlab];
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
        [me refreshSlab];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        if (nav.sheetPresentationController) {
            nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                                                        UISheetPresentationControllerDetent.largeDetent];
            nav.sheetPresentationController.prefersGrabberVisible = YES;
        }
    }
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)askSchedule {
    [self presentScheduleWithInitial:(_fireDate ?: [NSDate date])];
}

- (void)openReflow {
    if (!_showId.length || !_sessionId.length) {
        [self log:@"请先选演出和场次，再开回流模式"];
        return;
    }
    if (_pickedAud.count == 0) {
        [self log:@"请先勾选观演人，再启动回流模式"];
        return;
    }
    if (_selectedPlans.count == 0) {
        [self log:@"请先勾选票档，再启动回流模式"];
        return;
    }
    if (![self anyPlanOnSale]) {
        [self log:@"该演出暂未开售，跑回流没有意义"];
        [self promptUnopenedForReflow:YES];
        return;
    }
    [self doOpenReflow];
}

- (void)doOpenReflow {
    [self logTaskSummary];
    NSDictionary *sum = [self taskSummary];
    // 引擎未运行时，把当前选择灌进去（运行时保持原参数不动）
    ReflowEngine *eng = [ReflowEngine shared];
    if (!eng.running) {
        eng.showId = _showId;
        eng.sessionId = _sessionId;
        eng.audienceIds = [_pickedAud allObjects] ?: @[];
        eng.planIds = [_selectedPlans copy];
    }
    ReflowVC *vc = [[ReflowVC alloc] init];
    vc.showId = _showId;
    vc.sessionId = _sessionId;
    vc.showName = _showName;
    vc.sessionName = _sessionName;
    vc.audienceIds = [_pickedAud allObjects] ?: @[];
    vc.planCount = _plans.count;
    vc.summaryHead = sum[@"head"];
    vc.summaryPrice = sum[@"price"];
    vc.sessionText = _sessionName ?: @"-";
    vc.audienceText = [NSString stringWithFormat:@"%lu 位 🌟%@",
                       (unsigned long)_pickedAud.count,
                       [self pickedAudienceNames].length ? [self pickedAudienceNames] : @"未选"];
    NSDictionary *sp = nil;
    for (NSDictionary *pp in _plans) {
        NSString *fpid = _selectedPlans.firstObject;
        if (fpid.length && [pp[@"seatPlanId"] isEqualToString:fpid]) { sp = pp; break; }
    }
    if (!sp && _plans.count) sp = _plans.firstObject;
    NSMutableArray *nameList = [NSMutableArray array];
    for (NSUInteger i = 0; i < _selectedPlans.count; i++) {
        NSString *pid = _selectedPlans[i];
        for (NSDictionary *pp in _plans) {
            if ([pp[@"seatPlanId"] isEqualToString:pid]) {
                [nameList addObject:[NSString stringWithFormat:@"%lu %@",
                                     (unsigned long)(i + 1), pp[@"seatPlanName"] ?: @""]];
                break;
            }
        }
    }
    if (nameList.count) {
        vc.planText = [NSString stringWithFormat:@"盯 %lu 档：%@",
                       (unsigned long)nameList.count, [nameList componentsJoinedByString:@" → "]];
    } else {
        vc.planText = [NSString stringWithFormat:@"%@ %.0f ×%ld",
                       sp[@"seatPlanName"] ?: @"-",
                       [sp[@"originalPrice"] doubleValue],
                       (long)MAX((NSInteger)_pickedAud.count, 1)];
    }
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        if (nav.sheetPresentationController) {
            nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent];
            nav.sheetPresentationController.prefersGrabberVisible = YES;
        }
    }
    [self presentViewController:nav animated:YES completion:nil];
    [self log:@"已进入回流模式"];
}

- (void)clockTick {
    if (!_fireDate) return;
    if ([_fireDate timeIntervalSinceNow] <= 0) {
        [_clockTimer invalidate]; _clockTimer = nil;
        _fireDate = nil;
        [self log:@"定时时间到，自动启动监控"];
        [self refreshSlab];
        [self startMonitor];
    }
}

- (NSString *)fmtTime:(NSDate *)d {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss.SSS";
    return [f stringFromDate:d];
}

- (void)toggleMonitor {
    if (_timer) [self stopMonitor];
    else [self startMonitor];
}

// 当前场次是否已有票档开售
- (BOOL)anyPlanOnSale {
    if (_plans.count == 0) return YES;   // 没拉到票档时不拦

    // 判断依据（按优先级）：
    // 1) saleTime 在未来          → 还没到下一次开售，一定不能买
    // 2) status == PENDING        → 暂未开售
    // 3) status == LACK_OF_TICKET → 已开售但缺票，**放行**（回流模式要盯这种）
    // 4) status == PRE_SALE / 其他 → 可购
    if (_saleTimeMs > 0 && (_saleTimeMs / 1000.0) > [[NSDate date] timeIntervalSince1970]) return NO;
    if ([_sessionStatus isEqualToString:@"PENDING"]) return NO;
    if ([_sessionStatus isEqualToString:@"LACK_OF_TICKET"]) return YES;   // 缺票也给抢（等回流）
    if ([_sessionStatus containsString:@"PRE_SALE"]) return YES;          // 预售 = 可购

    for (NSDictionary *p in _plans) {
        id st = p[@"saleStarted"];
        if (st && [st boolValue]) return YES;
    }
    // 状态未知且所有票档都未开售时，再兜一次：有可购数量也算开售
    for (NSDictionary *p in _plans) {
        if ([p[@"canBuyCount"] integerValue] > 0) return YES;
    }
    return NO;
}

// 未开售时引导设定定时
- (void)promptUnopenedForReflow:(BOOL)isReflow {
    BOOL hasTime = ([_sessionSaleText containsString:@"开售"] && ![_sessionSaleText containsString:@"已开售"]);
    NSString *when = hasTime ? [NSString stringWithFormat:@"\n\n开售时间：%@", _sessionSaleText] : @"";
    NSString *tip = isReflow
        ? [NSString stringWithFormat:@"该演出还未开售，现在跑回流没有意义。建议设为开售前定时启动监控抢票。%@", when]
        : [NSString stringWithFormat:@"该演出还未开售，现在启动会一直下单失败。建议设为开售前定时启动。%@", when];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"该演出还未开售"
        message:tip preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"设定定时启动" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) { [self openScheduleWithSaleTime]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:(isReflow ? @"仍然回流" : @"仍然启动")
                                          style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *a) {
        if (isReflow) [self doOpenReflow];
        else [self doStartMonitor];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

// 尝试拿开售时间并预填到定时页
- (void)openScheduleWithSaleTime {
    __weak typeof(self) ws = self;
    __block NSString *sid = _sessionId;
    [[API shared] countdown:_showId completion:^(NSDictionary *times, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = ws; if (!me) return;
            NSDate *fire = nil;
            NSString *t = times[sid];
            if (t.length) fire = [me dateFromShort:t];
            [me presentScheduleWithInitial:fire];
        });
    }];
}

// "MM-dd HH:mm" → NSDate（今天/明年）
- (NSDate *)dateFromShort:(NSString *)s {
    if (s.length < 11) return nil;
    NSArray *parts = [s componentsSeparatedByString:@" "];
    if (parts.count < 2) return nil;
    NSArray *md = [parts[0] componentsSeparatedByString:@"-"];
    NSArray *hm = [parts[1] componentsSeparatedByString:@":"];
    if (md.count < 2 || hm.count < 2) return nil;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *c = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                  fromDate:[NSDate date]];
    c.month = [md[0] integerValue];
    c.day = [md[1] integerValue];
    c.hour = [hm[0] integerValue];
    c.minute = [hm[1] integerValue];
    c.second = 0;
    NSDate *d = [cal dateFromComponents:c];
    if ([d timeIntervalSinceNow] < -86400) {          // 已过很久 → 明年
        c.year += 1;
        d = [cal dateFromComponents:c];
    }

    // 二次校验：与演出开演时间太接近，说明拿到的其实是「演出时间」而不是「开售时间」
    if (_sessionBeginMs > 0 && d) {
        double diff = fabs([d timeIntervalSince1970] * 1000.0 - _sessionBeginMs);
        if (diff < 2 * 3600 * 1000) return nil;       // 2 小时内 → 判为误用，丢弃
    }
    return d;
}

- (void)startMonitor {
    if (!_showId || !_sessionId) { [self log:@"请先选演出和场次再启动"]; return; }
    if (_pickedAud.count == 0) { [self log:@"请先勾选观演人，再启动监控抢票"]; return; }
    if (![self anyPlanOnSale]) {
        [self log:@"该演出暂未开售，建议先设定定时启动"];
        [self promptUnopenedForReflow:NO];
        return;
    }
    [self doStartMonitor];
}

- (void)doStartMonitor {
    _threshold = [_thrField.text integerValue] ?: 1;
    _maxAttempt = MAX([_maxAttField.text integerValue], 1);
    _attemptGap = MAX([_gapField.text integerValue], 200) / 1000.0;
    _planCursor = 0;
    [_planAttempt removeAllObjects];
    _baselineReady = NO;
    _intervalMs = MAX([_ivField.text integerValue], 300);
    [_timer invalidate];
    [self log:@"监控已启动 轮询 %ldms 阈值 %ld 每档 %ld 次 间隔 %.2fs±0.2 观演人 %lu",
          (long)_intervalMs, (long)_threshold, (long)_maxAttempt, _attemptGap,
          (unsigned long)_pickedAud.count];
    [self logTaskSummary];
    // 运行中：按钮切靛蓝底 + 白字，一眼可辨
    _slabBtn.backgroundColor = [Theme runningBlue];
    [_slabBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_slabBtn setTitle:@"停止监控抢票" forState:UIControlStateNormal];
    _timer = [NSTimer scheduledTimerWithTimeInterval:_intervalMs / 1000.0
                                             target:self selector:@selector(tick)
                                           userInfo:nil repeats:YES];
}

- (void)stopMonitor {
    [_timer invalidate]; _timer = nil;
    _slabBtn.backgroundColor = [Theme ink];
    [_slabBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_slabBtn setTitle:@"启动监控抢票" forState:UIControlStateNormal];
    _baselineReady = NO;
    _planCursor = 0;
    [_planAttempt removeAllObjects];
    [self log:@"监控已停止"];
}

// 回流 / 下单成功时的强提醒：提示音 + 震动
- (void)beep {
    AudioServicesPlaySystemSound(1007);              // 三全音
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    UINotificationFeedbackGenerator *g = [[UINotificationFeedbackGenerator alloc] init];
    [g prepare];
    [g notificationOccurred:UINotificationFeedbackTypeSuccess];
}

- (void)tick {
    __weak typeof(self) weakSelf = self;
    [[API shared] seatPlans:_showId session:_sessionId completion:^(NSArray *items, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = weakSelf; if (!me) return;
            if (err) {
                NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
                if (now - me->_lastErrAt > 5.0) {
                    me->_lastErrAt = now;
                    [me log:@"轮询失败 %@", err.localizedDescription];
                }
                return;
            }
            me->_plans = items;
            [me->_table reloadData];
            if (items.count) {
                NSDictionary *first = items.firstObject;
                NSInteger lim = [first[@"limitation"] integerValue];
                NSInteger cb = [first[@"canBuyCount"] integerValue];
                me->_slabStock.text = lim > 0
                    ? [NSString stringWithFormat:@"限购 %ld 张 · %@%@", (long)lim,
                       first[@"seatPlanName"] ?: @"",
                       (cb == 0 ? @" · 售罄" : (cb < lim ? [NSString stringWithFormat:@" · 余 %ld", (long)cb] : @""))]
                    : [NSString stringWithFormat:@"可购 %ld 张 · %@", (long)cb, first[@"seatPlanName"] ?: @""];
            }

            // 首轮只建基线，避免把「本来就有票」误判为回流
            if (!me->_baselineReady) {
                for (NSDictionary *p in items) {
                    NSString *pid = p[@"seatPlanId"];
                    if (pid) me->_lastStock[pid] = @([p[@"canBuyCount"] integerValue]);
                }
                me->_baselineReady = YES;
                [me log:@"监控已就绪，开始监测"];
                return;
            }

            // 回流检测（建基线之后才有意义）
            for (NSDictionary *p in items) {
                NSString *pid = p[@"seatPlanId"];
                NSInteger cnt = [p[@"canBuyCount"] integerValue];
                NSInteger oldCnt = [me->_lastStock[pid] integerValue];
                me->_lastStock[pid] = @(cnt);
                if (![p[@"isStopSale"] boolValue] && oldCnt == 0 && cnt > 0) {
                    [me log:@"🔥 回流票出现 %@ %ld 张（0 → %ld）", p[@"seatPlanName"], (long)cnt, (long)cnt];
                    [me beep];
                }
            }

            if (me->_submitting) return;
            [me tryNextPlan];
        });
    }];
}

// 按点击顺序尝试票档：售罄立刻换档，其他失败同档重试（带抖动间隔）
- (void)tryNextPlan {
    if (_selectedPlans.count == 0) return;
    if (_submitting) return;

    // 本轮扫完 → 立即开始新一轮
    if (_planCursor >= (NSInteger)_selectedPlans.count) {
        _planCursor = 0;
        [_planAttempt removeAllObjects];
        return;
    }

    NSString *pid = _selectedPlans[_planCursor];
    NSInteger att = [_planAttempt[pid] integerValue];
    if (att >= _maxAttempt) {
        _planCursor++;
        [self tryNextPlan];
        return;
    }

    // 找该档当前数据
    NSDictionary *p = nil;
    for (NSDictionary *x in _plans) {
        if ([x[@"seatPlanId"] isEqualToString:pid]) { p = x; break; }
    }
    if (!p) { _planCursor++; [self tryNextPlan]; return; }

    NSInteger cnt = [p[@"canBuyCount"] integerValue];
    BOOL stop = [p[@"isStopSale"] boolValue];
    id started = p[@"saleStarted"];
    BOOL notStarted = (started && ![started boolValue] && cnt == 0);
    if (stop || cnt < _threshold || notStarted) {
        _planCursor++;
        [self tryNextPlan];
        return;
    }

    NSInteger order = _planCursor + 1;
    if (!_autoSwitch.isOn) {
        [self log:@"第 %ld 档 · %@ 可购 %ld 张（未开自动下单，仅提醒）",
              (long)order, p[@"seatPlanName"], (long)cnt];
        _planCursor++;
        [self tryNextPlan];
        return;
    }

    _submitting = YES;
    _planAttempt[pid] = @(att + 1);
    [self log:@"第 %ld 档 · %@ 可购 %ld 张（第 %ld/%ld 次）",
          (long)order, p[@"seatPlanName"], (long)cnt, (long)(att + 1), (long)_maxAttempt];

    __weak typeof(self) ws = self;
    NSArray *auds = [_pickedAud allObjects] ?: @[];
    [[API shared] createOrder:_showId session:_sessionId sku:pid
                        price:[p[@"originalPrice"] doubleValue]
                    audiences:auds
                   completion:^(NSDictionary *json, NSInteger code, NSString *raw) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = ws; if (!me) return;
            me->_submitting = NO;
            NSInteger biz = json ? [json[@"statusCode"] integerValue] : code;
            if (biz == 0) biz = code;
            NSString *cm = json[@"comments"] ?: @"";

            // 成功
            if (code == 200 && biz == 200) {
                NSArray *ords = json[@"data"][@"orders"];
                NSString *no = ([ords isKindOfClass:[NSArray class]] && ords.count)
                                ? (ords[0][@"orderNumber"] ?: @"") : @"";
                [me log:@"✅ 下单成功 订单号 %@", no.length ? no : @"(见返回)"];
                [me log:@"请立刻去「我的-订单」付款"];
                [me beep];
                [me stopMonitor];
                return;
            }

            // 未开售 / 已排队 / 频控 → 立即停
            if (biz == 22035014) {
                [me log:@"该演出还未开售，暂停本轮"];
                return;
            }
            if (biz == 3300) {
                [me log:@"已进排队(3300)，停止提交"];
                [me stopMonitor];
                return;
            }
            if (code == 469 || code == 429) {
                [me log:@"频控 %ld，已停止监控（请 30 秒后再启动）", (long)code];
                [me stopMonitor];
                return;
            }

            // 售罄 / 库存不足 → 这一档彻底没戏，0 延迟换下一档
            NSString *low = [cm lowercaseString];
            BOOL soldOut = ([cm containsString:@"售罄"] || [cm containsString:@"不足"]
                            || [cm containsString:@"售完"] || [cm containsString:@"无票"]
                            || [low containsString:@"sold out"]);
            if (soldOut) {
                [me log:@"%@ 已售罄，立即换下一档", p[@"seatPlanName"]];
                me->_planAttempt[pid] = @(me->_maxAttempt);   // 标记本档用尽
                me->_planCursor++;
                [me tryNextPlan];
                return;
            }

            // 其他失败 → 同档重试（0.6s ± 200ms 抖动）
            double gap = me->_attemptGap + ((double)(arc4random_uniform(401)) - 200.0) / 1000.0;
            NSString *why = cm.length ? cm : @"失败";
            [me log:@"✗ %@（码 %ld），%.2fs 后同档重试", why, (long)biz, gap];
            // 码 -1 / 0 说明响应异常，把原文打出来便于定位
            if (raw.length) {
                NSString *snip = raw.length > 420 ? [raw substringToIndex:420] : raw;
                [me log:@"返回：%@", snip];
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(gap * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                RootVC *m2 = ws; if (!m2) return;
                [m2 tryNextPlan];
            });
        });
    }];
}


#pragma mark - 渲染
- (void)refreshSlab {
    BOOL hasPoster = (_showPoster.length > 0);
    _poster.hidden = !hasPoster;
    _headLeadNarrow.active = !hasPoster;
    _headTrailNarrow.active = !hasPoster;
    _metaLeadNarrow.active = !hasPoster;
    _metaTrailNarrow.active = !hasPoster;
    _headLeadWide.active = hasPoster;
    _headTrailWide.active = hasPoster;
    _metaLeadWide.active = hasPoster;
    _metaTrailWide.active = hasPoster;

    _slabHead.textAlignment = hasPoster ? NSTextAlignmentLeft : NSTextAlignmentCenter;
    _slabMeta.textAlignment = hasPoster ? NSTextAlignmentLeft : NSTextAlignmentCenter;
    _slabStock.textAlignment = hasPoster ? NSTextAlignmentLeft : NSTextAlignmentCenter;

    if (hasPoster) [self loadPoster:_showPoster];

    if (_showName.length) {
        _slabHead.text = _showName;
        _slabHead.textColor = [UIColor whiteColor];
    } else {
        _slabHead.text = @"还没有选演出。";
        // 占位文案用 42% 白，避免在深色板上过亮刺眼
        _slabHead.textColor = [UIColor colorWithWhite:1 alpha:0.42];
    }
    NSMutableArray *parts = [NSMutableArray array];
    if (_sessionName) [parts addObject:_sessionName];
    if (_pickedAud.count) [parts addObject:[NSString stringWithFormat:@"观演人 %lu 位", (unsigned long)_pickedAud.count]];
    if (_fireDate) [parts addObject:[NSString stringWithFormat:@"定时 %@", [self fmtTime:_fireDate]]];
    _slabMeta.text = parts.count ? [parts componentsJoinedByString:@" · "] : @"搜索一场演出开始";
    // 定时状态：未设定一句提示；已设定则「抢票定时时间为 HH:mm:ss」且时间标红
    if (_fireDate) {
        NSString *tstr = [self fmtTime:_fireDate];
        NSString *full = [NSString stringWithFormat:@"抢票定时时间为 %@", tstr];
        NSMutableAttributedString *as = [[NSMutableAttributedString alloc]
            initWithString:full attributes:@{NSFontAttributeName: [Theme body],
                                             NSForegroundColorAttributeName: [Theme ink]}];
        NSRange r = [full rangeOfString:tstr];
        if (r.location != NSNotFound) {
            [as addAttributes:@{NSForegroundColorAttributeName:
                                    [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0],
                                NSFontAttributeName: [UIFont systemFontOfSize:14
                                                                        weight:UIFontWeightBold]}
                        range:r];
        }
        _schedLabel.attributedText = as;
    } else {
        _schedLabel.attributedText = [[NSAttributedString alloc]
            initWithString:@"当前未设置抢票时间哦~"
                attributes:@{NSFontAttributeName: [Theme body],
                             NSForegroundColorAttributeName: [Theme ink]}];
    }
}

- (void)loadPoster:(NSString *)url {
    if (!url.length) return;
    NSString *cur = url;
    __weak typeof(self) ws = self;
    NSURLSessionDataTask *t = [[NSURLSession sharedSession]
        dataTaskWithURL:[NSURL URLWithString:url]
      completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        if (!d.length) return;
        UIImage *img = [UIImage imageWithData:d];
        if (!img) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            RootVC *me = ws; if (!me) return;
            if (![me->_showPoster isEqualToString:cur]) return;   // 已切换到别的演出
            me->_poster.image = img;
        });
    }];
    [t resume];
}

- (void)clearLog {
    [_logs removeAllObjects];
    _log.attributedText = [[NSAttributedString alloc] initWithString:@""];
}

// 日志按操作类型着色（深色底上的淡彩，不用黑/暗色）
// 0 常规 → 92% 白 ｜ 1 成功 → sage ｜ 2 警示 → sand ｜ 3 操作 → mist ｜ 4 错误 → lavender
- (NSInteger)logKindOf:(NSString *)s {
    // Token 状态：有效绿、失效红
    if ([s containsString:@"Token 有效"]) return 1;
    if ([s containsString:@"Token 失效"]) return 5;
    if ([s containsString:@"登录数据获取成功并记录"]) return 5;

    // 启停状态最优先：启动绿、停止红
    if ([s containsString:@"监控已启动"] || [s containsString:@"回流监控已启动"]
        || [s containsString:@"冷却结束"]) return 1;
    if ([s containsString:@"监控已停止"] || [s containsString:@"回流监控已停止"]) return 5;

    // 关键状态（红）：下单结果 / 选中票档 / 观演人拉取结果 / Token 未加载
    if ([s containsString:@"下单成功"] || [s containsString:@"请立刻去"] || [s containsString:@"下单失败"]
        || [s containsString:@"选中"] || [s containsString:@"观演人 "] || [s containsString:@"Token 未加载"]
        || [s containsString:@"未获取到观演人"]
        || [s containsString:@"开抢时间"]) return 5;
    if ([s containsString:@"失败"] || [s containsString:@"错误"] || [s containsString:@"0 位"]
        || [s containsString:@"业务码"] || [s containsString:@"被拦"] || [s containsString:@"invalid"]
        || [s containsString:@"Invalid"] || [s containsString:@"未加载"]) return 2;
    if ([s containsString:@"Token 已加载"]) return 1;
    if ([s containsString:@"成功"] || [s containsString:@"已选"]
        || [s containsString:@"已设定"] || [s containsString:@"已启动"] || [s containsString:@"已加载"]
        || [s containsString:@"已停止"] || [s containsString:@"已复制"] || [s containsString:@"已撤销"]) return 1;
    if ([s containsString:@"搜索"] || [s containsString:@"加载"] || [s containsString:@"场次"]
        || [s containsString:@"票档"] || [s containsString:@"选中"] || [s containsString:@"拉取"]
        || [s containsString:@"提交订单"] || [s containsString:@"定时"]) return 3;
    return 0;
}

- (UIColor *)logColorOf:(NSInteger)kind {
    switch (kind) {
        case 1: return [Theme badgeSage];       // #BDD0C2 成功
        case 2: return [Theme badgeSand];       // #E8DAC2 警示
        case 3: return [Theme badgeMist];       // #CAD6E2 操作
        case 4: return [Theme badgeLavender];   // #B49BE6 错误
        case 5: return [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0];  // #FF4A3B 下单结果
        default: return [UIColor colorWithWhite:0.92 alpha:1];
    }
}

// 回流引擎的日志汇入主页日志（kind: 0普通 1绿 5红）
- (void)engineLog:(NSString *)line kind:(NSInteger)kind {
    [_logs addObject:line];
    if (_logs.count > 200) [_logs removeObjectAtIndex:0];

    NSMutableAttributedString *as =
        [[NSMutableAttributedString alloc] initWithAttributedString:
            (_log.attributedText ?: [[NSAttributedString alloc] initWithString:@""])];

    UIColor *c = [UIColor colorWithWhite:0.92 alpha:1];
    UIFont *f = [Theme mono];
    if (kind == 1) {
        c = [Theme badgeSage];
        f = [UIFont fontWithName:@"Menlo-Bold" size:11] ?: [UIFont boldSystemFontOfSize:11];
    } else if (kind == 5) {
        c = [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0];
        f = [UIFont fontWithName:@"Menlo-Bold" size:11] ?: [UIFont boldSystemFontOfSize:11];
    }
    [as appendAttributedString:[[NSAttributedString alloc]
        initWithString:[line stringByAppendingString:@"\n"]
            attributes:@{NSForegroundColorAttributeName: c, NSFontAttributeName: f}]];
    _log.attributedText = as;
    if (as.length) [_log scrollRangeToVisible:NSMakeRange(as.length - 1, 1)];
}

- (void)log:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = @"HH:mm:ss.SSS";
    NSString *line = [NSString stringWithFormat:@"[%@] %@", [f stringFromDate:[NSDate date]], s];
    [_logs addObject:line];
    if (_logs.count > 200) [_logs removeObjectAtIndex:0];

    NSInteger kind = [self logKindOf:s];
    NSMutableAttributedString *as =
        [[NSMutableAttributedString alloc] initWithAttributedString:
            (_log.attributedText ?: [[NSAttributedString alloc] initWithString:@""])];
    UIFont *font = (kind == 5)
        ? ([UIFont fontWithName:@"Menlo-Bold" size:11] ?: [UIFont boldSystemFontOfSize:11])
        : [Theme mono];
    [as appendAttributedString:[[NSAttributedString alloc] initWithString:[line stringByAppendingString:@"\n"]
        attributes:@{NSForegroundColorAttributeName: [self logColorOf:kind],
                     NSFontAttributeName: font}]];
    _log.attributedText = as;
    if (as.length) [_log scrollRangeToVisible:NSMakeRange(as.length - 1, 1)];
}

@end
