#import <UIKit/UIKit.h>

typedef void (^LoginWebDone)(NSString *token, NSString *cookie);

@interface LoginWebVC : UIViewController
@property (nonatomic, copy) LoginWebDone onDone;
// 点「完成」时回传 hook 到的 /cyy_ 请求清单（JSON 字符串），用于定位真实私有接口
@property (nonatomic, copy) void (^onDiag)(NSString *reqJson);
@end
