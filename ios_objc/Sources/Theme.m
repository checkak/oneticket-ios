#import "Theme.h"

@implementation Theme

+ (UIColor *)hex:(NSInteger)v {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1.0];
}

+ (UIColor *)paper { return [self hex:0xEEEFEF]; }
+ (UIColor *)pebble { return [self hex:0xFFFFFF]; }
+ (UIColor *)chip { return [self hex:0xEDEEEE]; }
+ (UIColor *)hairline { return [self hex:0xE2E3E3]; }
+ (UIColor *)outline { return [self hex:0xD6D8D8]; }
+ (UIColor *)ink { return [self hex:0x161718]; }
+ (UIColor *)text { return [self hex:0x3A3C3E]; }
+ (UIColor *)secondary { return [self hex:0x7C7F81]; }
+ (UIColor *)tertiary { return [self hex:0xB4B7B8]; }
+ (UIColor *)basaltTop { return [self hex:0x030303]; }
+ (UIColor *)basaltMid { return [self hex:0x161718]; }
+ (UIColor *)basaltLow { return [self hex:0x3A3B3C]; }
+ (UIColor *)badgeLavender { return [self hex:0xB49BE6]; }
+ (UIColor *)badgeSand { return [self hex:0xE8DAC2]; }
+ (UIColor *)badgeSage { return [self hex:0xBDD0C2]; }
+ (UIColor *)badgeMist { return [self hex:0xCAD6E2]; }
+ (UIColor *)runningBlue { return [self hex:0x3B2ECC]; }

+ (UIFont *)display { return [UIFont systemFontOfSize:38 weight:UIFontWeightBold]; }
+ (UIFont *)slabHeadline { return [UIFont systemFontOfSize:25 weight:UIFontWeightBold]; }
+ (UIFont *)sectionHead { return [UIFont systemFontOfSize:18 weight:UIFontWeightBold]; }
+ (UIFont *)cardTitle { return [UIFont systemFontOfSize:16 weight:UIFontWeightBold]; }
+ (UIFont *)itemTitle { return [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; }
+ (UIFont *)body { return [UIFont systemFontOfSize:14 weight:UIFontWeightRegular]; }
+ (UIFont *)meta { return [UIFont systemFontOfSize:12 weight:UIFontWeightRegular]; }
+ (UIFont *)eyebrow {
    UIFont *f = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    return f;
}
+ (UIFont *)mono { return [UIFont fontWithName:@"Menlo" size:10] ?: [UIFont systemFontOfSize:10]; }

+ (CGFloat)pageMargin { return 16; }
+ (CGFloat)cardGap { return 12; }
+ (CGFloat)cardPadding { return 20; }
+ (CGFloat)radiusCard { return 28; }
+ (CGFloat)radiusPanel { return 22; }
+ (CGFloat)radiusRow { return 18; }
+ (CGFloat)radiusPill { return 999; }

+ (void)stylePebble:(UIView *)v {
    v.backgroundColor = [self pebble];
    v.layer.cornerRadius = [self radiusCard];
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.layer.borderWidth = 1;
    v.layer.borderColor = [self hairline].CGColor;
    v.layer.masksToBounds = YES;
}

+ (void)styleCapsuleDark:(UIButton *)b {
    b.backgroundColor = [self ink];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    b.layer.cornerRadius = 22;      // 高度 44 → 真胶囊
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.contentEdgeInsets = UIEdgeInsetsMake(11, 22, 11, 22);
}

+ (void)styleCapsuleLight:(UIButton *)b {
    b.backgroundColor = [UIColor colorWithWhite:0.97 alpha:1];
    [b setTitleColor:[self ink] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    b.layer.cornerRadius = 22;      // 高度 44 → 真胶囊
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.contentEdgeInsets = UIEdgeInsetsMake(11, 22, 11, 22);
}

+ (void)styleCapsuleOutline:(UIButton *)b {
    b.backgroundColor = [UIColor clearColor];
    [b setTitleColor:[self text] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    b.layer.cornerRadius = 15;      // 高度 30 → 真胶囊
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.borderWidth = 1;
    b.layer.borderColor = [self outline].CGColor;
    b.contentEdgeInsets = UIEdgeInsetsMake(7, 14, 7, 14);
}

+ (void)addBasaltGradient:(UIView *)v {
    // 兜底底色：即使渐变层还没铺上，也不会露出浅色背景导致白字看不见
    v.backgroundColor = [self basaltMid];
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[(id)[self basaltTop].CGColor,
                 (id)[self basaltMid].CGColor,
                 (id)[self basaltLow].CGColor];
    g.startPoint = CGPointMake(1, 0);
    g.endPoint = CGPointMake(0, 1);
    g.frame = v.bounds;
    g.name = @"basalt";
    [v.layer insertSublayer:g atIndex:0];
    v.layer.cornerRadius = 30;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.layer.masksToBounds = YES;
}

+ (UILabel *)eyebrowLabel:(NSString *)text {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = [self eyebrow];
    l.textColor = [self secondary];
    l.attributedText = [[NSAttributedString alloc] initWithString:text attributes:@{
        NSFontAttributeName: [self eyebrow],
        NSForegroundColorAttributeName: [self secondary],
        NSKernAttributeName: @2.4
    }];
    return l;
}

@end
