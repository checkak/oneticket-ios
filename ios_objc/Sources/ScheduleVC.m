#import "ScheduleVC.h"
#import "Theme.h"

@interface ScheduleVC () <UIPickerViewDataSource, UIPickerViewDelegate>
@property (nonatomic, strong) UIPickerView *picker;
@property (nonatomic, strong) UILabel *preview;
@property (nonatomic, assign) NSInteger hh, mm, ss;
@end

@implementation ScheduleVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"定时启动";
    self.view.backgroundColor = [Theme paper];

    NSDate *d = self.initialDate ?: [NSDate date];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *c = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:d];
    _hh = c.hour;
    _mm = c.minute;
    _ss = 0;

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"取消" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(onCancel)];

    UILabel *tip = [[UILabel alloc] init];
    tip.translatesAutoresizingMaskIntoConstraints = NO;
    tip.numberOfLines = 0;
    tip.textAlignment = NSTextAlignmentCenter;
    tip.font = [Theme meta];
    tip.textColor = [Theme secondary];
    tip.text = @"选择开售时间，到点自动开始监控\n（若今天已过，会自动顺延到明天）";
    [self.view addSubview:tip];

    _preview = [[UILabel alloc] init];
    _preview.translatesAutoresizingMaskIntoConstraints = NO;
    _preview.textAlignment = NSTextAlignmentCenter;
    _preview.font = [Theme slabHeadline];
    _preview.textColor = [Theme ink];
    [self.view addSubview:_preview];

    _picker = [[UIPickerView alloc] init];
    _picker.translatesAutoresizingMaskIntoConstraints = NO;
    _picker.dataSource = self;
    _picker.delegate = self;
    [_picker selectRow:_hh inComponent:0 animated:NO];
    [_picker selectRow:_mm inComponent:1 animated:NO];
    [self.view addSubview:_picker];

    UIButton *setBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    setBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [setBtn setTitle:@"设定定时" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:setBtn];
    [setBtn addTarget:self action:@selector(onSet) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:setBtn];

    UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [clearBtn setTitle:@"撤销已有定时" forState:UIControlStateNormal];
    [clearBtn setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    clearBtn.titleLabel.font = [Theme body];
    [clearBtn addTarget:self action:@selector(onClearTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:clearBtn];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [tip.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [tip.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [tip.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],

        [_preview.topAnchor constraintEqualToAnchor:tip.bottomAnchor constant:10],
        [_preview.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_preview.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],

        [_picker.topAnchor constraintEqualToAnchor:_preview.bottomAnchor constant:4],
        [_picker.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_picker.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [_picker.heightAnchor constraintEqualToConstant:170],

        [setBtn.topAnchor constraintEqualToAnchor:_picker.bottomAnchor constant:10],
        [setBtn.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [setBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [setBtn.heightAnchor constraintEqualToConstant:48],

        [clearBtn.topAnchor constraintEqualToAnchor:setBtn.bottomAnchor constant:10],
        [clearBtn.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
    ]];

    [self updatePreview];
}

- (void)updatePreview {
    _preview.text = [NSString stringWithFormat:@"%02ld 时 %02ld 分 %02ld 秒",
                     (long)_hh, (long)_mm, (long)_ss];
}

#pragma mark - picker
- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)pv { return 3; }

- (NSInteger)pickerView:(UIPickerView *)pv numberOfRowsInComponent:(NSInteger)comp {
    if (comp == 0) return 24;
    return 60;
}

- (NSString *)pickerView:(UIPickerView *)pv titleForRow:(NSInteger)row forComponent:(NSInteger)comp {
    if (comp == 0) return [NSString stringWithFormat:@"%02ld", (long)row];
    if (comp == 1) return [NSString stringWithFormat:@"%02ld 分", (long)row];
    return [NSString stringWithFormat:@"%02ld 秒", (long)row];
}

- (void)pickerView:(UIPickerView *)pv didSelectRow:(NSInteger)row inComponent:(NSInteger)comp {
    if (comp == 0) _hh = row;
    else if (comp == 1) _mm = row;
    else _ss = row;
    [self updatePreview];
}

#pragma mark - actions
- (void)onCancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)onClearTap {
    if (self.onClear) self.onClear();
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)onSet {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *dc = [cal components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay)
                                  fromDate:[NSDate date]];
    dc.hour = _hh;
    dc.minute = _mm;
    dc.second = _ss;
    NSDate *fire = [cal dateFromComponents:dc];
    if ([fire timeIntervalSinceNow] < 0) {
        fire = [fire dateByAddingTimeInterval:86400];
    }
    if (self.onPick) self.onPick(fire);
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
