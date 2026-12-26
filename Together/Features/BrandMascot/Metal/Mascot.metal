#include "MascotShapes.h"

namespace OneTwo {
#include "MascotActing.h"
}

// Both sizes use the same facial geometry and prop paths.
#include "Theatre/Scenes.h"
#include "Theatre/Mirror.h"
#include "MascotDaily.h"

namespace OneTwo {

// One full-screen triangle. All lengths are in the 512-unit drawing space.
vertex Vertex perform(uint id [[vertex_id]], constant Input &s [[buffer(0)]]) {
    Vertex out={};
    out.position=float4(id==1 ? 3. : -1.,id==2 ? 3. : -1.,0.,1.);
    float pen=s.activity.x, worry=s.activity.z, cheer=s.accent.y;
    float h=s.clocks.z;
    float anticipation=wave(0.,.14,.29,h)*cheer;
    float leap=wave(.14,.39,.64,h)*cheer;
    float landing=wave(.52,.66,.86,h)*cheer;
    float catchIt=gate(.49,.76,1.36,1.75,h)*cheer;
    float smile=s.gaze.w+cheer*gate(.55,.82,1.18,1.47,h)+s.reactions.y;
    float breath=sin(s.canvas.w*6.2831853/3.25)*(1.-pen-worry-cheer)*1.9;
    float squash=.065*(landing+anticipation)-.044*leap+.034*s.beats.w;
    float tilt=-.046*s.follow.x-.077*s.follow.z-.055*s.activity.w+.075*leap-.047*catchIt;
    float nod=-5.*s.follow.w-3.*s.follow.z+6.*s.beats.w;
    float2 offset=float2(2.8*s.follow.x,breath+nod+11.*(anticipation+landing)-30.*leap);
    out.body=float4(offset,1.+.55*squash,1.-squash);
    out.eyes=float4(s.reactions.x*(1.-pen-smile-s.accent.x),saturate(smile),0.,s.gaze.z);
    out.expression=float4(pen,worry,0.,tilt);
    out.size.z=s.hands.x;
    out.cheer=float4(h,cheer,1.,leap);

    float4 hero=0.;
    if (cheer>0.) {
        float2 raised=float2(146.+18.*leap,110.-109.*leap+12.*landing);
        float hold=wave(.74,1.05,1.39,h)*catchIt;
        float recoil=wave(.646,.726,.9,h);
        float reach=gate(.21,.45,.59,.77,h)*cheer;
        hero.xy=mix(raised*float2(-1.,1.),float2(-71.+7.*hold,112.-7.*hold-6.*recoil),catchIt);
        hero.zw=mix(raised-float2(0.,30.*wave(.15,.30,.57,h)),
                    float2(82.-6.*hold,103.-8.*hold-6.*recoil),catchIt);
        hero.zw=mix(hero.zw,float2(186.,94.+4.*landing),reach);
        float2 star=float2(135.+35.*wave(.15,.395,.687,h)-128.*rise(.532,.724,h),
                           -87.-55.*wave(.13,.34,.64,h)+184.*rise(.337,.652,h)-11.*recoil-6.*hold);
        out.star=float4(star,(61.+16.*rise(.51,.714,h))*gate(.10,.36,1.36,1.66,h)*cheer,
                        -.4+1.70*rise(.11,.645,h)-.17*recoil);
    }
    act(out,s,hero,catchIt);
    if (s.moment.z>0.) Daily::perform(out,s.moment);
    if (s.touchJoy.w>0.) {
        Theatre::Pose pose={}; pose.zoom=1.;
        Theatre::pet(pose,s.touchEyes,s.touchBody,s.touchState,s.touchJoy,s.canvas.w);
        Daily::blend(out,pose,s.touchJoy.w);
        out.dimple=float4(pose.a.xy,pose.a.z*s.touchJoy.w,pose.b.w);
    }
    return out;
}

float catchEye(float2 p,float4 pose,float2 state) {
    p-=pose.xy;
    if (max(abs(p.x),abs(p.y))>83.) return 100.;
    float grin=state.y;
    p=turn(mix(onFace(p+pose.xy,pose.xy),p,grin),pose.z);
    float blink=saturate(state.x);
    float w=15.*pose.w;
    float shut=rise(0.,.50,grin);
    float radius=mix(mix(w,7.,blink),mix(9.,8.4,grin),shut);
    float width=mix(11.*rise(.64,1.,blink),30.,rise(.45,.98,grin));
    float height=(42.-w)*(1.-rise(0.,.67,blink))*(1.-shut);
    float dist=rounded(p,float2(width,height)+radius,radius);
    if (grin>.52) {
        float sag=22.*grin*rise(.45,.98,grin);
        float r=(width*width+sag*sag)/(2.*sag);
        float2 q=float2(abs(p.x),p.y-r+.50*sag);
        float2 tip=float2(width,sag-r);
        float arc=q.x*(-tip.y)>tip.x*(-q.y) ? length(q-tip) : abs(length(q)-r);
        dist=mix(dist,arc-radius,rise(.52,.98,grin));
    }
    return dist;
}

float4 pencil(float4 c,float2 q,float a,float full,float aa,bool dark) {
    if (full<.006) return c;
    q = turn(q,a)/full;
    if (abs(q.x)>20.+aa/full || abs(q.y)>125.+aa/full) return c;
    float3 wood = dark ? float3(.78,.74,.65) : float3(.87,.82,.74);
    float3 paint = dark ? float3(.39) : float3(.714,.698,.666);
    float3 lead = dark ? float3(.94) : float3(.055);
    float rod = rounded(q+float2(0.,10.),float2(11.,89.),3.4);
    float tip = max((abs(q.x)-.285*(119.-q.y))*.962,76.-q.y);
    paint = mix(paint,wood,rise(76.,79.,q.y));
    paint = mix(paint,lead,rise(104.,107.,q.y));
    return ink(c,paint,coverage(min(rod,tip)*full,aa));
}
float4 hand(float4 c,float2 q,float r,float aa,float3 color) {
    if (r<.01) return c;
    return ink(c,color,coverage(length(q)-r,aa)*min(1.,r/aa));
}

fragment half4 draw(Vertex v [[stage_in]],constant Input &s [[buffer(0)]]) {
    float pixel = 512./s.canvas.x;
    float aa = .68*pixel;
    float2 p = v.position.xy*pixel-float2(256.,240.);
    bool dark = s.canvas.y>.5;
    float2 q = (p-v.body.xy)/v.body.zw;
    float2 face = turn(q,v.expression.w);
    float3 paint = dark ? float3(.939,.939,.942) : float3(.048,.048,.054);
    float3 eyes = dark ? float3(.106) : float3(1.);
    float3 grip = dark ? float3(.76,.76,.775) : float3(.172,.172,.184);
    float3 gold = dark ? float3(1.,.685,.074) : float3(1.,.747,.061);
    float rim = length(q)-184.;
    if (v.dimple.z>0.) {
        float2 contact=(p-v.dimple.xy)/73.;
        rim+=v.dimple.z*exp(-.81*dot(contact,contact));
    }
    if (v.cues.w>0.) {
        float4 gap=(p.xyxy-v.palms)/65.;
        float2 pressure=exp(-.67*float2(dot(gap.xy,gap.xy),dot(gap.zw,gap.zw)));
        rim+=v.cues.w*max(pressure.x*saturate(v.size.x/24.),pressure.y*saturate(v.size.y/24.));
    }
    if (v.contact.x+v.contact.y>0.) {
        float2 gap=(p-v.palms.zw)/float2(63.,54.);
        rim += (26.*v.contact.x+9.*v.contact.y)*exp(-.52*dot(gap,gap));
    }
    float body = coverage(rim,aa);
    float4 c = float4(paint*body,body);
    if (body>0.) {
        float3 local=localSurface(face,v.orbit);
        float d=min(patchEye(local,v.left,-1.,v),patchEye(local,v.right,1.,v));
        if (s.moment.x==34. && v.propF.y>0.) {
            float2 z=abs(local.xy-float2(local.x<11.5 ? v.left.x : v.right.x,-35.));
            float mark=(z.x+z.y+2.*sqrt(z.x*z.y)-35.)*.58;
            d=mix(d,mark,v.propF.y*s.moment.z*(1.-s.touchJoy.w));
        }
        if (v.cues.y>0.) {
            float target=min(catchEye(face,v.catchLeft,v.eyes.xy),catchEye(face,v.catchRight,v.eyes.xy));
            d=mix(d,target,v.cues.y);
        }
        c=ink(c,eyes,coverage(d,aa)*body);
        if (v.cues.z>0.) {
            float2 spot=float2(abs(local.x-11.5)-91.,local.y-2.);
            float blush=rounded(spot,float2(19.,7.)*v.cues.z,7.*v.cues.z);
            c=ink(c,Theatre::pink,coverage(blush,aa)*v.cues.z*body);
        }
    }
    if (s.moment.z>0.) {
        float4 moment=s.moment;
        moment.z*=1.-s.touchJoy.w;
        c=Daily::props(c,p,v,moment,aa,dark);
    }
    if (v.cheer.y>.001) {
        float time = v.cheer.x;
        for (int i=0;i<4;i++) {
            float u = saturate((time-.17-.06*i)/.62);
            float life = wave(0.,.36,1.,u)*v.cheer.y;
            float angle = (i<2 ? -1. : 1.)*(.51+.55*(i%2));
            float2 n = float2(sin(angle),-cos(angle));
            float2 z = p-n*(191.+58.*(1.-(1.-u)*(1.-u)));
            float spark = (i==0 || i==3) ? abs(z.x)+abs(z.y)+2.4*sqrt(abs(z.x*z.y))-24.*life
                                         : line(z,-n*12.*life,n*12.*life)-6.*life;
            c = ink(c,i==0 || i==2 ? gold : float3(1.,.398,.332),coverage(spark,aa)*life);
        }
    }
    if (v.star.z>.01) {
        float2 z = turn(p-v.star.xy,v.star.w);
        c = ink(c,gold,coverage(starDistance(z,v.star.z),aa)*saturate(v.star.z/aa));
    }
    if (s.activity.z>.001) {
        float3 blue=dark ? float3(.15,.60,.96) : float3(.35,.76,1.);
        if (v.drop.z>.01) {
            float2 z=turn(p-v.drop.xy,.29-.46*v.drop.w);
            float wet=coverage(dropDistance(z,v.drop.z),aa)*saturate(v.drop.z/aa);
            c=ink(c,blue,wet);
        }
        // One small bead follows the wiping hand off the temple.
        float u=rise(.84,1.29,s.clocks.y);
        float life=wave(0.,.26,1.,u)*s.activity.z;
        if (life>0.) {
            float2 axis=float2(.56,-.82);
            float2 z=p-float2(139.,-36.)-axis*(31.+u*70.)-float2(0.,32.*u*u);
            float2 r=axis*12.*life;
            c=ink(c,blue,coverage(line(z,-r,r)-7.*life,aa)*life);
        }
    }
    // Preserve a single legible accent at toolbar scale. No pen trails.
    if (s.accent.x>.001) {
        float w=s.clocks.w;
        float a=wave(.12,.292,.565,w)*s.accent.x;
        float2 z=p-float2(75.+128.*rise(.135,.475,w),-40.-91.*rise(.12,.525,w));
        c=ink(c,gold,shine(turn(z,-.31+.71*rise(.14,.52,w)),46.*a,aa)*a);
    }
    if (v.cues.x>.001) {
        float a=v.cues.x;
        c=ink(c,gold,shine(p-float2(164.,-154.-22.*a),40.*a,aa)*a);
    }
    c = pencil(c,p-v.palms.xy,v.expression.z,v.size.z,aa,dark);
    c = hand(c,(p-v.palms.zw)/float2(1.+.05*v.contact.w,1.-.07*v.contact.w),v.size.y,aa,grip*(dark ? .974 : .88));
    c = hand(c,(p-v.palms.xy)/float2(1.+.035*v.contact.z,1.-.055*v.contact.z),v.size.x,aa,grip);
    if (s.moment.x==37. && s.moment.z>0.) {
        Theatre::Stage knocks={};
        knocks.a=v.propA;
        knocks.right.xy=v.palms.zw;
        c=mix(c,Theatre::front(c,p,knocks,0,s.moment.y,aa,true),s.moment.z*(1.-s.touchJoy.w));
    }
    if (s.touchJoy.w>0.) {
        Theatre::Stage touch={};
        touch.body=v.body;
        touch.b=float4(s.touchState.xyz,v.dimple.w);
        touch.c=float4(saturate(s.touchBody.w),s.touchJoy.y,0.,0.);
        c=mix(c,Theatre::delight(c,p,touch,s.canvas.w,aa),s.touchJoy.w);
    }
    return half4(c);
}
} // namespace OneTwo
