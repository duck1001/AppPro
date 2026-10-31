//
//  ADMoreDataSource.h
//  AppData
//
//  Created by Fouad Raheb on 7/15/20.
//

#import <Foundation/Foundation.h>
#import "ADExpandableSectionHeaderView.h"
#import "ADTitleSectionHeaderView.h"

@class ADDataViewController;
@class ADAppData;

@interface ADMoreDataSource : NSObject <UITableViewDataSource, UITableViewDelegate, ADExpandableSectionHeaderViewDelegate, ADTitleSectionHeaderViewDelegate>

@property (nonatomic, weak) ADAppData *appData;
@property (nonatomic, weak) ADDataViewController *dataViewController;

- (instancetype)initWithAppData:(ADAppData *)data dataViewController:(ADDataViewController *)dataViewController;

@end
