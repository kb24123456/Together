#include "Visitor.h"
#include "Plane.h"
#include "Headphones.h"

// Knock twice against the inside of the screen, watch the rings, then wave.
void knock(thread Pose &v,float t) {
    float glance=gate(.03,.34,.61,.97,t);
    float peer=gate(.23,.61,1.92,2.38,t);
    float a=wave(.72,.94,1.27,t), b=wave(1.22,1.45,1.84,t);
    float tap1=wave(.87,.95,1.10,t), tap2=wave(1.37,1.46,1.62,t);
    float nod=wave(2.12,2.32,2.55,t), up=wave(2.28,2.57,2.92,t);
    float wiggle=sin(16.8*(t-2.38))*gate(2.24,2.44,3.07,3.29,t);
    float waveHand=gate(2.14,2.42,3.15,3.48,t);
    v.squash=.052*(tap1+tap2)+.07*nod-.036*up+.012*wiggle;
    v.zoom+=.066*peer;
    v.aim=float2(-.32*glance-.155*a+.218*b-.052*waveHand,
                 .09*glance-.018*(a+b)+.068*up);
    v.center=float2(-8.*glance-6.*a+7.*b-13.*waveHand,8.*(tap1+tap2)+9.*nod-21.*up+2.*wiggle);
    v.angle=.155*glance-.053*a+.067*b-.138*waveHand+.036*wiggle;
    v.asymmetric=.91*glance;
    v.dots=.56*(a+b)+gate(1.72,1.90,2.16,2.32,t);
    v.close=wave(.43,.509,.63,t);
    v.smile=gate(2.19,2.43,3.13,3.48,t);
    v.blush=gate(2.29,2.56,3.04,3.42,t);
    float l=gate(.43,.76,1.85,2.22,t);
    float r=gate(.58,.94,3.16,3.57,t);
    float2 pl=mix(float2(-129.,115.),float2(-88.,81.),a);
    float2 pr=mix(float2(135.,112.),float2(99.,89.),b);
    pr=mix(pr,float2(167.+20.*wiggle,-41.+16.*wiggle-14.*up),waveHand);
    v.left=float4(pl,l*(43.+35.*a),.065*tap1);
    v.right=float4(pr,r*(44.+38.*b+9.*waveHand),.074*tap2-.07*wiggle);
    v.a=float4(phase(t,.93,1.45),phase(t,1.44,2.03),waveHand,wiggle);
}

// A shy peek. Both palms remain substantial while the far one edges aside.
// The same pair of hands then present a small, beating heart.
void shy(thread Pose &v,float t) {
    float notice=wave(.04,.21,.49,t);
    float hide=gate(.19,.51,1.40,1.91,t);
    float peek=gate(.66,.94,1.22,1.49,t);
    float reveal=wave(1.49,1.92,2.34,t);
    float show=gate(1.63,2.10,2.61,2.99,t);
    float release=wave(2.60,2.87,3.16,t);
    float pulse=wave(2.06,2.17,2.31,t)+.82*wave(2.29,2.40,2.54,t);
    v.center=float2(9.*peek,17.*hide-16.*reveal+7.*pulse+9.*release);
    v.aim=float2(.23*notice+.144*peek-.054*show,.065*peek-.17*show+.22*release);
    v.angle=-.11*notice-.124*peek+.063*show-.038*release;
    v.squash=.097*hide-.047*reveal+.036*pulse+.052*release;
    v.pinch=16.*hide;
    v.blush=gate(1.47,1.75,2.90,3.39,t);
    v.close=gate(.25,.45,.69,.85,t)+wave(1.24,1.40,1.65,t);
    v.smile=gate(1.48,1.80,2.71,3.13,t);
    v.surprise=notice+peek;
    v.wink=wave(2.92,3.13,3.35,t);
    float palms=gate(.06,.34,3.,3.39,t);
    float2 l=mix(float2(-123.,99.),float2(-45.,-12.),hide);
    float2 r=mix(float2(130.,108.),float2(65.,-10.),hide);
    l+=float2(17.,-16.)*peek;
    r+=float2(75.,61.)*peek;
    l=mix(l,float2(-55.-8.*pulse,108.+6.*pulse),show);
    r=mix(r,float2(64.+8.*pulse,104.+6.*pulse),show);
    l+=float2(-13.,-57.)*release;
    r+=float2(16.,-54.)*release;
    float size=palms*(46.+19.*hide+6.*show);
    v.left=float4(l,size,.065*hide-.05*release);
    v.right=float4(r,size,.065*hide-.05*release);
    float fly=rise(2.70,3.24,t);
    v.a=float4(5.+151.*rise(2.65,3.06,t),68.+7.*pulse-193.*fly,57.*pop(t,1.79,2.96,.29)+10.*pulse+16.*release,
               .095*show-.24*fly);
    v.b=float4(show,release,fly,pulse);
}

void play(thread Pose &v,int part,float t) {
    if (part==0) knock(v,t);
    if (part==1) groove(v,t);
    if (part==2) flight(v,t);
    if (part==4) shy(v,t);
    if (part==5) visitor(v,t);
}
float4 paintPlay(float4 c,float2 p,Stage v,int part,float t,float aa,bool dark,bool detail) {
    if (part==1) return headphones(c,p,v,t,aa,detail);
    if (part==2) return paper(c,p,v,t,aa,detail);
    if (part==5) return guest(c,p,v,t,aa,detail);
    if (part==4) {
        c=love(c,turn(p-v.a.xy,v.a.w),v.a.z,red,aa);
        if (detail) {
            float u=rise(2.72,3.42,t);
            float amount=wave(0.,.52,1.,u);
            c=love(c,turn(p-mix(float2(-13.,52.),float2(-135.,-118.),u),-.23),amount*27.,pink,aa);
            c=sparkle(c,p-mix(float2(33.,74.),float2(164.,-75.),u),32.*amount,gold,aa);
        }
    }
    return c;
}

float4 front(float4 c,float2 p,Stage v,int part,float t,float aa,bool detail) {
    if (part==0) {
        for (int i=0;i<2;i++) {
            float u=i==0?v.a.x:v.a.y;
            float2 z=p-(i==0?float2(-88.,81.):float2(99.,89.));
            float r=63.+(i==0?66.:72.)*(1.-(1.-u)*(1.-u));
            float k=wave(0.,.17,1.,u);
            float3 paint=i==0?gold:red;
            c=pigment(c,paint,abs(length(z)-r)-5.*k,aa,k*rise(13.,46.,p.y));
            if (detail) c=tick(c,z-float2(i==0?-76.:78.,-54.),i==0?-2.74:-.89,k,paint,aa);
        }
        if (detail) c=tick(c,p-v.right.xy-float2(12.,-60.),-1.54+.31*v.a.w,v.a.z,gold,aa);
    }
    return c;
}
