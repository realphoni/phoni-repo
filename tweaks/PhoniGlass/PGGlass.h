#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *const PGPreferencesDomain;
FOUNDATION_EXPORT NSString *const PGPreferencesChanged;
FOUNDATION_EXPORT NSDictionary *PGDefaults(void);
FOUNDATION_EXPORT NSDictionary *PGReadSettings(void);
FOUNDATION_EXPORT CGFloat PGNumber(NSDictionary *settings, NSString *key, CGFloat low, CGFloat high);
FOUNDATION_EXPORT BOOL PGValidBounds(CGRect bounds);

typedef NS_ENUM(NSInteger, PGArea) {
    PGAreaDock, PGAreaFolderIcon, PGAreaOpenFolder, PGAreaControlCenter,
    PGAreaNotification, PGAreaLockClock
};
FOUNDATION_EXPORT NSString *PGAreaKey(PGArea area);

// Decorative only. Native controls remain responsible for all interaction.
@interface PGGlassSurface : UIView
@property(nonatomic) CGFloat glassRadius;
@property(nonatomic) BOOL pressed;
@property(nonatomic,readonly) BOOL usesLiveRefraction;
- (void)configure:(NSDictionary *)settings area:(PGArea)area addBlur:(BOOL)addBlur;
- (void)setRefractionImage:(UIImage *)image mapping:(CGAffineTransform)mapping;
@end
