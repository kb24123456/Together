
// A shared character rig. Scene code edits a pose at the three screen vertices.
// The pixel shader only evaluates flat, antialiased vector shapes.
namespace Theatre {
using namespace OneTwo;
constant float pi = 3.14159265;
constant float2 O = float2(0.,0.);
constant float3 red=float3(1.,.365,.29), pink=float3(1.,.45,.56), gold=float3(1.,.713,.045);
constant float3 mint=float3(.14,.75,.56), blue=float3(.258,.647,1.), lilac=float3(.62,.53,1.);
struct Pose {
    float2 center, aim;
    float zoom, squash, angle, spacing, close, smile, rest, wink;
    float dots, surprise, asymmetric, blush, pinch, astonished;
    float4 left, right;  // center, radius, flattening
    float4 a,b,c,d,e,f;  // props private to each scene
};
struct Stage {
    float4 position [[position]];
    float4 body [[flat]], orbit [[flat]], face [[flat]], lids [[flat]], emotion [[flat]];
    float4 left [[flat]], right [[flat]];
    float4 a [[flat]],b [[flat]],c [[flat]],d [[flat]],e [[flat]],f [[flat]];
};

float2 polar(float a) { return float2(cos(a),sin(a)); }
float spring(float t,float speed=19.,float loss=7.) {
    t=max(0.,t);
    return 1.-exp(-loss*t)*(cos(speed*t)+loss/speed*sin(speed*t));
}
float bump(float t,float rate=19.,float loss=7.) {
    t=max(0.,t);
    return exp(-loss*t)*sin(rate*t);
}
float phase(float t,float start,float end) { return saturate((t-start)/(end-start)); }
float pop(float t,float start,float finish,float tail=.22) {
    return max(0.,spring(t-start,17.,9.))*(1.-rise(finish,finish+tail,t));
}
float2 curve(float2 a,float2 b,float2 c,float2 d,float u) {
    return mix(arcThrough(a,b,c,u),arcThrough(b,c,d,u),u);
}
float4 pigment(float4 c,float3 color,float dist,float aa,float k=1.) {
    return ink(c,color,k*coverage(dist,aa));
}
float4 dotAt(float4 c,float2 p,float r,float3 color,float aa) {
    return pigment(c,color,length(p)-r,aa,saturate(r/aa));
}
float4 stripe(float4 c,float2 p,float2 a,float2 b,float r,float3 color,float aa) {
    return pigment(c,color,line(p,a,b)-r,aa,saturate(r/aa));
}
float4 sparkle(float4 c,float2 p,float r,float3 color,float aa) {
    return ink(c,color,shine(p,r,aa)*saturate(r/aa));
}
float egg(float2 p,float2 r) {
    float2 q=p/r;
    return (length(q)-1.)*min(r.x,r.y);
}
float heart(float2 p) {
    // Two round lobes and a tangent taper. Positive y points downwards.
    p.x=sqrt(p.x*p.x+.002);
    p.y+=.28;
    float2 q=p-float2(.436,0.);
    if (q.y>0. && q.x*.694<q.y*.72) return dot(q,float2(.72,.694))-.547;
    return length(q)-.547;
}
float4 love(float4 c,float2 p,float r,float3 color,float aa) {
    if (r<.01) return c;
    return pigment(c,color,heart(p/r)*r,aa,saturate(r/aa));
}
// A pair of punctuation strokes, aligned with their cause.
float4 tick(float4 c,float2 p,float angle,float extent,float3 color,float aa) {
    if (extent<.01) return c;
    for (int i=0;i<2;i++) {
        float2 dir=polar(angle+.58*float(i));
        c=stripe(c,p,dir*(12.+9.*extent),dir*(12.+(i==0?32.:24.)*extent),5.2*extent,color,aa);
    }
    return c;
}

#include "Play.h"
#include "Garden.h"
#include "Pet.h"

// Small hands tuck back into the silhouette as the gesture ends.
float4 tuck(float4 hand,float2 center,float2 scales) {
    float2 d=hand.xy-center;
    float distance=max(1.,length(d/scales));
    float limit=162.+1.32*hand.z;
    hand.xy=center+d*min(1.,limit/distance);
    return hand;
}

Stage project(uint id, Pose v, bool grip=false) {
    Stage out={};
    out.position=float4(id==1 ? 3. : -1.,id==2 ? 3. : -1.,0.,1.);
    float2 scales=v.zoom*float2(1.+.74*v.squash,1.-v.squash);
    out.body=float4(v.center,scales);
    float2 aim=clamp(v.aim,float2(-.53,-.48),float2(.53,.56));
    out.orbit=float4(cos(aim.x),sin(aim.x),cos(aim.y),sin(aim.y));
    out.face=float4(v.angle,v.spacing,v.asymmetric,v.pinch);
    out.lids=saturate(float4(v.close,v.smile,v.rest,v.wink));
    out.emotion=float4(v.dots,v.surprise,v.blush,v.astonished);
    out.left=tuck(v.left,v.center,scales);
    out.right=grip ? v.right : tuck(v.right,v.center,scales);
    out.a=v.a;out.b=v.b;out.c=v.c;out.d=v.d;out.e=v.e;out.f=v.f;
    return out;
}

vertex Stage perform(uint id [[vertex_id]], constant Input &s [[buffer(0)]]) {
    float t=s.canvas.w;
    int part=int(s.canvas.z);
    Pose v={};
    v.zoom=1.;
    if (part==6) pet(v,s.gaze,s.follow,s.activity,s.hands,t);
    else if (part==3) garden(v,t);
    else play(v,part,t);
    return project(id,v,part==3 && t<3.54);
}

float4 portrait(float4 c,float2 p,Stage v,float3 eyes,float aa,float body,
                float lid=0.,float farShut=0.) {
    float2 q=turn((p-v.body.xy)/v.body.zw,v.face.x);
    float3 local=localSurface(q,v.orbit);
    float smile=v.lids.y, blink=v.lids.x, rest=v.lids.z;
    float halfSpace=43.5+v.face.y+12.*smile+6.*v.lids.w;
    for (int i=0;i<2;i++) {
        float side=i==0 ? -1.:1.;
        Vertex eye={};
        eye.eyes=float4(i==0?max(blink,farShut):blink,smile,v.lids.w,v.face.z);
        eye.acting=float4(rest,0.,i==0?lid:.14*lid,v.emotion.y*2.5);
        float2 center=float2(11.5+side*halfSpace,-35.+side*5.*v.face.z);
        float h=mix(42.+v.emotion.y*7.-side*v.face.z*10.,15.,v.emotion.x);
        float dist=patchEye(local,float4(center,side*.05*v.emotion.x,h),side,eye);
        float delight=v.emotion.w;
        if (delight>.0) {
            float2 w=local.xy-center;
            float2 z=abs(w);
            float mark=(z.x+z.y+2.*sqrt(z.x*z.y)-35.)*.58;
            dist=mix(dist,mark,delight);
        }
        c=pigment(c,eyes,dist*v.body.w,aa,body);
        if (v.emotion.z>0.) {
            float2 u=local.xy-float2(11.5+side*91.,2.);
            float amount=v.emotion.z;
            c=pigment(c,pink,rounded(u,float2(19.,7.5)*amount,7.*amount)*v.body.w,aa,amount*body);
        }
    }
    return c;
}
float4 palm(float4 c,float2 p,float4 h,float3 color,float aa) {
    float2 d=(p-h.xy)/float2(1.+h.w,1.-h.w);
    return dotAt(c,d,h.z,color,aa);
}

fragment half4 draw(Stage v [[stage_in]],constant Input &s [[buffer(0)]]) {
    float pixel=512./s.canvas.x;
    float aa=.72*pixel;
    float2 p=v.position.xy*pixel-float2(256.,240.);
    int part=int(s.canvas.z);
    bool dark=s.canvas.y>.5,detail=s.beats.w>.5;
    float t=s.canvas.w;
    float3 fur=dark?float3(.939,.939,.942):float3(.048,.048,.054);
    float3 eyes=dark?float3(.106):float3(1.);
    float3 grip=dark?float3(.755,.755,.774):float3(.18,.18,.195);
    float4 c=float4(0.);
    float2 q=(p-v.body.xy)/v.body.zw;
    float d=length(q)-184.;
    if (v.face.w>0.) {
        float2 a=(p-v.left.xy)/65., b=(p-v.right.xy)/65.;
        d+=v.face.w*exp(-.67*min(dot(a,a),dot(b,b)));
    }
    if (part==6) {
        float2 contact=(p-v.a.xy)/73.;
        d+=v.a.z*exp(-.81*dot(contact,contact));
    }
    float body=coverage(d*v.body.w,aa);
    c=ink(c,fur,body);
    if (body>0.) c=portrait(c,p,v,eyes,aa,body);
    if (part==3) c=paintGarden(c,p,v,t,aa,dark,detail);
    else c=paintPlay(c,p,v,part,t,aa,dark,detail);
    c=palm(c,p,v.right,grip*(dark?.966:.89),aa);
    c=palm(c,p,v.left,grip,aa);
    if (part==0 || part==4) c=front(c,p,v,part,t,aa,detail);
    if (part==6 && detail) c=delight(c,p,v,t,aa);
    return half4(c);
}
} // namespace Theatre
