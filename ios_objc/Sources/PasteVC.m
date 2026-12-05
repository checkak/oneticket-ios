//
//  PasteVC.m —— 粘贴账号数据（大输入框，便于选中删除整段）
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
    _hint.text = @"把抓包得到的 access-token / cURL 整段粘进来，或直接贴 token 本身";
    [self.view addSubview:_hint];

    _textView = [[UITextView alloc] init];
    _textView.translatesAutoresizingMaskIntoConstraints = NO;
    _textView.font = [UIFont fontWithName:@"Menlo" size:12] ?: [UIFont systemFontOfSize:12];
    _textView.textColor = [Theme ink];
    _textView.backgroundColor = [Theme pebble];
    _textView.layer.cornerRadius = 16;
    _textView.layer.cornerCurve = kCACornerCurveContinuous;
    _textView.layer.borderWidth = 1;
    _textView.layer.borderColor = [Theme hairline].CGColor;
    _textView.textContainerInset = UIEdgeInsetsMake(14, 12, 14, 12);
    _textView.delegate = self;
    _textView.text = [API shared].token.length ? [API shared].token : @"";
    [self.view addSubview:_textView];

    UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [clearBtn setTitle:@"清空输入框" forState:UIControlStateNormal];
    [Theme styleCapsuleOutline:clearBtn];
    clearBtn.layer.cornerRadius = 15;
    [clearBtn.heightAnchor constraintEqualToConstant:30].active = YES;
    [clearBtn addTarget:self action:@selector(clearText) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:clearBtn];

    UIButton *pasteBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    pasteBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [pasteBtn setTitle:@"从剪贴板粘贴" forState:UIControlStateNormal];
    [Theme styleCapsuleDark:pasteBtn];
    pasteBtn.layer.cornerRadius = 15;
    [pasteBtn.heightAnchor constraintEqualToConstant:30].active = YES;
    [pasteBtn addTarget:self action:@selector(pasteFromClipboard) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:pasteBtn];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_hint.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [_hint.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [_hint.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18],

        [_textView.topAnchor constraintEqualToAnchor:_hint.bottomAnchor constant:10],
        [_textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [_textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],

        [clearBtn.topAnchor constraintEqualToAnchor:_textView.bottomAnchor constant:12],
        [clearBtn.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],

        [pasteBtn.centerYAnchor constraintEqualToAnchor:clearBtn.centerYAnchor],
        [pasteBtn.leadingAnchor constraintEqualToAnchor:clearBtn.trailingAnchor constant:12],
        [pasteBtn.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
    ]];
    // 输入框占满剩余高度（比原来的单行 alert 大得多）
    [_textView.bottomAnchor constraintEqualToAnchor:clearBtn.topAnchor constant:-12].active = YES;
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
