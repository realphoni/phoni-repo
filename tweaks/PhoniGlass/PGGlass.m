#import "PGGlass.h"
#import "PGRefraction.h"
#import "PGLiveRefraction.h"
#import <CoreFoundation/CoreFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

NSString *const PGPreferencesDomain = @"com.phoni.phoniglass";
NSString *const PGPreferencesChanged = @"com.phoni.phoniglass/changed";

NSDictionary *PGDefaults(void) {
    return @{@"Enabled": @NO, @"Dock": @YES, @"FolderIcons": @YES, @"OpenFolders": @YES,
             @"ControlCenter": @YES, @"Notifications": @YES, @"LockClock": @YES,
             @"Strength": @0.65, @"EdgeBrightness": @0.75, @"DockInset": @10,
             @"Material": @"auto", @"Blur": @YES, @"Refraction": @YES,
             @"RefractionAmount": @3.5, @"RefractionBand": @12,
             @"BackdropRefraction": @YES, @"DockFullReflection": @YES, @"DockReflectionOpacity": @0.68,
             @"LiveRefraction": @YES, @"ClockMatchesDock": @YES};
}

NSDictionary *PGReadSettings(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)PGPreferencesDomain);
    id saved = CFBridgingRelease(CFPreferencesCopyMultiple(NULL,
        (__bridge CFStringRef)PGPreferencesDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    NSMutableDictionary *settings = [PGDefaults() mutableCopy];
    if ([saved isKindOfClass:[NSDictionary class]]) for (NSString *key in PGDefaults()) {
        id value = saved[key], fallback = settings[key];
        if (([fallback isKindOfClass:[NSNumber class]] && [value isKindOfClass:[NSNumber class]]) ||
            ([fallback isKindOfClass:[NSString class]] && [value isKindOfClass:[NSString class]])) settings[key] = value;
    }
    return [settings copy];
}

CGFloat PGNumber(NSDictionary *settings, NSString *key, CGFloat low, CGFloat high) {
    id value = settings[key];
    double number = [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : [PGDefaults()[key] doubleValue];
    if (!isfinite(number)) number = [PGDefaults()[key] doubleValue];
    return MAX(low, MIN(high, number));
}
BOOL PGValidBounds(CGRect rect) {
    return !CGRectIsNull(rect) && !CGRectIsInfinite(rect) &&
        isfinite(rect.origin.x) && isfinite(rect.origin.y) && isfinite(rect.size.width) && isfinite(rect.size.height) &&
        rect.size.width >= 4 && rect.size.height >= 4 && rect.size.width <= 4096 && rect.size.height <= 4096;
}
NSString *PGAreaKey(PGArea area) {
    switch (area) {
        case PGAreaDock: return @"Dock";
        case PGAreaFolderIcon: return @"FolderIcons";
        case PGAreaOpenFolder: return @"OpenFolders";
        case PGAreaControlCenter: return @"ControlCenter";
        case PGAreaNotification: return @"Notifications";
        case PGAreaLockClock: return @"LockClock";
    }
    return @"Enabled";
}

@interface PGGlassSurface ()
@property(nonatomic) UIVisualEffectView *blurView;
@property(nonatomic) CAGradientLayer *sheen;
@property(nonatomic) CAGradientLayer *rim;
@property(nonatomic) CAShapeLayer *rimMask;
@property(nonatomic) CAShapeLayer *innerEdge;
@property(nonatomic) NSString *signature;
@property(nonatomic) NSInteger blurStyle;
@property(nonatomic) PGRefractionView *refractionView;
@property(nonatomic) UIImage *refractionImage;
@property(nonatomic) CGAffineTransform refractionMapping;
@property(nonatomic) NSDictionary *renderSettings;
@property(nonatomic) PGArea area;
@property(nonatomic) PGLiveRefractionView *liveView;
@end

@implementation PGGlassSurface
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO; self.isAccessibilityElement = NO; self.accessibilityElementsHidden = YES;
        self.backgroundColor = [UIColor clearColor]; self.opaque = NO; self.layer.masksToBounds = YES;
        _blurStyle = -1;
        _sheen = [CAGradientLayer layer];
        _sheen.opacity = 0.72;
        _sheen.startPoint = CGPointMake(0.08, 0); _sheen.endPoint = CGPointMake(0.92, 1);
        _sheen.locations = @[@0, @0.24, @0.58, @1]; [self.layer addSublayer:_sheen];
        _rim = [CAGradientLayer layer]; _rim.startPoint = CGPointMake(0.08, 0); _rim.endPoint = CGPointMake(0.92, 1);
        _rim.locations = @[@0, @0.34, @0.64, @1];
        _rimMask = [CAShapeLayer layer]; _rimMask.fillColor = [UIColor clearColor].CGColor;
        _rimMask.strokeColor = [UIColor whiteColor].CGColor; _rimMask.lineWidth = 1.15; _rim.mask = _rimMask;
        [self.layer addSublayer:_rim];
        _innerEdge = [CAShapeLayer layer]; _innerEdge.fillColor = [UIColor clearColor].CGColor;
        _innerEdge.lineWidth = 0.65; [self.layer addSublayer:_innerEdge];
    }
    return self;
}
- (void)setGlassRadius:(CGFloat)radius {
    if (!isfinite(radius)) radius = 0;
    if (_glassRadius == radius) return;
    _glassRadius = MAX(0, radius); [self setNeedsLayout];
}
- (void)configure:(NSDictionary *)settings area:(PGArea)area addBlur:(BOOL)addBlur {
    self.renderSettings = settings;
    self.area = area;
    BOOL canRefract = area != PGAreaControlCenter && area != PGAreaNotification ? YES : [settings[@"BackdropRefraction"] boolValue];
    BOOL refract = canRefract && [settings[@"Refraction"] boolValue] && !UIAccessibilityIsReduceTransparencyEnabled() && !NSProcessInfo.processInfo.lowPowerModeEnabled;
    BOOL live = refract && [settings[@"LiveRefraction"] boolValue] && PGLiveRefractionAvailable();
    if(live&&!self.liveView){self.liveView=[[PGLiveRefractionView alloc]initWithFrame:self.bounds];if(self.liveView)[self addSubview:self.liveView];}
    if(self.liveView)self.refractionImage=nil;
    if(!live&&self.liveView){[self.liveView removeFromSuperview];self.liveView=nil;}
    if (refract && !self.liveView && !self.refractionView) { self.refractionView = [[PGRefractionView alloc] initWithFrame:self.bounds]; [self addSubview:self.refractionView]; }
    if ((!refract || self.liveView) && self.refractionView) { [self.refractionView clearRefraction]; [self.refractionView removeFromSuperview]; self.refractionView = nil; self.refractionImage = nil; }
    [self setNeedsLayout];
    BOOL blur = addBlur && [settings[@"Blur"] boolValue];
    NSString *material = settings[@"Material"];
    BOOL matchClock=area==PGAreaLockClock&&[settings[@"ClockMatchesDock"]boolValue];
    UIBlurEffectStyle style = (area == PGAreaLockClock&&!matchClock) ? UIBlurEffectStyleDark : UIBlurEffectStyleExtraLight;
    if ([material isEqualToString:@"dark"]) style = UIBlurEffectStyleDark;
    else if ([material isEqualToString:@"frosted"]) style = UIBlurEffectStyleLight;
    else if ([material isEqualToString:@"clear"]) style = UIBlurEffectStyleExtraLight;
    if (blur && !self.blurView) {
        self.blurView = [[UIVisualEffectView alloc] initWithEffect:nil]; self.blurView.userInteractionEnabled = NO;
        [self insertSubview:self.blurView atIndex:0];
    }
    if (blur && self.blurStyle != style) { self.blurView.effect = [UIBlurEffect effectWithStyle:style]; self.blurStyle = style; }
    // Drop unused backdrops, rather than keep a hidden live blur around.
    if (!blur && self.blurView) { [self.blurView removeFromSuperview]; self.blurView = nil; self.blurStyle = -1; }
    CGFloat strength = PGNumber(settings, @"Strength", 0, 1), edge = PGNumber(settings, @"EdgeBrightness", 0, 1);
    BOOL fullDock = (area == PGAreaDock || matchClock) && [settings[@"DockFullReflection"] boolValue];
    NSString *signature = [NSString stringWithFormat:@"%.4f:%.4f:%ld:%d:%d:%d", strength, edge, (long)style, addBlur, blur, fullDock];
    if ([signature isEqualToString:self.signature]) return;
    self.signature = signature;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    // Very faint over existing native materials: retain their legibility and selected colors.
    CGFloat fill = addBlur ? 0.15 : 0.065;
    self.sheen.colors = @[(id)[UIColor colorWithWhite:1 alpha:fill * strength].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.018 * strength].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.045 * strength].CGColor];
    self.rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.85 * edge].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.13 * edge].CGColor,
        (id)[UIColor colorWithWhite:0 alpha:0.16 * edge].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.50 * edge].CGColor];
    self.innerEdge.strokeColor = [UIColor colorWithWhite:1 alpha:0.13 * edge].CGColor;
    if (fullDock) {
        self.sheen.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.08*strength].CGColor,
            (id)[UIColor colorWithWhite:1 alpha:0.06*strength].CGColor,
            (id)[UIColor colorWithWhite:1 alpha:0.065*strength].CGColor,
            (id)[UIColor colorWithWhite:1 alpha:0.08*strength].CGColor];
        self.rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.85*edge].CGColor,
            (id)[UIColor colorWithWhite:1 alpha:0.65*edge].CGColor,
            (id)[UIColor colorWithWhite:1 alpha:0.70*edge].CGColor,
            (id)[UIColor colorWithWhite:1 alpha:0.85*edge].CGColor];
    }
    self.backgroundColor = addBlur && !blur ? [UIColor colorWithWhite:style == UIBlurEffectStyleDark ? 0.05 : 1 alpha:0.20] : [UIColor clearColor];
    [CATransaction commit]; [self setNeedsLayout];
}
- (void)setRefractionImage:(UIImage *)image mapping:(CGAffineTransform)mapping {
    if(self.liveView){self.refractionImage=nil;return;}
    self.refractionImage = image; self.refractionMapping = mapping;
    if (!image) [self.refractionView clearRefraction];
    [self setNeedsLayout];
}
- (BOOL)usesLiveRefraction { return self.liveView!=nil; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self.superview setNeedsLayout];
}
- (void)setPressed:(BOOL)pressed {
    if (_pressed == pressed) return; _pressed = pressed;
    [CATransaction begin];
    if (UIAccessibilityIsReduceMotionEnabled()) [CATransaction setDisableActions:YES];
    else [CATransaction setAnimationDuration:0.12];
    self.sheen.opacity = pressed ? 1 : 0.72;
    [CATransaction commit];
}
- (void)layoutSubviews {
    [super layoutSubviews]; if (!PGValidBounds(self.bounds)) return;
    CGFloat radius = MIN(self.glassRadius, MIN(self.bounds.size.width, self.bounds.size.height) / 2);
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    self.layer.cornerRadius = radius; self.blurView.frame = self.bounds;
    self.refractionView.frame = self.bounds;
    BOOL full=(self.area==PGAreaDock||(self.area==PGAreaLockClock&&[self.renderSettings[@"ClockMatchesDock"]boolValue]))&&[self.renderSettings[@"DockFullReflection"]boolValue];
    CGFloat body=full?PGNumber(self.renderSettings,@"DockReflectionOpacity",0.15,0.9):0;
    self.liveView.frame=self.bounds;
    [self.liveView configureRadius:radius amount:PGNumber(self.renderSettings,@"RefractionAmount",0,8) band:PGNumber(self.renderSettings,@"RefractionBand",4,24) bodyOpacity:body];
    if (self.refractionImage) [self.refractionView useImage:self.refractionImage mapping:self.refractionMapping radius:radius
        amount:PGNumber(self.renderSettings, @"RefractionAmount", 0, 8) band:PGNumber(self.renderSettings, @"RefractionBand", 4, 24)
        bodyOpacity:body];
    self.sheen.frame = self.bounds; self.rim.frame = self.bounds; self.rimMask.frame = self.bounds;
    self.rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.65, 0.65) cornerRadius:MAX(0, radius - 0.65)].CGPath;
    self.innerEdge.frame = self.bounds;
    self.innerEdge.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 2, 2) cornerRadius:MAX(0, radius - 2)].CGPath;
    [CATransaction commit];
    // Keep refracted pixels below the specular lighting layers, above the base material.
    if (self.refractionView) [self.layer insertSublayer:self.refractionView.layer below:self.sheen];
    if(self.liveView)[self.layer insertSublayer:self.liveView.layer below:self.sheen];
}
@end
