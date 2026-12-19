#import <UIKit/UIKit.h>
#import "PGGlass.h"
FOUNDATION_EXPORT void PGSceneConfigure(NSDictionary *settings, void (^invalidateSurfaces)(void), void (^changed)(void));
FOUNDATION_EXPORT void PGSceneBegin(id presenter, PGArea area);
FOUNDATION_EXPORT void PGSceneEnd(id presenter);
FOUNDATION_EXPORT void PGSceneLockChanged(BOOL locked);
FOUNDATION_EXPORT BOOL PGSceneSource(UIView *surface, PGArea area, UIImage **image, CGAffineTransform *mapping);
FOUNDATION_EXPORT BOOL PGSceneIsLocked(void);
