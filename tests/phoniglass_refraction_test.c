#include "../tweaks/PhoniGlass/PGOptics.h"
#include "../tweaks/PhoniGlass/PGSnapshotPolicy.h"
#include "../tweaks/PhoniGlass/PGGeometry.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
    enum { W = 192, H = 128 };
    uint8_t src[W * H * 4], out[W * H * 4], uniform[W * H * 4];
    for (unsigned y = 0; y < H; ++y) for (unsigned x = 0; x < W; ++x) {
        uint8_t *p = src + (y * W + x) * 4;
        p[0] = (uint8_t)(x * 255 / (W - 1)); p[1] = (x % 12 < 2 || y % 12 < 2) ? 250 : 35;
        p[2] = (uint8_t)(y * 255 / (H - 1)); p[3] = 255;
        uint8_t *u = uniform + (y * W + x) * 4; u[0] = 50; u[1] = 100; u[2] = 150; u[3] = 255;
    }
    PGTexture texture = {src,sizeof(src),W,H,W*4};
    PGOptics p = {W,H,28,18,7,1,1.0f/W,0,0,1.0f/H,0,0,0,1};
    assert(PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    // The core remains untouched; anti-aliased corners are clipped.
    assert(out[(H/2*W+W/2)*4+3] == 0); assert(out[3] == 0);
    unsigned left = (H/2*W+1)*4, right = (H/2*W+W-2)*4;
    assert(out[left+3] > 0 && out[right+3] > 0);
    // A real source-pixel shift: red gradient at the left edge comes from farther inside.
    float red = out[left] * 255.0f / out[left+3]; assert(red > src[left] + 4);
    float redRight = out[right] * 255.0f / out[right+3]; assert(redRight < src[right] - 4);
    for (unsigned i = 0; i < W * H; ++i) for (unsigned c = 0; c < 3; ++c) assert(out[i*4+c] <= out[i*4+3]);
    // Symmetric lens opacity and continuous, bounded sampling near the corners.
    for (unsigned y = 0; y < H; ++y) for (unsigned x = 0; x < W; ++x)
        assert(abs((int)out[(y*W+x)*4+3] - out[(y*W+W-1-x)*4+3]) <= 1);
    if (argc > 1) {
        FILE *file = fopen(argv[1], "wb"); assert(file); fprintf(file,"P6\n%d %d\n255\n",W*2,H);
        for (unsigned y = 0; y < H; ++y) for (unsigned half = 0; half < 2; ++half) for (unsigned x = 0; x < W; ++x) {
            unsigned i = (y*W+x)*4; uint8_t pixel[3];
            for (unsigned c=0;c<3;++c) pixel[c] = half ? (uint8_t)fminf(255,out[i+c] + src[i+c]*(255-out[i+3])/255.0f) : src[i+c];
            assert(fwrite(pixel,1,3,file)==3);
        }
        fclose(file);
    }
    // Uniform colors stay uniform under distortion, apart from edge coverage.
    texture.rgba = uniform; assert(PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    for (unsigned i=0;i<W*H;++i) if(out[i*4+3]>100)
        assert(fabsf(out[i*4] * 255.0f/out[i*4+3] - 50) < 2);
    // Zero strength is an exact no-op overlay, not a stale undistorted picture.
    p.amount=0; memset(out,1,sizeof(out)); assert(PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    for (unsigned i=0;i<sizeof(out);++i) assert(out[i]==0);
    p.amount=7; assert(!PGRenderRefraction(texture,out,sizeof(out)-1,W,H,p));
    assert(!PGRenderRefraction(texture,out,sizeof(out),2049,H,p));
    PGTexture shortSource=texture; shortSource.length=1; assert(!PGRenderRefraction(shortSource,out,sizeof(out),W,H,p));
    PGTexture badStride=texture; badStride.stride=1; assert(!PGRenderRefraction(badStride,out,sizeof(out),W,H,p));
    p.amount=NAN; assert(!PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    p.amount=7; p.tx=INFINITY; assert(!PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    // A crop at the wallpaper boundary clamps safely; padded source rows are respected.
    p.tx=-1; p.ty=1; assert(PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    uint8_t padded[4*4*5]; memset(padded,255,sizeof(padded));
    PGTexture padding={padded,sizeof(padded),4,4,20}; assert(PGRenderRefraction(padding,out,sizeof(out),W,H,p));
    // Dock mode samples the center and every edge, with magnification across the full face.
    texture.rgba=src; p.tx=0; p.ty=0; p.bodyOpacity=0.68f; p.magnification=1.035f;
    assert(PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    assert(out[(H/2*W+W/2)*4+3]>160);
    assert(out[(1*W+W/2)*4+3]>160 && out[((H-2)*W+W/2)*4+3]>160);
    assert(out[left+3]>160 && out[right+3]>160);
    assert(out[3]==0);
    for(unsigned i=0;i<W*H;++i)for(unsigned c=0;c<3;++c)assert(out[i*4+c]<=out[i*4+3]);
    p.magnification=NAN; assert(!PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    p.magnification=1; p.bodyOpacity=2; assert(!PGRenderRefraction(texture,out,sizeof(out),W,H,p));
    // Unknown/locked state denies capture; a pre-lock result cannot become valid after unlock.
    PGSnapshotPolicy policy; PGSnapshotInit(&policy); assert(PGSnapshotTicket(&policy)==0);
    PGSnapshotObserve(&policy,true); uint64_t beforeLock=PGSnapshotTicket(&policy); assert(PGSnapshotAccept(&policy,beforeLock));
    PGSnapshotObserve(&policy,false); assert(!PGSnapshotAccept(&policy,beforeLock)); assert(!PGSnapshotTicket(&policy));
    PGSnapshotObserve(&policy,true); assert(!PGSnapshotAccept(&policy,beforeLock));
    uint64_t newSession=PGSnapshotTicket(&policy); assert(PGSnapshotAccept(&policy,newSession));
    PGSnapshotInvalidate(&policy); assert(!PGSnapshotAccept(&policy,newSession));
    policy.generation=UINT64_MAX; PGSnapshotInvalidate(&policy); assert(policy.generation==1);
    PGLensMetrics lens;
    assert(PGLensGeometry(355,84,28,12,3.5,&lens));assert(lens.centerZoom>1&&lens.edgeZoom>lens.centerZoom);
    assert(PGLensGeometry(20,12,100,24,8,&lens));assert(lens.radius<=6&&lens.band<6&&lens.edgeZoom<=1.18);
    assert(!PGLensGeometry(NAN,84,28,12,3.5,&lens));assert(!PGLensGeometry(355,0,28,12,3.5,&lens));
    assert(PGLensGeometry(355,84,28,12,0,&lens));assert(lens.centerZoom==1&&lens.edgeZoom==1);
    // Representative PhoniLock layouts: large centered clock, left/right aligned text,
    // custom line/offset, hidden labels, and clipped/out-of-range views.
    PGClockRect panel,labels[]={{85,12,205,70},{112,88,150,22},{94,118,180,18}};
    assert(PGClockPanel(labels,3,375,150,&panel));
    assert(panel.x<=85&&panel.y<=12&&panel.x+panel.width>=290&&panel.y+panel.height>=136);
    labels[0]=(PGClockRect){18,25,120,65};assert(PGClockPanel(labels,1,375,150,&panel));assert(panel.x==12&&panel.width>=180);
    labels[0]=(PGClockRect){270,40,90,60};assert(PGClockPanel(labels,1,375,150,&panel));assert(panel.x+panel.width<=363&&panel.x<=270);
    labels[0]=(PGClockRect){-20,-10,420,190};assert(PGClockPanel(labels,1,375,150,&panel));assert(panel.x>=12&&panel.y>=0&&panel.height<=150);
    assert(!PGClockPanel(labels,0,375,150,&panel));labels[0]=(PGClockRect){0,0,NAN,20};assert(!PGClockPanel(labels,1,375,150,&panel));
    puts("PhoniGlass tests passed: pixel optics, live-lens bounds, PhoniLock clock geometry/alignment/hidden labels, snapshot invalidation");
    return 0;
}
