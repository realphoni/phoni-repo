#import <UIKit/UIKit.h>
FOUNDATION_EXPORT BOOL PGLiveRefractionAvailable(void);

@interface PGLiveRefractionView : UIView
- (void)configureRadius:(CGFloat)radius amount:(CGFloat)amount band:(CGFloat)band bodyOpacity:(CGFloat)bodyOpacity;
@end
