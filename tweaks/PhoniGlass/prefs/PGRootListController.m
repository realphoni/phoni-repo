#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../PGGlass.h"

@interface PGRootListController : PSListController
@property(nonatomic) PGGlassSurface *preview;
@end
@implementation PGRootListController
- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self]; return _specifiers;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"PhoniGlass";
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 190)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth; header.clipsToBounds = YES;
    header.backgroundColor = [UIColor colorWithRed:0.12 green:0.29 blue:0.31 alpha:1];
    UIView *blue = [[UIView alloc] initWithFrame:CGRectMake(10, -50, 180, 260)]; blue.backgroundColor = [UIColor colorWithRed:0.12 green:0.34 blue:0.75 alpha:1];
    blue.transform = CGAffineTransformMakeRotation(0.38); [header addSubview:blue];
    UIView *mint = [[UIView alloc] initWithFrame:CGRectMake(header.bounds.size.width - 130, 55, 180, 200)];
    mint.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin; mint.layer.cornerRadius = 85;
    mint.backgroundColor = [UIColor colorWithRed:0.24 green:0.72 blue:0.51 alpha:1]; [header addSubview:mint];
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
    UILabel *caption = [[UILabel alloc] initWithFrame:CGRectMake(12, 157, header.bounds.size.width - 24, 20)];
    caption.autoresizingMask = UIViewAutoresizingFlexibleWidth; caption.text = @"Enable below to apply. Changes update live.";
    caption.textAlignment = NSTextAlignmentCenter; caption.font = [UIFont systemFontOfSize:11]; caption.textColor = [UIColor whiteColor]; [header addSubview:caption];
    UITableView *table = [self respondsToSelector:@selector(table)] ? [self table] : nil; table.tableHeaderView = header; [self updatePreview];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self updatePreview]; }
- (void)updatePreview {
    [self.preview configure:PGReadSettings() area:PGAreaLockClock addBlur:!UIAccessibilityIsReduceTransparencyEnabled()];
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
