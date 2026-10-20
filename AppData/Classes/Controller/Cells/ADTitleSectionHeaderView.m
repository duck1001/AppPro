//
//  ADExpandableSectionHeaderView.m
//  AppData
//
//  Created by Fouad Raheb on 7/19/20.
//

#import "ADTitleSectionHeaderView.h"

@interface ADTitleSectionHeaderView ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *backButton;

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
    UITapGestureRecognizer *gestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(didTapHeaderView:)];
    gestureRecognizer.numberOfTapsRequired = 1;
    [self addGestureRecognizer:gestureRecognizer];
    
    UIImage *chevron = [ADHelper sfSymbol:@"chevron.left" pointSize:15];
    if (!chevron) {
        UIImage *source = [ADHelper imageNamed:@"ChevronLeft"] ?: [ADHelper imageNamed:@"ChevronDown"];
        chevron = source ? [[self makeThumbnailOfSize:CGSizeMake(10, 18) ofImage:source] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] : nil;
    }
    self.backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.backButton setImage:chevron forState:UIControlStateNormal];
    self.backButton.tintColor = [ADAppearance.sharedInstance tableHeaderTextColor];
    [self.backButton addTarget:self action:@selector(didTapBackButton:) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.backButton];
    self.backButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.backButton.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:6].active = YES;
    [self.backButton.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor].active = YES;
    [self.backButton.widthAnchor constraintEqualToConstant:44].active = YES;
    [self.backButton.heightAnchor constraintEqualToConstant:38].active = YES;
    
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];

    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:self.titleLabel];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabelTopConstraint = [self.titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:1.33];
    self.titleLabelTopConstraint.active = YES;
    self.titleLabelHeightConstraint = [self.titleLabel.heightAnchor constraintEqualToConstant:18];
    self.titleLabelHeightConstraint.active = YES;
    [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16].active = YES;
    [self.titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16].active = YES;
}

- (UIImage *)makeThumbnailOfSize:(CGSize)size ofImage:(UIImage *)image {
    UIGraphicsBeginImageContextWithOptions(size, NO, UIScreen.mainScreen.scale);
    [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
    UIImage *newThumbnail = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return newThumbnail;
}

- (void)didTapHeaderView:(UITapGestureRecognizer *)gesture {
    if (!self.backButton.hidden && self.delegate) {
        [self.delegate titleSectionHeaderViewDidTapBackButton];
    }
}

- (void)didTapBackButton:(UIButton *)sender {
    if (self.delegate) {
        [self.delegate titleSectionHeaderViewDidTapBackButton];
    }
}

- (void)configureHeaderWithTitle:(NSString *)title {
    self.backButton.hidden = YES;
    self.titleLabel.text = title;
    self.titleLabel.textAlignment = NSTextAlignmentNatural;
    self.titleLabelTopConstraint.constant = 1.33;
    self.titleLabelHeightConstraint.constant = 18;
}

- (void)configureBackHeaderWithTitle:(NSString *)title {
    self.backButton.hidden = NO;
    self.titleLabel.text = title;
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabelTopConstraint.constant = 0;
    self.titleLabelHeightConstraint.constant = 35;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    self.titleLabel.textColor = [ADAppearance.sharedInstance tableHeaderTextColor];
    self.backButton.tintColor = self.titleLabel.textColor;
}

@end
