#import "ScheduleVC.h"

@interface ScheduleVC ()
@property (nonatomic, strong) UIDatePicker *picker;
@property (nonatomic, strong) UILabel *tip;
@end

@implementation ScheduleVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"定时启动";
    self.view.backgroundColor = [UIColor whiteColor];

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"取消" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(onCancel)];

    _tip = [[UILabel alloc] init];
    _tip.translatesAutoresizingMaskIntoConstraints = NO;
    _tip.numberOfLines = 0;
    _tip.textAlignment = NSTextAlignmentCenter;
    _tip.font = [UIFont systemFontOfSize:13];
    _tip.textColor = [UIColor grayColor];
    _tip.text = @"选择开售时间，到点自动开始监控\n（若该时间今天已过，会自动顺延到明天）";
    [self.view addSubview:_tip];

    _picker = [[UIDatePicker alloc] init];
    _picker.translatesAutoresizingMaskIntoConstraints = NO;
    _picker.datePickerMode = UIDatePickerModeTime;
    if (@available(iOS 13.4, *)) {
        _picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    }
    _picker.minuteInterval = 1;
    _picker.date = self.initialDate ?: [NSDate date];
    [_picker addTarget:self action:@selector(onDateChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:_picker];

    UIButton *setBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    setBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [setBtn setTitle:@"设定定时" forState:UIControlStateNormal];
    setBtn.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    setBtn.backgroundColor = [UIColor colorWithRed:0.91 green:0.27 blue:0.12 alpha:1];
    [setBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    setBtn.layer.cornerRadius = 8;
    [setBtn addTarget:self action:@selector(onSet) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:setBtn];

    UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [clearBtn setTitle:@"撤销已有定时" forState:UIControlStateNormal];
    [clearBtn setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    [clearBtn addTarget:self action:@selector(onClearTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:clearBtn];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_tip.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [_tip.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_tip.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],

        [_picker.topAnchor constraintEqualToAnchor:_tip.bottomAnchor constant:8],
        [_picker.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],

        [setBtn.topAnchor constraintEqualToAnchor:_picker.bottomAnchor constant:16],
        [setBtn.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [setBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [setBtn.heightAnchor constraintEqualToConstant:48],

        [clearBtn.topAnchor constraintEqualToAnchor:setBtn.bottomAnchor constant:12],
        [clearBtn.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
    ]];
}

- (void)onDateChanged {}

- (void)onCancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)onClearTap {
    if (self.onClear) self.onClear();
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)onSet {
    NSDate *picked = self.picker.date;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *tc = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond)
                                  fromDate:picked];
    NSDateComponents *dc = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                  fromDate:[NSDate date]];
    dc.hour = tc.hour;
    dc.minute = tc.minute;
    dc.second = 0;
    NSDate *fire = [cal dateFromComponents:dc];
    if ([fire timeIntervalSinceNow] < 0) {
        fire = [fire dateByAddingTimeInterval:86400];
    }
    if (self.onPick) self.onPick(fire);
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
