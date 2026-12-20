//
//  ADDowngradeViewController.h
//  App Pro
//
//  版本历史 / 降级面板：透明容器，内容用 UIAlertControllerStyleActionSheet 呈现
//

#import <UIKit/UIKit.h>
#import "ADAppData.h"

@interface ADDowngradeViewController : UIViewController

- (instancetype)initWithAppData:(ADAppData *)appData;

@end
