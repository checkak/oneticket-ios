#import <UIKit/UIKit.h>

@interface PasteVC : UIViewController
@property (nonatomic, copy) void (^onImported)(void);
@end
