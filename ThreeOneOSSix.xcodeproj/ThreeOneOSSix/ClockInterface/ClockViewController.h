#import <UIKit/UIKit.h>

@interface ClockViewController : UITabBarController
+ (instancetype)makeRootController;
@property (nonatomic, copy, nullable) void (^onContinue)(void);
@end
