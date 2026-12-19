#import "PGRefraction.h"
#import "PGOptics.h"
#import "PGGlass.h"
#import <math.h>

BOOL PGImageMapping(UIView *surface, UIView *host, UIImage *image, UIViewContentMode mode, CGAffineTransform *mapping) {
    if (!surface || !host || !image.CGImage || image.imageOrientation != UIImageOrientationUp || !mapping || !PGValidBounds(host.bounds)) return NO;
    CGFloat width = CGImageGetWidth(image.CGImage), height = CGImageGetHeight(image.CGImage);
    if (width <= 0 || height <= 0) return NO;
    CGRect draw = host.bounds;
    if (mode == UIViewContentModeScaleAspectFill || mode == UIViewContentModeScaleAspectFit) {
        CGFloat scale = mode == UIViewContentModeScaleAspectFill ? MAX(draw.size.width / width, draw.size.height / height) : MIN(draw.size.width / width, draw.size.height / height);
        draw = CGRectMake(CGRectGetMidX(host.bounds) - width * scale / 2, CGRectGetMidY(host.bounds) - height * scale / 2, width * scale, height * scale);
    } else if (mode != UIViewContentModeScaleToFill && mode != UIViewContentModeRedraw) {
        draw = CGRectMake(CGRectGetMidX(host.bounds) - image.size.width / 2, CGRectGetMidY(host.bounds) - image.size.height / 2, image.size.width, image.size.height);
    }
    CGRect crop = host.layer.contentsRect;
    if (!PGValidBounds(draw) || CGRectIsEmpty(crop) || CGRectIsInfinite(crop) || CGRectIsNull(crop)) return NO;
    CGPoint p[] = {CGPointZero, CGPointMake(1, 0), CGPointMake(0, 1)};
    for (unsigned i = 0; i < 3; ++i) {
        if (surface.window == host.window) p[i] = [host convertPoint:p[i] fromView:surface];
        else {
            if (!surface.window || !host.window || surface.window.screen != host.window.screen) return NO;
            CGPoint local = [surface convertPoint:p[i] toView:surface.window];
            CGPoint screen = [surface.window convertPoint:local toWindow:nil];
            CGPoint wallpaper = [host.window convertPoint:screen fromWindow:nil];
            p[i] = [host convertPoint:wallpaper fromView:host.window];
        }
        p[i].x = crop.origin.x + (p[i].x - draw.origin.x) / draw.size.width * crop.size.width;
        p[i].y = crop.origin.y + (p[i].y - draw.origin.y) / draw.size.height * crop.size.height;
        if (!isfinite(p[i].x) || !isfinite(p[i].y)) return NO;
    }
    *mapping = CGAffineTransformMake(p[1].x - p[0].x, p[1].y - p[0].y, p[2].x - p[0].x, p[2].y - p[0].y, p[0].x, p[0].y);
    return YES;
}

@interface PGDecodedWallpaper : NSObject
@property(nonatomic) UIImage *original;
@property(nonatomic) NSData *pixels;
@property(nonatomic) NSUInteger width, height;
@property(nonatomic) NSString *token;
@end
@implementation PGDecodedWallpaper @end

static NSCache *PGTextures, *PGRefractions;
static NSOperationQueue *PGRenderQueue;
static void PGInitializeRenderer(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        PGTextures = [NSCache new]; PGTextures.totalCostLimit = 12 * 1024 * 1024; PGTextures.countLimit = 2;
        PGRefractions = [NSCache new]; PGRefractions.totalCostLimit = 4 * 1024 * 1024; PGRefractions.countLimit = 32;
        PGRenderQueue = [NSOperationQueue new]; PGRenderQueue.maxConcurrentOperationCount = 1;
        PGRenderQueue.qualityOfService = NSQualityOfServiceUtility;
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:nil usingBlock:^(__unused NSNotification *note) {
            [PGTextures removeAllObjects]; [PGRefractions removeAllObjects];
        }];
    });
}
void PGPurgeRefractionCaches(void) {
    if (!PGRenderQueue) return;
    NSArray<NSOperation *> *pending = PGRenderQueue.operations;
    for (NSOperation *operation in pending) [operation cancel];
    [PGTextures removeAllObjects]; [PGRefractions removeAllObjects];
    // A cancelled decode may still be finishing. Clear again after all prior jobs finish.
    NSBlockOperation *cleanup = [NSBlockOperation blockOperationWithBlock:^{ [PGTextures removeAllObjects]; [PGRefractions removeAllObjects]; }];
    for (NSOperation *operation in pending) [cleanup addDependency:operation];
    [PGRenderQueue addOperation:cleanup];
}
static PGDecodedWallpaper *PGDecode(UIImage *image) {
    if (!image.CGImage || image.imageOrientation != UIImageOrientationUp) return nil;
    NSString *key = [NSString stringWithFormat:@"%p", image.CGImage];
    PGDecodedWallpaper *cached = [PGTextures objectForKey:key]; if (cached) return cached;
    size_t rawW = CGImageGetWidth(image.CGImage), rawH = CGImageGetHeight(image.CGImage);
    if (!rawW || !rawH || rawW > 32768 || rawH > 32768) return nil;
    double scale = MIN(1, MIN(2048.0 / MAX(rawW, rawH), sqrt(1600000.0 / ((double)rawW * rawH))));
    size_t width = MAX(1, (size_t)(rawW * scale)), height = MAX(1, (size_t)(rawH * scale));
    NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
    CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width * 4, colors, kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colors); if (!context) return nil;
    CGContextSetInterpolationQuality(context, kCGInterpolationMedium);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image.CGImage);
    CGContextRelease(context);
    PGDecodedWallpaper *decoded = [PGDecodedWallpaper new]; decoded.original = image; decoded.pixels = pixels;
    decoded.width = width; decoded.height = height; decoded.token = NSUUID.UUID.UUIDString;
    [PGTextures setObject:decoded forKey:key cost:pixels.length]; return decoded;
}

@interface PGRefractionView ()
@property(nonatomic) UIImage *source;
@property(nonatomic) CGAffineTransform mapping;
@property(nonatomic) CGFloat radius, amount, band, bodyOpacity;
@property(nonatomic) NSString *requestKey;
@property(nonatomic) NSBlockOperation *operation;
@property(nonatomic) NSUInteger generation;
@end
@implementation PGRefractionView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO; self.isAccessibilityElement = NO; self.accessibilityElementsHidden = YES;
        self.opaque = NO; self.contentMode = UIViewContentModeScaleToFill; PGInitializeRenderer();
    }
    return self;
}
- (void)clearRefraction {
    ++self.generation; [self.operation cancel]; self.operation = nil; self.requestKey = nil; self.source = nil; self.image = nil;
}
- (void)useImage:(UIImage *)image mapping:(CGAffineTransform)mapping radius:(CGFloat)radius amount:(CGFloat)amount band:(CGFloat)band bodyOpacity:(CGFloat)bodyOpacity {
    self.source = image; self.mapping = mapping; self.radius = radius; self.amount = amount; self.band = band; self.bodyOpacity = bodyOpacity;
    [self setNeedsLayout];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) { ++self.generation; [self.operation cancel]; self.operation = nil; self.image = nil; self.requestKey = nil; }
    else [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!self.source || !PGValidBounds(self.bounds) || !self.window || self.amount <= 0 || UIAccessibilityIsReduceTransparencyEnabled() || NSProcessInfo.processInfo.lowPowerModeEnabled) {
        [self.operation cancel]; self.operation = nil; self.image = nil; self.requestKey = nil; ++self.generation; return;
    }
    CGSize size = self.bounds.size;
    CGFloat quality = MIN(1.5, sqrt(262000.0 / (size.width * size.height)));
    size_t width = MAX(1, (size_t)floor(size.width * quality)), height = MAX(1, (size_t)floor(size.height * quality));
    if (width > 2048 || height > 2048) return;
    CGAffineTransform m = self.mapping;
    NSString *key = [NSString stringWithFormat:@"%p:%zu:%zu:%.2f:%.2f:%.2f:%.8f:%.8f:%.8f:%.8f:%.5f:%.5f:%.3f",
        self.source.CGImage, width, height, self.radius, self.amount, self.band, m.a,m.b,m.c,m.d,m.tx,m.ty,self.bodyOpacity];
    if ([key isEqualToString:self.requestKey] && (self.image || (self.operation && !self.operation.cancelled && !self.operation.finished))) return;
    self.requestKey = key; self.image = nil; [self.operation cancel]; NSUInteger generation = ++self.generation;
    UIImage *source = self.source;
    PGOptics optics = {(float)size.width,(float)size.height,(float)self.radius,(float)self.band,(float)self.amount,0.82f,
        (float)m.a,(float)m.b,(float)m.c,(float)m.d,(float)m.tx,(float)m.ty,(float)self.bodyOpacity,self.bodyOpacity > 0 ? 1.035f : 1};
    __weak PGRefractionView *weak = self;
    NSBlockOperation *operation = [NSBlockOperation new]; __weak NSBlockOperation *weakOperation = operation;
    [operation addExecutionBlock:^{ @autoreleasepool {
        NSBlockOperation *job = weakOperation; if (!job || job.cancelled) return;
        PGDecodedWallpaper *decoded = PGDecode(source); if (!decoded || job.cancelled) return;
        NSString *cacheKey = [decoded.token stringByAppendingString:key];
        UIImage *result = [PGRefractions objectForKey:cacheKey];
        if (!result) {
            NSMutableData *data = [NSMutableData dataWithLength:width * height * 4];
            PGTexture texture = {decoded.pixels.bytes, decoded.pixels.length, decoded.width, decoded.height, decoded.width * 4};
            if (!PGRenderRefraction(texture, data.mutableBytes, data.length, width, height, optics) || job.cancelled) return;
            CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
            CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
            CGImageRef image = CGImageCreate(width, height, 8, 32, width * 4, colors, kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast, provider, NULL, false, kCGRenderingIntentDefault);
            if (image) { result = [UIImage imageWithCGImage:image]; CGImageRelease(image); }
            CGColorSpaceRelease(colors); CGDataProviderRelease(provider);
            if (result) [PGRefractions setObject:result forKey:cacheKey cost:data.length];
        }
        if (job.cancelled) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            PGRefractionView *view = weak;
            if (view && view.generation == generation && view.window && [view.requestKey isEqualToString:key]) view.image = result;
        });
    }}];
    self.operation = operation; [PGRenderQueue addOperation:operation];
}
- (void)dealloc { [_operation cancel]; }
@end
