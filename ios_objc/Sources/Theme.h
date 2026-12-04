//
//  Theme.h —— Basalt Period 设计 Token（唯一来源，改这里全 App 生效）
//  依据 DESIGN.md：雾灰纸面 / 白色鹅卵石卡片 / 一块玄武岩深色板 / 少量淡彩徽章
//
#import <UIKit/UIKit.h>

@interface Theme : NSObject

// ---- 颜色 ----
+ (UIColor *)paper;          // #EEEFEF 页面底色
+ (UIColor *)pebble;         // #FFFFFF 卡片
+ (UIColor *)chip;           // #EDEEEE 卡内小填充
+ (UIColor *)hairline;       // #E2E3E3 1pt 分隔线
+ (UIColor *)outline;        // #D6D8D8 描边
+ (UIColor *)ink;            // #161718 主文字
+ (UIColor *)text;           // #3A3C3E 正文
+ (UIColor *)secondary;      // #7C7F81 次要
+ (UIColor *)tertiary;       // #B4B7B8 辅助
+ (UIColor *)basaltTop;      // #030303
+ (UIColor *)basaltMid;      // #161718
+ (UIColor *)basaltLow;      // #3A3B3C
+ (UIColor *)badgeLavender;  // #B49BE6
+ (UIColor *)badgeSand;      // #E8DAC2
+ (UIColor *)badgeSage;      // #BDD0C2
+ (UIColor *)badgeMist;      // #CAD6E2
+ (UIColor *)runningBlue;    // #3B2ECC 运行中按钮色

// ---- 字号 ----
+ (UIFont *)display;        // 40 bold，页面大标题（中文用「。」收尾）
+ (UIFont *)slabHeadline;   // 26 bold，深色板标题
+ (UIFont *)sectionHead;    // 18 bold，段落标题
+ (UIFont *)cardTitle;      // 16 bold
+ (UIFont *)itemTitle;      // 15 semibold
+ (UIFont *)body;           // 14 regular
+ (UIFont *)meta;           // 12 regular
+ (UIFont *)eyebrow;        // 11 semibold，字距 2.4（大写/中文小标签）
+ (UIFont *)mono;           // 10 等宽（日志）

// ---- 尺寸 ----
+ (CGFloat)pageMargin;      // 16
+ (CGFloat)cardGap;         // 12
+ (CGFloat)cardPadding;     // 20
+ (CGFloat)radiusCard;      // 28
+ (CGFloat)radiusPanel;     // 22
+ (CGFloat)radiusRow;       // 18
+ (CGFloat)radiusPill;      // 999

// ---- 组件 ----
+ (void)stylePebble:(UIView *)v;                    // 白卡：圆角28、1pt hairline
+ (void)styleCapsuleDark:(UIButton *)b;             // 黑底白字胶囊
+ (void)styleCapsuleLight:(UIButton *)b;            // 白底黑字胶囊（用于深色板）
+ (void)styleCapsuleOutline:(UIButton *)b;          // 描边胶囊
+ (void)addBasaltGradient:(UIView *)v;              // 对角玄武岩渐变
+ (UILabel *)eyebrowLabel:(NSString *)text;         // 小标签

@end
