#ifndef PG_GEOMETRY_H
#define PG_GEOMETRY_H
#include <stdbool.h>
#include <stddef.h>
#include <math.h>
typedef struct { double x,y,width,height; } PGClockRect;
static inline double PGClampD(double value,double low,double high) { return fmin(high,fmax(low,value)); }
static inline bool PGClockPanel(PGClockRect *labels,size_t count,double width,double height,PGClockRect *result) {
    if(!labels||!result||!isfinite(width)||!isfinite(height)||width<48||height<20||width>4096||height>4096)return false;
    double left=width,top=height,right=0,bottom=0; bool found=false;
    for(size_t i=0;i<count;++i){
        PGClockRect r=labels[i];
        if(!isfinite(r.x)||!isfinite(r.y)||!isfinite(r.width)||!isfinite(r.height)||r.width<=0||r.height<=0)continue;
        double x0=fmax(12,r.x),y0=fmax(0,r.y),x1=fmin(width-12,r.x+r.width),y1=fmin(height,r.y+r.height);
        if(x1<=x0||y1<=y0)continue;
        left=fmin(left,x0);top=fmin(top,y0);right=fmax(right,x1);bottom=fmax(bottom,y1);found=true;
    }
    if(!found)return false;
    double w=fmin(width-24,fmax(fmin(180,width-24),right-left+32));
    double h=fmin(height,bottom-top+20);
    *result=(PGClockRect){PGClampD((left+right-w)/2,12,width-12-w),PGClampD(top-10,0,height-h),w,h};
    return true;
}
typedef struct { double radius,band,centerZoom,edgeZoom; } PGLensMetrics;
static inline bool PGLensGeometry(double width,double height,double radius,double band,double amount,PGLensMetrics *out) {
    if(!out||!isfinite(width)||!isfinite(height)||!isfinite(radius)||!isfinite(band)||!isfinite(amount)||width<4||height<4||width>4096||height>4096)return false;
    double minimum=fmin(width,height);
    *out=(PGLensMetrics){PGClampD(radius,0,minimum/2),PGClampD(band,1,minimum*0.45),
        1+PGClampD(amount,0,8)*0.009,1+PGClampD(amount,0,8)*0.022};
    return true;
}
#endif
