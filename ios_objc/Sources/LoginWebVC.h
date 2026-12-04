#import <UIKit/UIKit.h>

typedef void (^LoginWebDone)(NSString *token, NSString *cookie);

@interface LoginWebVC : UIViewController
@property (nonatomic, copy) LoginWebDone onDone;
@end
