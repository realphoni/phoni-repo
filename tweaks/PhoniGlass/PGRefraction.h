#import <UIKit/UIKit.h>

FOUNDATION_EXPORT BOOL PGImageMapping(UIView *surface, UIView *imageHost, UIImage *image,
                                     UIViewContentMode mode, CGAffineTransform *mapping);

@interface PGRefractionView : UIImageView
- (void)useImage:(UIImage *)image mapping:(CGAffineTransform)mapping radius:(CGFloat)radius
          amount:(CGFloat)amount band:(CGFloat)band;
- (void)clearRefraction;
@end
