#import "PGLiveRefraction.h"
#import "PGGeometry.h"
#import <QuartzCore/QuartzCore.h>

// Interfaces present in the iOS 12.4 runtime headers. No iOS 26 filter dependency.
@interface CABackdropLayer : CALayer
@property(nonatomic) double zoom;
@property(nonatomic) double scale;
@property(nonatomic) BOOL enabled;
@property(nonatomic,copy) NSString *groupName;
@end
@interface CAFilter : NSObject
+ (instancetype)filterWithType:(NSString *)type;
@property(nonatomic) BOOL cachesInputImage;
@end

static id PGLiveBlur(void) {
    Class cls=NSClassFromString(@"CAFilter");
    if(![cls respondsToSelector:@selector(filterWithType:)])return nil;
    @try {
        id filter=[cls filterWithType:@"gaussianBlur"];
        if(!filter)return nil;
        [filter setValue:@0.75 forKey:@"inputRadius"];
        if([filter respondsToSelector:@selector(setCachesInputImage:)])((CAFilter *)filter).cachesInputImage=NO;
        return filter;
    } @catch(__unused NSException *exception){ return nil; }
}
BOOL PGLiveRefractionAvailable(void) {
    static BOOL available;static dispatch_once_t once;
    dispatch_once(&once,^{
        Class cls=NSClassFromString(@"CABackdropLayer");
        available=cls && [cls isSubclassOfClass:[CALayer class]] &&
            [cls instancesRespondToSelector:@selector(setZoom:)] && [cls instancesRespondToSelector:@selector(setScale:)] &&
            [cls instancesRespondToSelector:@selector(setEnabled:)] && [cls instancesRespondToSelector:@selector(setGroupName:)] && PGLiveBlur()!=nil;
    });return available;
}

@interface PGLiveRefractionView ()
@property(nonatomic) CABackdropLayer *centerLayer,*edgeLayer;
@property(nonatomic) CAShapeLayer *edgeMask;
@property(nonatomic) CGFloat radius,amount,band,bodyOpacity;
@end
@implementation PGLiveRefractionView
- (instancetype)initWithFrame:(CGRect)frame {
    if(!PGLiveRefractionAvailable())return nil;
    id centerBlur=PGLiveBlur(),edgeBlur=PGLiveBlur();if(!centerBlur||!edgeBlur)return nil;
    if((self=[super initWithFrame:frame])){
        self.userInteractionEnabled=NO;self.isAccessibilityElement=NO;self.accessibilityElementsHidden=YES;
        self.opaque=NO;self.backgroundColor=UIColor.clearColor;self.clipsToBounds=YES;
        Class cls=NSClassFromString(@"CABackdropLayer");
        self.centerLayer=[cls layer];self.edgeLayer=[cls layer];
        if(!self.centerLayer||!self.edgeLayer)return nil;
        NSArray *layers=@[self.centerLayer,self.edgeLayer],*filters=@[centerBlur,edgeBlur];
        for(NSUInteger i=0;i<layers.count;++i){CABackdropLayer *layer=layers[i];
            layer.enabled=NO;layer.scale=0.5;layer.groupName=NSUUID.UUID.UUIDString;
            layer.filters=@[filters[i]];layer.masksToBounds=YES;layer.shouldRasterize=NO;
            [self.layer addSublayer:layer];
        }
        self.edgeMask=[CAShapeLayer layer];self.edgeMask.fillRule=kCAFillRuleEvenOdd;
        self.edgeMask.fillColor=UIColor.whiteColor.CGColor;self.edgeLayer.mask=self.edgeMask;
    }
    return self;
}
- (void)configureRadius:(CGFloat)radius amount:(CGFloat)amount band:(CGFloat)band bodyOpacity:(CGFloat)bodyOpacity {
    self.radius=radius;self.amount=amount;self.band=band;self.bodyOpacity=bodyOpacity;[self setNeedsLayout];
}
- (void)didMoveToWindow { [super didMoveToWindow];[self setNeedsLayout];if(!self.window){self.centerLayer.enabled=NO;self.edgeLayer.enabled=NO;} }
- (void)layoutSubviews {
    [super layoutSubviews];PGLensMetrics metrics;
    BOOL valid=PGLensGeometry(self.bounds.size.width,self.bounds.size.height,self.radius,self.band,self.amount,&metrics);
    BOOL enabled=valid&&self.window&&!self.hidden&&self.amount>0&&!UIAccessibilityIsReduceTransparencyEnabled()&&!NSProcessInfo.processInfo.lowPowerModeEnabled;
    [CATransaction begin];[CATransaction setDisableActions:YES];
    self.centerLayer.enabled=enabled&&self.bodyOpacity>0;self.edgeLayer.enabled=enabled;
    if(valid){
        self.layer.cornerRadius=metrics.radius;
        self.centerLayer.frame=self.bounds;self.edgeLayer.frame=self.bounds;self.edgeMask.frame=self.bounds;
        self.centerLayer.cornerRadius=metrics.radius;self.edgeLayer.cornerRadius=metrics.radius;
        self.centerLayer.zoom=metrics.centerZoom;self.edgeLayer.zoom=metrics.edgeZoom;
        self.centerLayer.opacity=(float)PGClampD(self.bodyOpacity,0,0.9);self.edgeLayer.opacity=0.82;
        UIBezierPath *path=[UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:metrics.radius];
        CGRect inner=CGRectInset(self.bounds,metrics.band,metrics.band);
        if(!CGRectIsEmpty(inner))[path appendPath:[UIBezierPath bezierPathWithRoundedRect:inner cornerRadius:MAX(0,metrics.radius-metrics.band)]];
        self.edgeMask.path=path.CGPath;
    }
    [CATransaction commit];
}
@end
