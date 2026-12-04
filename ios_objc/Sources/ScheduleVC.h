#import <UIKit/UIKit.h>

@interface ScheduleVC : UIViewController
@property (nonatomic, strong) NSDate *initialDate;
@property (nonatomic, copy) void (^onPick)(NSDate *fire);
@property (nonatomic, copy) void (^onClear)(void);
@end
