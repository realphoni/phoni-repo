#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../PGGlass.h"
#import "../PGRefraction.h"

@interface PGRootListController : PSListController
@property(nonatomic) PGGlassSurface *preview;
@property(nonatomic) UIImageView *previewBackground;
@property(nonatomic) UISegmentedControl *previewSelector;
@end
@implementation PGRootListController
- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self]; return _specifiers;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"PhoniGlass";
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 230)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth; header.clipsToBounds = YES;
    header.backgroundColor = [UIColor colorWithRed:0.12 green:0.29 blue:0.31 alpha:1];
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(400, 200), YES, 1);
    [[UIColor colorWithRed:0.10 green:0.28 blue:0.60 alpha:1] setFill]; UIRectFill(CGRectMake(0, 0, 400, 200));
    [[UIColor colorWithRed:0.20 green:0.70 blue:0.50 alpha:1] setFill]; UIRectFill(CGRectMake(200, 0, 200, 200));
    [[UIColor colorWithWhite:1 alpha:0.6] setFill];
    for (NSInteger x = 0; x < 400; x += 20) UIRectFill(CGRectMake(x, 0, 1, 200));
    for (NSInteger y = 0; y < 200; y += 20) UIRectFill(CGRectMake(0, y, 400, 1));
    UIImage *background = UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext();
    self.previewBackground = [[UIImageView alloc] initWithImage:background]; self.previewBackground.frame = header.bounds;
    self.previewBackground.contentMode = UIViewContentModeScaleToFill;
    self.previewBackground.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [header addSubview:self.previewBackground];
    self.preview = [[PGGlassSurface alloc] initWithFrame:CGRectMake(30, 30, header.bounds.size.width - 60, 110)];
    self.preview.autoresizingMask = UIViewAutoresizingFlexibleWidth; self.preview.glassRadius = 28;
    [header addSubview:self.preview];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(45, 50, header.bounds.size.width - 90, 30)];
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth; title.text = @"a little glass for iOS 12 :)";
    title.adjustsFontSizeToFitWidth = YES; title.minimumScaleFactor = 0.65; title.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    title.textColor = [UIColor whiteColor]; [header addSubview:title];
    UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(45, 88, header.bounds.size.width - 90, 24)];
    subtitle.autoresizingMask = UIViewAutoresizingFlexibleWidth; subtitle.text = @"PhoniGlass · material preview";
    subtitle.font = [UIFont systemFontOfSize:12]; subtitle.textColor = [UIColor colorWithWhite:1 alpha:0.8]; [header addSubview:subtitle];
    self.previewSelector = [[UISegmentedControl alloc] initWithItems:@[@"Dock", @"Clock panel"]];
    self.previewSelector.frame = CGRectMake(30, 151, header.bounds.size.width - 60, 28);
    self.previewSelector.autoresizingMask = UIViewAutoresizingFlexibleWidth; self.previewSelector.tintColor = [UIColor whiteColor];
    self.previewSelector.selectedSegmentIndex = 0;
    [self.previewSelector addTarget:self action:@selector(previewChanged:) forControlEvents:UIControlEventValueChanged]; [header addSubview:self.previewSelector];
    UILabel *caption = [[UILabel alloc] initWithFrame:CGRectMake(12, 193, header.bounds.size.width - 24, 20)];
    caption.autoresizingMask = UIViewAutoresizingFlexibleWidth; caption.text = @"Enable below to apply. Changes update live.";
    caption.textAlignment = NSTextAlignmentCenter; caption.font = [UIFont systemFontOfSize:11]; caption.textColor = [UIColor whiteColor]; [header addSubview:caption];
    UITableView *table = [self respondsToSelector:@selector(table)] ? [self table] : nil; table.tableHeaderView = header; [self updatePreview];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self updatePreview]; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; [self updatePreview]; }
- (void)previewChanged:(UISegmentedControl *)sender { (void)sender; [self updatePreview]; }
- (void)updatePreview {
    PGArea area = self.previewSelector.selectedSegmentIndex == 1 ? PGAreaLockClock : PGAreaDock;
    [self.preview configure:PGReadSettings() area:area addBlur:!UIAccessibilityIsReduceTransparencyEnabled()];
    CGAffineTransform mapping;
    if (PGImageMapping(self.preview, self.previewBackground, self.previewBackground.image, UIViewContentModeScaleToFill, &mapping))
        [self.preview setRefractionImage:self.previewBackground.image mapping:mapping];
}
- (id)readPreferenceValue:(PSSpecifier *)specifier {
    return PGReadSettings()[[specifier propertyForKey:@"key"]] ?: [specifier propertyForKey:@"default"];
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"]; if (!key || !value) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, (__bridge CFStringRef)PGPreferencesDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)PGPreferencesDomain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge CFStringRef)PGPreferencesChanged, NULL, NULL, YES);
    [self updatePreview];
}
- (void)resetSettings {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset PhoniGlass?" message:@"This resets your choices and turns the tweak off." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        for (NSString *key in PGDefaults()) CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, (__bridge CFStringRef)PGPreferencesDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)PGPreferencesDomain);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge CFStringRef)PGPreferencesChanged, NULL, NULL, YES);
        [self reloadSpecifiers]; [self updatePreview];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
