//
//  ADDowngradeViewController.h
//  App Pro
//
//  版本历史 / 降级面板
//

#import <UIKit/UIKit.h>
#import "ADAppData.h"

@interface ADDowngradeViewController : UITableViewController

- (instancetype)initWithAppData:(ADAppData *)appData;

@end
