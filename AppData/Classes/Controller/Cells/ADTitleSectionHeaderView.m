//
//  ADTitleSectionHeaderView.m
//  AppData
//
//  Created by Fouad Raheb on 7/19/20.
//  Copyright © 2020 Fouad Raheb. All rights reserved.
//

#import "ADTitleSectionHeaderView.h"
#import "ADAppearance.h"
#import "ADHelper.h"

@interface ADTitleSectionHeaderView ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIView *backContainer;
@property (nonatomic, strong) UIImageView *backImageView;

@property (nonatomic, strong) NSLayoutConstraint *titleLabelLeadingConstraint;
@property (nonatomic, strong) NSLayoutConstraint *titleLabelHeightConstraint;
@property (nonatomic, strong) NSLayoutConstraint *titleLabelTopConstraint;
@end

@implementation ADTitleSectionHeaderView

- (instancetype)initWithReuseIdentifier:(NSString *)reuseIdentifier {
    if (self = [super initWithReuseIdentifier:reuseIdentifier]) {
        [self initialize];
    }
    return self;
}

- (void)awakeFromNib {
    [super awakeFromNib];
    [self initialize];
}

+ (NSString *)reuseIdentifier {
    return @"ADTitleSectionHeaderViewIdentifier";
}

- (void)initialize {
    if (self.titleLabel) return;

    UIImage *image = [[self.class chevronImage] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.backContainer = [[UIView alloc] init];
    self.backContainer.backgroundColor = [UIColor clearColor];
    self.backContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:self.backContainer];

    self.backImageView = [[UIImageView alloc] initWithImage:image];
    self.backImageView.contentMode = UIViewContentModeCenter;
    self.backImageView.userInteractionEnabled = NO;
    self.backImageView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.backContainer addSubview:self.backImageView];
    [self.backImageView.centerXAnchor constraintEqualToAnchor:self.backContainer.centerXAnchor].active = YES;
    [self.backImageView.centerYAnchor constraintEqualToAnchor:self.backContainer.centerYAnchor].active = YES;
    [self.backImageView.widthAnchor constraintEqualToConstant:16].active = YES;
    [self.backImageView.heightAnchor constraintEqualToConstant:20].active = YES;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(didTapBackButton:)];
    [self.backContainer addGestureRecognizer:tap];

    [self.backContainer.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:4].active = YES;
    [self.backContainer.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor].active = YES;
    [self.backContainer.widthAnchor constraintEqualToConstant:44].active = YES;
    [self.backContainer.heightAnchor constraintEqualToConstant:38].active = YES;

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.numberOfLines = 1;
    [self.contentView addSubview:self.titleLabel];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;

    self.titleLabelTopConstraint = [self.titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:1.33];
    self.titleLabelTopConstraint.active = YES;
    self.titleLabelHeightConstraint = [self.titleLabel.heightAnchor constraintEqualToConstant:18];
    self.titleLabelHeightConstraint.active = YES;
    self.titleLabelLeadingConstraint = [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16];
    self.titleLabelLeadingConstraint.active = YES;
    [self.titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16].active = YES;

    [self configureHeaderWithTitle:nil];
}

+ (UIImage *)chevronImage {
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        UIImage *source = [ADHelper imageNamed:@"ChevronLeft"] ?: [ADHelper imageNamed:@"ChevronDown"];
        if (source) {
            UIGraphicsBeginImageContextWithOptions(CGSizeMake(12, 20), NO, UIScreen.mainScreen.scale);
            [source drawInRect:CGRectMake(0, 0, 12, 20)];
            image = [UIGraphicsGetImageFromCurrentImageContext() imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            UIGraphicsEndImageContext();
        }
        if (!image) {
            // 兜底用 SF Symbol
            if (@available(iOS 13.0, *)) {
                image = [UIImage systemImageNamed:@"chevron.left"];
            }
        }
    });
    return image;
}

- (void)didTapBackButton:(UITapGestureRecognizer *)gesture {
    if (self.delegate) {
        [self.delegate titleSectionHeaderViewDidTapBackButton];
    }
}

- (void)configureHeaderWithTitle:(NSString *)title {
    self.backContainer.hidden = YES;
    self.titleLabel.text = title;
    self.titleLabel.textAlignment = NSTextAlignmentNatural;
    self.titleLabelTopConstraint.constant = 1.33;
    self.titleLabelHeightConstraint.constant = 18;
    self.titleLabelLeadingConstraint.constant = 16;
}

- (void)configureBackHeaderWithTitle:(NSString *)title {
    self.backContainer.hidden = NO;
    self.titleLabelLeadingConstraint.constant = 44;
    self.titleLabel.text = title;
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabelTopConstraint.constant = 0;
    self.titleLabelHeightConstraint.constant = 35;
}

- (void)layoutSubviews {
    [super layoutSubviews];

    self.titleLabel.textColor = [ADAppearance.sharedInstance tableHeaderTextColor];
    self.backImageView.tintColor = self.titleLabel.textColor;
}

@end
