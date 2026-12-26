#include <metal_stdlib>
using namespace metal;

namespace OneTwo {
struct Input {
    float4 canvas, gaze, follow, activity, hands, accent, clocks, beats, reactions, moment;
    float4 touchEyes, touchBody, touchState, touchJoy;
};
struct Vertex {
    float4 position [[position]];
    float4 body [[flat]];       // offset, scale
    float4 left [[flat]];       // x, y, rotation, height
    float4 right [[flat]];
    float4 eyes [[flat]];       // blink, smile, wink, curiosity
    float4 expression [[flat]]; // writing, concern, pen tilt, body tilt
    float4 palms [[flat]];      // left xy, right xy
    float4 size [[flat]];       // hand sizes, pencil, squeeze
    float4 drop [[flat]];
    float4 star [[flat]];
    float4 cheer [[flat]];
    float4 orbit [[flat]];      // cos/sin of horizontal and vertical gaze
    float4 acting [[flat]];     // gathered lids, wink, pen focus, surprise
    float4 contact [[flat]];    // cheek, drop, left and right hand pressure
    float4 cues [[flat]];       // idea, catch eye blend, blush, palm pressure
    float4 catchLeft [[flat]], catchRight [[flat]];
    float4 propA [[flat]], propB [[flat]], propC [[flat]];
    float4 propD [[flat]], propE [[flat]], propF [[flat]];
    float4 dimple [[flat]];     // pressed edge, depth, wink
};

float rise(float a, float b, float t) { return smoothstep(a, b, t); }
float wave(float a, float b, float c, float t) {
    return rise(a,b,t) * (1.0 - rise(b,c,t));
}
float gate(float a, float b, float c, float d, float t) {
    return rise(a,b,t) * (1.0 - rise(c,d,t));
}
float2 turn(float2 p, float a) {
    return float2(p.x*cos(a) + p.y*sin(a), p.y*cos(a) - p.x*sin(a));
}

// V1's 3.6 s writing phrases, in the original 512-unit drawing space.
// x is time, y/z are the grip's movement, w is its angular displacement.
constant float4 strokes[] = {
    {0,0,-3,0}, {.16,0,-3,0}, {.27,4,4,1.6}, {.41,13,-1,-1.4},
    {.53,6,5,2.2}, {.69,22,0,-1.6}, {.83,13,4,1.5}, {1,28,-1,-1.2},
    {1.12,28,-6,-1.8}, {1.29,28,-6,-1.8}, {1.41,18,5,2}, {1.58,33,-1,-1.5},
    {1.72,23,4,1.8}, {1.89,36,-1,-1.4}, {2.03,29,5,2.3}, {2.19,35,0,-.8},
    {2.31,35,-6,-1.6}, {2.48,35,-6,-1.6}, {2.62,24,4,1.8}, {2.77,33,-1,-1.1},
    {2.91,23,5,2}, {3.05,30,0,-.7}, {3.18,30,-6,-1}, {3.44,0,-3,0}, {3.6,0,-3,0}
};
float3 phrase(float t) {
    t = fmod(max(t, 0.), 3.6);
    for (uint j=1; j<sizeof(strokes)/sizeof(strokes[0]); ++j) {
        if (t<=strokes[j].x) {
            float4 a = strokes[j-1], b = strokes[j];
            float k = (t-a.x)/(b.x-a.x);
            k = k*k*k*(10.+k*(-15.+6.*k));
            return mix(a.yzw,b.yzw,k);
        }
    }
    return strokes[0].yzw;
}

// The daily character and the theatre share one artboard, projection and ink.
float coverage(float distance, float feather) {
    return 1.-smoothstep(-feather,feather,distance);
}
float line(float2 p,float2 a,float2 b) {
    float2 v = b-a;
    return length(p-a-v*saturate(dot(p-a,v)/max(.0001,dot(v,v))));
}
float rounded(float2 p,float2 halfSize,float corner) {
    float2 d = abs(p)-halfSize+corner;
    return length(max(d,0.))+min(0.,max(d.x,d.y))-corner;
}

// Invert the V1 tangent-plane eye projection locally. The body itself is flat ink.
// For a short arc a, a/sin(a) = 1 + (1-cos(a))/3 + 2(1-cos(a))²/15 + …
float2 onFace(float2 p, float2 center) {
    constexpr float r2 = 184.*184.;
    float z = sqrt(max(0.,r2-dot(p,p)));
    float cz = sqrt(max(0.,r2-dot(center,center)));
    float cs = clamp((dot(p,center)+z*cz)/r2,-1.,1.);
    float d = 1.-cs;
    return (p-center*cs)*(1.+d*(1./3.+d*(2./15.)));
}

float starDistance(float2 p,float r) {
    constexpr float sector = 1.25663706;
    float a = atan2(p.x,-p.y+.00001);
    a = abs(a-sector*floor(a/sector+.5));
    float2 v = length(p)*float2(sin(a),cos(a));
    float2 top = float2(0.,.84*r);
    float2 base = float2(.224,.309)*r;
    float2 d = base-top, n=v-top;
    return line(v,top,base)*(d.x*n.y>d.y*n.x ? 1. : -1.)-.155*r;
}
float dropDistance(float2 p,float r) {
    // Circle tangent to a tapered tip.
    p.x = abs(p.x);
    p.y -= .56*r;
    constexpr float k = .48;
    constexpr float f = .8772685;
    return p.x*k < -p.y*f ? p.x*f-p.y*k-r : length(p)-r;
}
float4 ink(float4 under,float3 paint,float opacity) {
    return mix(under,float4(paint,1.),saturate(opacity));
}
// Undo yaw, then pitch. Rejecting the far hemisphere prevents a second eye
// appearing along the opposite edge of the disk.
float3 localSurface(float2 p,float4 orbit) {
    float z=sqrt(max(0.,184.*184.-dot(p,p)));
    float x=p.x*orbit.x-z*orbit.y;
    z=p.x*orbit.y+z*orbit.x;
    return float3(x,p.y*orbit.z+z*orbit.w,z*orbit.z-p.y*orbit.w);
}

// Rounded upright ink strokes flatten into expressive arcs with an unbroken
// centerline. The wink has a long outer flick and a much flatter lid than a smile.
float patchEye(float3 local,float4 pose,float side,Vertex v) {
    if (local.z<0. || any(abs(local.xy-pose.xy)>float2(75.,79.))) return 100.;
    float2 p=turn(onFace(local.xy,pose.xy),pose.z);
    float wink=side>0. ? v.eyes.z : 0.;
    float smile=v.eyes.y;
    float squeeze=v.acting.x;
    float expression=saturate(wink+smile+squeeze);
    float closure=max(expression,saturate(v.eyes.x));
    float radius=mix(15.+v.acting.w-1.15*side*v.eyes.w,8.9,rise(0.,.65,closure));
    float pen=v.expression.x;
    float lengthY=max(0.,pose.w-15.)*(1.-rise(.0,.49,closure));
    float span=rise(.39,1.,closure)*(15.+wink*18.+smile*15.+squeeze*11.);
    if (pen>0.) {
        // Narrow vertically before the horizontal stroke grows. Rounding by the
        // shorter extent preserves a capsule even on a half-cancelled swipe.
        lengthY*=1.-rise(0.,.69,pen);
        span=mix(span,32.,rise(.26,1.,pen));
        float overlap=min(span,lengthY);
        radius=mix(radius,10.,pen)+overlap;
        lengthY-=overlap;
        span-=overlap;
    }
    float openEye=rounded(p,float2(span,lengthY)+radius,radius);
    float lid=rise(.39,.97,closure);
    if (v.acting.z>0. && pen<.001) {
        float cap=-pose.w+v.acting.z*71.;
        float d=cap-side*p.x*.05-p.y;
        float h=saturate(.5+.5*(d-openEye)/12.);
        float intent=mix(openEye,d,h)+12.*h*(1.-h);
        openEye=mix(openEye,intent,(1.-lid)*rise(0.,.041,v.acting.z));
    }
    if (span<.01 || expression<.01) return openEye;
    float bend=lid*(smile*20.+wink*9.-squeeze*6.);
    float2 q=turn(p,-.32*wink-.12*squeeze*side);
    q=float2(abs(q.x),bend<0. ? -q.y:q.y);
    float sag=abs(bend);
    if (sag<.08) return openEye;
    float r=(span*span+sag*sag)/(2.*sag);
    q.y-=r-sag*.5;
    float2 tip=float2(span,sag-r);
    float arc=q.x*(-tip.y)>span*(-q.y) ? length(q-tip) : abs(length(q)-r);
    return mix(openEye,arc-radius,rise(.45,.94,expression));
}
float shine(float2 p,float extent,float aa) {
    float2 a=abs(p);
    return coverage(a.x+a.y+2.35*sqrt(a.x*a.y)-extent,aa);
}
} // namespace OneTwo
