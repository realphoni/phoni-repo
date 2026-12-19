#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <stdatomic.h>
#import <math.h>
#import "PGGlass.h"
#import "PGRefraction.h"
#import "PGSceneCapture.h"
#import "PGGeometry.h"

@interface SBDockView : UIView @end
@interface SBFolderIconBackgroundView : UIView @end
@interface SBFolderBackgroundView : UIView @end
@interface CCUIContentModuleBackgroundView : UIView @end
@interface NCNotificationShortLookView : UIView
@property(nonatomic) CGFloat cornerRadius;
@end
@interface SBFWallpaperView : UIView
@property(nonatomic, readonly) UIImage *wallpaperImage;
@property(nonatomic, readonly) UIView *contentView;
@end
@interface SBWallpaperController : NSObject
+ (instancetype)sharedInstance;
@property(nonatomic, readonly) SBFWallpaperView *homescreenWallpaperView;
@property(nonatomic, readonly) SBFWallpaperView *lockscreenWallpaperView;
@property(nonatomic, readonly) SBFWallpaperView *sharedWallpaperView;
@end
@interface SBFLockScreenDateView : UIView
@property(nonatomic, readonly) CGFloat contentAlpha;
@end
@interface CCUIModularControlCenterOverlayViewController : UIViewController @end
@interface NCNotificationViewController : UIViewController @end
@interface SBDashBoardViewController : UIViewController @end
@interface SBLockScreenManager : NSObject @end
@interface PLClockView : UIView @end

static NSDictionary *PGSettings;
static NSHashTable<UIView *> *PGTracked;
static char PGAttachmentKey, PGAreaKeyStorage;
static _Atomic bool PGInstallQueued;
static char PGClockPendingKey;

static UIImageView *PGWallpaperImageView(UIView *view, NSUInteger depth, NSUInteger *budget) {
    if (!view || !*budget || depth > 4) return nil; --*budget;
    if ([view isKindOfClass:[UIImageView class]] && ((UIImageView *)view).image.CGImage) return (UIImageView *)view;
    for (UIView *child in view.subviews) { UIImageView *found = PGWallpaperImageView(child, depth + 1, budget); if (found) return found; }
    return nil;
}
static void PGSupplyWallpaper(PGGlassSurface *surface, PGArea area) {
    if(surface.usesLiveRefraction)return;
    BOOL scene = area == PGAreaControlCenter || area == PGAreaNotification;
    BOOL supported = !scene || [PGSettings[@"BackdropRefraction"] boolValue];
    if (!supported || ![PGSettings[@"Refraction"] boolValue] || NSProcessInfo.processInfo.lowPowerModeEnabled) {
        [surface setRefractionImage:nil mapping:CGAffineTransformIdentity]; return;
    }
    if (scene && !PGSceneIsLocked()) {
        UIImage *image = nil; CGAffineTransform mapping;
        if (PGSceneSource(surface,area,&image,&mapping)) [surface setRefractionImage:image mapping:mapping];
        else [surface setRefractionImage:nil mapping:CGAffineTransformIdentity];
        return;
    }
    Class cls = NSClassFromString(@"SBWallpaperController");
    SBWallpaperController *controller = [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
    BOOL lockWallpaper = area == PGAreaLockClock || scene;
    SEL selector = lockWallpaper ? @selector(lockscreenWallpaperView) : @selector(homescreenWallpaperView);
    SBFWallpaperView *wallpaper = nil;
    if ([controller respondsToSelector:selector]) wallpaper = lockWallpaper ? controller.lockscreenWallpaperView : controller.homescreenWallpaperView;
    if (!wallpaper && [controller respondsToSelector:@selector(sharedWallpaperView)]) wallpaper = controller.sharedWallpaperView;
    if (![wallpaper isKindOfClass:[UIView class]]) { [surface setRefractionImage:nil mapping:CGAffineTransformIdentity]; return; }
    UIView *content = [wallpaper respondsToSelector:@selector(contentView)] ? wallpaper.contentView : wallpaper;
    NSUInteger budget = 32; UIImageView *imageView = PGWallpaperImageView(content, 0, &budget);
    UIImage *image = imageView.image;
    if (!image && [wallpaper respondsToSelector:@selector(wallpaperImage)]) image = wallpaper.wallpaperImage;
    UIView *host = imageView ?: content;
    CGAffineTransform mapping;
    if ([image isKindOfClass:[UIImage class]] && PGImageMapping(surface, host, image, imageView ? imageView.contentMode : UIViewContentModeScaleAspectFill, &mapping))
        [surface setRefractionImage:image mapping:mapping];
    else [surface setRefractionImage:nil mapping:CGAffineTransformIdentity];
}

// Only inspect known object ivars. Unknown layouts fall back to their native appearance.
static UIView *PGField(id owner, const char *name) {
    if (!owner) return nil;
    Ivar field = class_getInstanceVariable([owner class], name);
    const char *type = field ? ivar_getTypeEncoding(field) : NULL;
    if (!type || type[0] != '@') return nil;
    id value = object_getIvar(owner, field);
    return [value isKindOfClass:[UIView class]] ? value : nil;
}

@interface PGAttachment : NSObject
@property(nonatomic) PGGlassSurface *surface;
@property(nonatomic) NSMapTable<UIView *, NSNumber *> *hiddenViews;
- (void)hideNative:(UIView *)view;
- (void)restore;
@end
@implementation PGAttachment
- (instancetype)init {
    if ((self = [super init])) { _surface = [[PGGlassSurface alloc] initWithFrame:CGRectZero]; _hiddenViews = [NSMapTable weakToStrongObjectsMapTable]; }
    return self;
}
- (void)hideNative:(UIView *)view {
    if (!view) return;
    if (![self.hiddenViews objectForKey:view]) [self.hiddenViews setObject:@(view.hidden) forKey:view];
    view.hidden = YES;
}
- (void)restore {
    for (UIView *view in self.hiddenViews.keyEnumerator.allObjects) view.hidden = [self.hiddenViews objectForKey:view].boolValue;
    [self.hiddenViews removeAllObjects]; [self.surface removeFromSuperview];
}
@end

static BOOL PGEnabled(PGArea area) {
    return [PGSettings[@"Enabled"] boolValue] && [PGSettings[PGAreaKey(area)] boolValue] && !UIAccessibilityIsReduceTransparencyEnabled();
}
static void PGRemove(UIView *owner) {
    PGAttachment *attachment = objc_getAssociatedObject(owner, &PGAttachmentKey);
    [attachment restore]; objc_setAssociatedObject(owner, &PGAttachmentKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static PGAttachment *PGApply(UIView *owner, UIView *host, PGArea area, CGRect frame, CGFloat radius, BOOL blur, BOOL behindContent) {
    [PGTracked addObject:owner];
    objc_setAssociatedObject(owner, &PGAreaKeyStorage, @(area), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if ([host isKindOfClass:[UIVisualEffectView class]]) { host = ((UIVisualEffectView *)host).contentView; frame = host.bounds; }
    if (!PGEnabled(area) || !host || !PGValidBounds(frame)) { PGRemove(owner); return nil; }
    PGAttachment *attachment = objc_getAssociatedObject(owner, &PGAttachmentKey);
    if (!attachment) {
        attachment = [PGAttachment new]; objc_setAssociatedObject(owner, &PGAttachmentKey, attachment, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    PGGlassSurface *surface = attachment.surface;
    if (surface.superview != host) {
        [surface removeFromSuperview];
        if (behindContent) [host insertSubview:surface atIndex:0]; else [host addSubview:surface];
    }
    if (behindContent && host.subviews.firstObject != surface) [host insertSubview:surface atIndex:0];
    else if (!behindContent && host.subviews.lastObject != surface) [host bringSubviewToFront:surface];
    surface.frame = frame; surface.glassRadius = radius;
    [surface configure:PGSettings area:area addBlur:blur];
    PGSupplyWallpaper(surface, area);
    return attachment;
}

static void PGStyleDock(SBDockView *view) {
    UIView *background = PGField(view, "_backgroundView");
    CGRect frame = background && background.superview ? [background convertRect:background.bounds toView:view] : CGRectZero;
    CGFloat inset = PGNumber(PGSettings, @"DockInset", 0, 24);
    frame = CGRectInset(frame, inset, inset > 0 ? 5 : 0);
    PGAttachment *attachment = PGApply(view, background ? view : nil, PGAreaDock, frame, 28, YES, YES);
    if (attachment) {
        [attachment hideNative:background]; [attachment hideNative:PGField(view, "_backgroundImageView")];
        attachment.surface.alpha = background.alpha;
    }
}
static void PGStyleFolderIcon(UIView *view) {
    // This class is the folder tile's backdrop, not its miniature icon grid.
    PGApply(view, view, PGAreaFolderIcon, view.bounds, 13, NO, NO);
}
static void PGStyleOpenFolder(UIView *view) {
    PGApply(view, view, PGAreaOpenFolder, view.bounds, 38, NO, NO);
}
static void PGStyleControlCenter(UIView *view) {
    // Decorate the module's background, so slider tracks, symbols and selected colors stay native.
    PGApply(view, view, PGAreaControlCenter, view.bounds, 19, NO, NO);
}
static void PGStyleNotification(NCNotificationShortLookView *view) {
    UIView *background = PGField(view, "_backgroundView");
    CGFloat radius = [view respondsToSelector:@selector(cornerRadius)] ? view.cornerRadius : 13;
    if (!(radius > 0) || !isfinite(radius)) radius = 13;
    PGApply(view, background, PGAreaNotification, background.bounds, radius, NO, NO);
}
static BOOL PGPhoniLockFrame(SBFLockScreenDateView *view,CGRect *frame,CGFloat *alpha) {
    Class cls=NSClassFromString(@"PLClockView");if(!cls)return NO;
    for(UIView *overlay in view.subviews){
        if(![overlay isKindOfClass:cls]||overlay.hidden)continue;
        PGClockRect rectangles[8];size_t count=0;CGFloat visibility=0;
        for(UIView *child in overlay.subviews){
            if(![child isKindOfClass:UILabel.class]||child.hidden||count>=8)continue;
            UILabel *label=(UILabel *)child;if(!label.text.length||!PGValidBounds(label.bounds))continue;
            UIFont *font=label.font?:[UIFont systemFontOfSize:17];
            CGSize measured=[label.text sizeWithAttributes:@{NSFontAttributeName:font}];
            CGFloat width=MIN(label.bounds.size.width,ceil(measured.width)),height=MIN(label.bounds.size.height,font.lineHeight);
            CGFloat x=CGRectGetMinX(label.bounds);
            if(label.textAlignment==NSTextAlignmentCenter)x+=(label.bounds.size.width-width)/2;
            else if(label.textAlignment==NSTextAlignmentRight)x+=label.bounds.size.width-width;
            CGRect r=[view convertRect:CGRectMake(x,CGRectGetMinY(label.bounds)+(label.bounds.size.height-height)/2,width,height) fromView:label];
            rectangles[count++]=(PGClockRect){r.origin.x-view.bounds.origin.x,r.origin.y-view.bounds.origin.y,r.size.width,r.size.height};
            if(isfinite(label.alpha))visibility=MAX(visibility,label.alpha);
        }
        PGClockRect result;*frame=CGRectZero;
        if(PGClockPanel(rectangles,count,view.bounds.size.width,view.bounds.size.height,&result))
            *frame=CGRectMake(result.x+view.bounds.origin.x,result.y+view.bounds.origin.y,result.width,result.height);
        *alpha=MAX(0,MIN(1,visibility));return YES;
    }return NO;
}
static void PGStyleClock(SBFLockScreenDateView *view) {
    CGRect frame = CGRectInset(view.bounds, 16, 0);
    CGFloat phoniAlpha=1;BOOL phoniLock=PGPhoniLockFrame(view,&frame,&phoniAlpha);
    if (!phoniLock&&frame.size.height < 60) frame = CGRectZero;
    PGAttachment *attachment = PGApply(view, view, PGAreaLockClock, frame, 28, YES, YES);
    // Follow the system's clock fades; never replace time/date labels or authentication views.
    if (attachment) {
        CGFloat alpha = phoniLock?phoniAlpha:([view respondsToSelector:@selector(contentAlpha)] ? view.contentAlpha : 1);
        attachment.surface.alpha = isfinite(alpha) ? MAX(0, MIN(1, alpha)) : 1;
    }
}
static void PGScheduleClockUpdate(UIView *overlay) {
    UIView *view=overlay.superview;Class cls=NSClassFromString(@"SBFLockScreenDateView");
    if(!cls||![view isKindOfClass:cls]||[objc_getAssociatedObject(view,&PGClockPendingKey)boolValue])return;
    objc_setAssociatedObject(view,&PGClockPendingKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weak=view;
    dispatch_async(dispatch_get_main_queue(),^{UIView *clock=weak;if(!clock)return;
        objc_setAssociatedObject(clock,&PGClockPendingKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        PGStyleClock((SBFLockScreenDateView *)clock);
    });
}
static void PGClearCapturedSurfaces(void) {
    for (UIView *view in PGTracked.allObjects) {
        NSNumber *kind = objc_getAssociatedObject(view,&PGAreaKeyStorage);
        if (kind && (kind.integerValue == PGAreaControlCenter || kind.integerValue == PGAreaNotification)) {
            PGAttachment *attachment = objc_getAssociatedObject(view,&PGAttachmentKey);
            [attachment.surface setRefractionImage:nil mapping:CGAffineTransformIdentity];
        }
    }
}
static void PGRefreshAll(void) {
    PGSettings = PGReadSettings();
    PGSceneConfigure(PGSettings, ^{ PGClearCapturedSurfaces(); }, ^{
        dispatch_async(dispatch_get_main_queue(), ^{ PGRefreshAll(); });
    });
    for (UIView *view in PGTracked.allObjects) {
        NSNumber *kind = objc_getAssociatedObject(view, &PGAreaKeyStorage); if (!kind) continue;
        switch ((PGArea)kind.integerValue) {
            case PGAreaDock: PGStyleDock((SBDockView *)view); break;
            case PGAreaFolderIcon: PGStyleFolderIcon(view); break;
            case PGAreaOpenFolder: PGStyleOpenFolder(view); break;
            case PGAreaControlCenter: PGStyleControlCenter(view); break;
            case PGAreaNotification: PGStyleNotification((NCNotificationShortLookView *)view); break;
            case PGAreaLockClock: PGStyleClock((SBFLockScreenDateView *)view); break;
        }
    }
}
static void PGReload(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{ PGRefreshAll(); });
}

%group PGDockHooks
%hook SBDockView
- (void)layoutSubviews { %orig; PGStyleDock(self); }
- (void)setBackgroundAlpha:(CGFloat)alpha {
    %orig;
    PGAttachment *attachment = objc_getAssociatedObject(self, &PGAttachmentKey); attachment.surface.alpha = alpha;
}
%end
%end
%group PGFolderIconHooks
%hook SBFolderIconBackgroundView
- (void)layoutSubviews { %orig; PGStyleFolderIcon(self); }
%end
%end
%group PGOpenFolderHooks
%hook SBFolderBackgroundView
- (void)layoutSubviews { %orig; PGStyleOpenFolder(self); }
%end
%end
%group PGControlCenterHooks
%hook CCUIContentModuleBackgroundView
- (void)layoutSubviews { %orig; PGStyleControlCenter(self); }
%end
%end
%group PGNotificationHooks
%hook NCNotificationShortLookView
- (void)layoutSubviews { %orig; PGStyleNotification(self); }
- (void)setBackgroundView:(UIView *)view { %orig; PGStyleNotification(self); }
- (void)setHighlighted:(BOOL)highlighted {
    %orig;
    PGAttachment *attachment = objc_getAssociatedObject(self, &PGAttachmentKey); attachment.surface.pressed = highlighted;
}
%end
%end
%group PGClockHooks
%hook SBFLockScreenDateView
- (void)layoutSubviews { %orig; PGStyleClock(self); }
- (void)_updateLabelAlpha { %orig; PGStyleClock(self); }
%end
%end
%group PGWallpaperHooks
%hook SBWallpaperController
- (void)_handleWallpaperChangedForVariant:(long long)variant {
    %orig; dispatch_async(dispatch_get_main_queue(), ^{ PGRefreshAll(); });
}
%end
%end
%group PGPhoniLockHooks
%hook PLClockView
- (void)renderPreferences:(NSDictionary *)settings date:(NSDate *)date systemSubtitleVisible:(BOOL)visible {
    %orig;PGScheduleClockUpdate(self);
}
- (void)setHidden:(BOOL)hidden {
    BOOL changed=self.hidden!=hidden;%orig;if(changed)PGScheduleClockUpdate(self);
}
%end
%end

%group PGPresentationHooks
%hook CCUIModularControlCenterOverlayViewController
- (id)_beginPresentationAnimated:(BOOL)animated interactive:(BOOL)interactive {
    PGSceneBegin(self,PGAreaControlCenter); return %orig;
}
- (void)beginPresentationWithLocation:(CGPoint)location translation:(CGPoint)translation velocity:(CGPoint)velocity {
    PGSceneBegin(self,PGAreaControlCenter); %orig;
}
- (void)viewDidAppear:(BOOL)animated { %orig; dispatch_async(dispatch_get_main_queue(), ^{ PGRefreshAll(); }); }
- (void)viewDidDisappear:(BOOL)animated { %orig; PGSceneEnd(self); }
- (void)_endDismissalWithUUID:(id)uuid animated:(BOOL)animated success:(BOOL)success {
    %orig; if (success) PGSceneEnd(self);
}
- (void)_endPresentationWithUUID:(id)uuid success:(BOOL)success {
    %orig; if (!success) PGSceneEnd(self);
}
- (void)cancelPresentationWithLocation:(CGPoint)location translation:(CGPoint)translation velocity:(CGPoint)velocity {
    %orig; PGSceneEnd(self);
}
%end
%end
%group PGNotificationPresentationHooks
%hook NCNotificationViewController
- (void)viewWillAppear:(BOOL)animated { PGSceneBegin(self,PGAreaNotification); %orig; }
- (void)viewDidAppear:(BOOL)animated { %orig; dispatch_async(dispatch_get_main_queue(), ^{ PGRefreshAll(); }); }
- (void)viewDidDisappear:(BOOL)animated { %orig; PGSceneEnd(self); }
%end
%end
%group PGDashboardPresentationHooks
%hook SBDashBoardViewController
- (void)viewWillAppear:(BOOL)animated { PGSceneBegin(self,PGAreaNotification); %orig; }
- (void)viewDidDisappear:(BOOL)animated { %orig; PGSceneEnd(self); }
%end
%end
%group PGLockObservationHooks
%hook SBLockScreenManager
- (void)_reallySetUILocked:(BOOL)locked {
    if (locked) PGSceneLockChanged(YES);
    %orig;
    if (!locked) PGSceneLockChanged(NO);
}
- (void)_setUILocked:(BOOL)locked {
    if (locked) PGSceneLockChanged(YES);
    %orig;
    if (!locked) PGSceneLockChanged(NO);
}
- (void)lockUIFromSource:(int)source withOptions:(id)options {
    PGSceneLockChanged(YES); %orig;
}
- (void)lockUIFromSource:(int)source withOptions:(id)options completion:(id)completion {
    PGSceneLockChanged(YES); %orig;
}
%end
%end

static void PGInstallHooks(void) {
    // Some SpringBoard frameworks load lazily. Initialize each group only after its class exists.
    static BOOL dock, folderIcon, openFolder, controlCenter, notification, clock, wallpaper;
    static BOOL presentation, notificationPresentation, dashboardPresentation, lockObservation;
    static BOOL phoniLock;
    if (!dock && NSClassFromString(@"SBDockView")) { %init(PGDockHooks); dock = YES; }
    if (!folderIcon && NSClassFromString(@"SBFolderIconBackgroundView")) { %init(PGFolderIconHooks); folderIcon = YES; }
    if (!openFolder && NSClassFromString(@"SBFolderBackgroundView")) { %init(PGOpenFolderHooks); openFolder = YES; }
    if (!controlCenter && NSClassFromString(@"CCUIContentModuleBackgroundView")) { %init(PGControlCenterHooks); controlCenter = YES; }
    if (!notification && NSClassFromString(@"NCNotificationShortLookView")) { %init(PGNotificationHooks); notification = YES; }
    if (!clock && NSClassFromString(@"SBFLockScreenDateView")) { %init(PGClockHooks); clock = YES; }
    if (!wallpaper && NSClassFromString(@"SBWallpaperController")) { %init(PGWallpaperHooks); wallpaper = YES; }
    if (!presentation && NSClassFromString(@"CCUIModularControlCenterOverlayViewController")) { %init(PGPresentationHooks); presentation = YES; }
    if (!notificationPresentation && NSClassFromString(@"NCNotificationViewController")) { %init(PGNotificationPresentationHooks); notificationPresentation = YES; }
    if (!dashboardPresentation && NSClassFromString(@"SBDashBoardViewController")) { %init(PGDashboardPresentationHooks); dashboardPresentation = YES; }
    if (!lockObservation && NSClassFromString(@"SBLockScreenManager")) { %init(PGLockObservationHooks); lockObservation = YES; }
    if(!phoniLock&&NSClassFromString(@"PLClockView")){%init(PGPhoniLockHooks);phoniLock=YES;}
}
static void PGImageAdded(const struct mach_header *header, intptr_t slide) {
    (void)header; (void)slide;
    if (atomic_exchange(&PGInstallQueued, true)) return;
    dispatch_async(dispatch_get_main_queue(), ^{ atomic_store(&PGInstallQueued, false); PGInstallHooks(); });
}
%ctor {
    @autoreleasepool {
        if ([NSProcessInfo processInfo].operatingSystemVersion.majorVersion != 12) return;
        PGSettings = PGReadSettings(); PGTracked = [NSHashTable weakObjectsHashTable]; atomic_init(&PGInstallQueued, false);
        dispatch_async(dispatch_get_main_queue(), ^{
            PGRefreshAll();
            PGInstallHooks();
            [[NSNotificationCenter defaultCenter] addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *note) { PGRefreshAll(); }];
            [[NSNotificationCenter defaultCenter] addObserverForName:NSProcessInfoPowerStateDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *note) { PGRefreshAll(); }];
        });
        _dyld_register_func_for_add_image(PGImageAdded);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, PGReload,
            (__bridge CFStringRef)PGPreferencesChanged, NULL, CFNotificationSuspensionBehaviorCoalesce);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,PGReload,
            CFSTR("com.phoni.phonilock/changed"),NULL,CFNotificationSuspensionBehaviorCoalesce);
    }
}
