//
//  ADPreferenceBrowserViewController.h
//  App Pro
//
//  偏好文件浏览 / 编辑：
//  列出 App 数据容器 Library/Preferences 下的 plist，支持查看、修改、删除、新增键值，
//  修改前自动备份原 plist 到 /var/mobile/Documents/AppPro/PreferenceBackups。
//

#import <UIKit/UIKit.h>
#import "ADAppData.h"

@interface ADPreferenceBrowserViewController : UITableViewController

- (instancetype)initWithAppData:(ADAppData *)appData;

@end
