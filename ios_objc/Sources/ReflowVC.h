#import <UIKit/UIKit.h>

@interface ReflowVC : UIViewController
@property (nonatomic, copy) NSString *showId;
@property (nonatomic, copy) NSString *sessionId;
@property (nonatomic, copy) NSString *showName;
@property (nonatomic, copy) NSString *sessionName;
@property (nonatomic, strong) NSArray *audienceIds;   // 已选观演人 id
@property (nonatomic, assign) NSInteger planCount;
@property (nonatomic, copy) NSString *summaryHead;    // 摘要前半（黑）
@property (nonatomic, copy) NSString *summaryPrice;   // 摘要尾部（红）
@end
