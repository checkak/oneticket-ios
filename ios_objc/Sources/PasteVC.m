//
//  PasteVC.m —— 粘贴账号数据（半屏，输入框适度，双按钮统一样式，底部作者署名）
//
#import "PasteVC.h"
#import "API.h"
#import "Theme.h"

@interface PasteVC () <UITextViewDelegate>
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UILabel *hint;
@end

@implementation PasteVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"粘贴账号数据";
    self.view.backgroundColor = [Theme paper];

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"取消" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"保存" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(save)];

    _hint = [[UILabel alloc] init];
    _hint.translatesAutoresizingMaskIntoConstraints = NO;
    _hint.numberOfLines = 0;
    _hint.font = [Theme meta];
    _hint.textColor = [Theme secondary];
    _hint.text = @"把抓包得到的 access-token / cURL 整段粘进来，或直接贴 token";
    [self.view addSubview:_hint];

    _textView = [[UITextView alloc] init];
    _textView.translatesAutoresizingMaskIntoConstraints = NO;
    _textView.font = [UIFont fontWithName:@"Menlo" size:11] ?: [UIFont systemFontOfSize:11];
    _textView.textColor = [Theme ink];
    _textView.backgroundColor = [Theme pebble];
    _textView.layer.cornerRadius = 16;
    _textView.layer.cornerCurve = kCACornerCurveContinuous;
    _textView.layer.borderWidth = 1;
    _textView.layer.borderColor = [Theme hairline].CGColor;
    _textView.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
    _textView.delegate = self;
    _textView.text = [API shared].token.length ? [API shared].token : @"";
    [self.view addSubview:_textView];

    // 两个按钮：等宽、等高、圆角一致、同为黑底白字
    UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [clearBtn setTitle:@"清空输入框" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:clearBtn];
    clearBtn.layer.cornerRadius = 20;
    [clearBtn addTarget:self action:@selector(clearText) forControlEvents:UIControlEventTouchUpInside];

    UIButton *pasteBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [pasteBtn setTitle:@"从剪贴板粘贴" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:pasteBtn];
    pasteBtn.layer.cornerRadius = 20;
    [pasteBtn addTarget:self action:@selector(pasteFromClipboard) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *btnRow = [[UIStackView alloc] initWithArrangedSubviews:@[clearBtn, pasteBtn]];
    btnRow.translatesAutoresizingMaskIntoConstraints = NO;
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.spacing = 12;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    [btnRow.heightAnchor constraintEqualToConstant:40].active = YES;
    [self.view addSubview:btnRow];

    // 底部作者署名（与主页一致）
    UILabel *foot = [[UILabel alloc] init];
    foot.translatesAutoresizingMaskIntoConstraints = NO;
    foot.text = @"Author：不愿透露姓名的程同学@2026";
    foot.font = [UIFont systemFontOfSize:11];
    foot.textColor = [Theme tertiary];
    foot.textAlignment = NSTextAlignmentCenter;
    foot.adjustsFontSizeToFitWidth = YES;
    foot.minimumScaleFactor = 0.85;
    [self.view addSubview:foot];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_hint.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [_hint.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [_hint.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],

        // 输入框高度：约半屏的三分之一（原来占满整屏）
        [_textView.topAnchor constraintEqualToAnchor:_hint.bottomAnchor constant:10],
        [_textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [_textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [_textView.heightAnchor constraintEqualToConstant:170],

        [btnRow.topAnchor constraintEqualToAnchor:_textView.bottomAnchor constant:14],
        [btnRow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [btnRow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],

        [foot.topAnchor constraintEqualToAnchor:btnRow.bottomAnchor constant:14],
        [foot.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [foot.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
    ]];
}

- (void)clearText {
    _textView.text = @"";
}

- (void)pasteFromClipboard {
    NSString *s = [UIPasteboard generalPasteboard].string;
    if (s.length) _textView.text = s;
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    NSString *t = _textView.text ?: @"";
    if ([[API shared] importCurl:t]) {
        if (self.onImported) self.onImported();
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        _hint.text = @"没解析到 token，请确认内容包含 access-token 或直接是 JWT";
        _hint.textColor = [UIColor colorWithRed:1.0 green:0.29 blue:0.23 alpha:1.0];
    }
}

@end
