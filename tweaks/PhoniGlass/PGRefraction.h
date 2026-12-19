#import <UIKit/UIKit.h>

FOUNDATION_EXPORT BOOL PGImageMapping(UIView *surface, UIView *imageHost, UIImage *image,
                                     UIViewContentMode mode, CGAffineTransform *mapping);
FOUNDATION_EXPORT void PGPurgeRefractionCaches(void);

@interface PGRefractionView : UIImageView
- (void)useImage:(UIImage *)image mapping:(CGAffineTransform)mapping radius:(CGFloat)radius
          amount:(CGFloat)amount band:(CGFloat)band bodyOpacity:(CGFloat)bodyOpacity;
- (void)clearRefraction;
@end
