#import "PGSceneCapture.h"
#import "PGSnapshotPolicy.h"
#import "PGRefraction.h"
#import "PGLiveRefraction.h"
#import <dlfcn.h>

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstanceIfExists;
@property(nonatomic, readonly) BOOL isUILocked;
@property(nonatomic, readonly) BOOL isWaitingToLockUI;
@end

static NSDictionary *PGSceneSettings;
static NSMapTable<id, NSNumber *> *PGPresenters;
static PGSnapshotPolicy PGPolicy;
static BOOL PGSceneInitialized, PGLockFence, PGCapturing;
static UIImage *PGFrame;
static CGRect PGFrameBounds;
static void (^PGInvalidation)(void), (^PGSceneChanged)(void);
static NSUInteger PGPresenterCount(void) { return PGPresenters.keyEnumerator.allObjects.count; }

BOOL PGSceneIsLocked(void) {
    Class cls = NSClassFromString(@"SBLockScreenManager");
    SBLockScreenManager *manager = [cls respondsToSelector:@selector(sharedInstanceIfExists)] ? [cls sharedInstanceIfExists] : nil;
    if (!manager || ![manager respondsToSelector:@selector(isUILocked)] || ![manager respondsToSelector:@selector(isWaitingToLockUI)]) return YES;
    return PGLockFence || manager.isUILocked || manager.isWaitingToLockUI;
}
static void PGForgetFrame(void) {
    PGSnapshotInvalidate(&PGPolicy); PGFrame = nil; PGFrameBounds = CGRectZero; [PGPresenters removeAllObjects];
    if (PGInvalidation) PGInvalidation();
    PGPurgeRefractionCaches();
}
static BOOL PGCanSample(PGArea area) {
    return (area == PGAreaControlCenter || area == PGAreaNotification) &&
        [PGSceneSettings[@"Enabled"] boolValue] && [PGSceneSettings[@"Refraction"] boolValue] &&
        [PGSceneSettings[@"BackdropRefraction"] boolValue] && [PGSceneSettings[PGAreaKey(area)] boolValue] &&
        !([PGSceneSettings[@"LiveRefraction"] boolValue]&&PGLiveRefractionAvailable()) &&
        !UIAccessibilityIsReduceTransparencyEnabled() && !NSProcessInfo.processInfo.lowPowerModeEnabled && !PGSceneIsLocked();
}
static BOOL PGFrameHasPixels(UIImage *image) {
    if (!image.CGImage || image.imageOrientation != UIImageOrientationUp) return NO;
    uint8_t pixels[4*4*4] = {0}; CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels,4,4,8,16,colors,kCGBitmapByteOrder32Big|kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colors); if (!context) return NO;
    CGContextDrawImage(context,CGRectMake(0,0,4,4),image.CGImage); CGContextRelease(context);
    for (unsigned i=0;i<16;++i) if(pixels[i*4+3]>0 && (pixels[i*4]>2 || pixels[i*4+1]>2 || pixels[i*4+2]>2)) return YES;
    return NO;
}
void PGSceneConfigure(NSDictionary *settings, void (^invalidateSurfaces)(void), void (^changed)(void)) {
    if (!PGSceneInitialized) {
        PGSceneInitialized = YES; PGSnapshotInit(&PGPolicy); PGPresenters = [NSMapTable weakToStrongObjectsMapTable];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            PGForgetFrame(); if(PGSceneChanged) PGSceneChanged();
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationProtectedDataWillBecomeUnavailable object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            PGSceneLockChanged(YES);
        }];
    }
    PGSceneSettings = settings; PGInvalidation = [invalidateSurfaces copy]; PGSceneChanged = [changed copy];
    for (id presenter in PGPresenters.keyEnumerator.allObjects) {
        PGArea area = (PGArea)[PGPresenters objectForKey:presenter].integerValue;
        if (!PGCanSample(area)) [PGPresenters removeObjectForKey:presenter];
    }
    if (PGFrame && !PGPresenterCount()) PGForgetFrame();
    if ((!PGCanSample(PGAreaControlCenter) && !PGCanSample(PGAreaNotification)) && PGFrame) PGForgetFrame();
}
void PGSceneBegin(id presenter, PGArea area) {
    if (!presenter || PGCapturing || !PGCanSample(area)) return;
    PGSnapshotObserve(&PGPolicy, true);
    if ([PGPresenters objectForKey:presenter]) return;
    if (!PGPresenterCount() && PGFrame) PGForgetFrame();
    // Never sample an already-open glass panel into the next panel's source.
    if (!PGFrame && PGPresenterCount() == 0) {
        uint64_t ticket = PGSnapshotTicket(&PGPolicy);
        typedef UIImage *(*CaptureFunction)(void) __attribute__((ns_returns_retained));
        CaptureFunction capture = (CaptureFunction)dlsym(RTLD_DEFAULT, "_UICreateScreenUIImage");
        if (capture) {
            PGCapturing = YES;
            UIImage *image = nil;
            @try { image = capture(); } @catch (__unused NSException *exception) { image = nil; }
            PGCapturing = NO;
            PGSnapshotObserve(&PGPolicy, !PGSceneIsLocked());
            if (PGCanSample(area) && PGSnapshotAccept(&PGPolicy, ticket) && PGFrameHasPixels(image)) {
                PGFrame = image; PGFrameBounds = UIScreen.mainScreen.bounds;
            }
        }
    }
    [PGPresenters setObject:@(area) forKey:presenter];
    if (PGSceneChanged) PGSceneChanged();
}
void PGSceneEnd(id presenter) {
    if (![PGPresenters objectForKey:presenter]) return;
    [PGPresenters removeObjectForKey:presenter];
    if (!PGPresenterCount()) PGForgetFrame();
    if (PGSceneChanged) PGSceneChanged();
}
void PGSceneLockChanged(BOOL locked) {
    PGLockFence = locked;
    PGSnapshotObserve(&PGPolicy, !PGSceneIsLocked());
    if (locked) PGForgetFrame();
    if (PGSceneChanged) PGSceneChanged();
}
BOOL PGSceneSource(UIView *surface, PGArea area, UIImage **image, CGAffineTransform *mapping) {
    if (!PGCanSample(area) || !PGFrame || !surface.window || !image || !mapping ||
        !CGSizeEqualToSize(PGFrameBounds.size, UIScreen.mainScreen.bounds.size)) return NO;
    BOOL active = NO;
    for (id presenter in PGPresenters.keyEnumerator.allObjects) if ([PGPresenters objectForKey:presenter].integerValue == area) active = YES;
    if (!active || CGRectIsEmpty(PGFrameBounds)) return NO;
    CGPoint p[] = {CGPointZero, CGPointMake(1,0), CGPointMake(0,1)};
    for (unsigned i=0;i<3;++i) {
        CGPoint local = [surface convertPoint:p[i] toView:surface.window];
        CGPoint screen = [surface.window convertPoint:local toWindow:nil];
        p[i] = CGPointMake((screen.x-PGFrameBounds.origin.x)/PGFrameBounds.size.width, (screen.y-PGFrameBounds.origin.y)/PGFrameBounds.size.height);
    }
    *mapping = CGAffineTransformMake(p[1].x-p[0].x,p[1].y-p[0].y,p[2].x-p[0].x,p[2].y-p[0].y,p[0].x,p[0].y);
    *image = PGFrame; return YES;
}
