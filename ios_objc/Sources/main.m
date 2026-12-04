//
//  main.m —— 壹票达助手（ObjC/UIKit 版，供 theos-style 裸编译）
//  直接以 RootVC 为根（不套 UINavigationController），去掉顶部黑条约 44pt
//
#import <UIKit/UIKit.h>
#import "RootVC.h"
#import "Theme.h"

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    RootVC *vc = [[RootVC alloc] init];
    self.window.rootViewController = vc;
    self.window.backgroundColor = [Theme paper];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, @"AppDelegate");
    }
}
