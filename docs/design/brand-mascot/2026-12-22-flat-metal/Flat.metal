#include <metal_stdlib>
using namespace metal;

namespace OneTwo {
struct Input {
    float4 canvas, gaze, follow, activity, hands, accent, clocks, beats;
};
struct Vertex {
    float4 position [[position]];
    float4 body [[flat]];       // offset, scale
    float4 left [[flat]];       // x, y, rotation, relative width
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
    float4 cues [[flat]];       // idea, catch eye blend
    float4 catchLeft [[flat]], catchRight [[flat]];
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

float4 eyePose(float side,float2 look,float curious,float grin,float pen,float focus,
               float worry,float character,float2 writingOffset) {
    float far = side*look.x;
    float x = 11.5 + 61.*look.x + side*(43.5 - 5.*look.x*look.x + 13.*grin);
    float y = -35. - 29.*look.y - 4.5*far*look.y - 4.*grin;
    float angle = -look.x*(.11 + .065*look.y);
    float scale = 1. - .112*far;
    y += side*curious*(4.+4.*character);
    float2 center = mix(float2(x,y), float2(-26.+side*63.,1.), worry);
    center = mix(center, float2(-15.+side*73.,28.5+side*6.5)+writingOffset, pen);
    float pitch = side<0. ? .227+focus*.052 : -.087-focus*.018;
    return float4(center,mix(angle*(1.-worry),pitch,pen),mix(scale,1.,pen+worry));
}

#include "Acting.h"

// Everything shared by the pixels of a pose runs only on the three vertices.
vertex Vertex perform(uint id [[vertex_id]], constant Input &s [[buffer(0)]]) {
    Vertex out = {};
    out.position = float4(id==1 ? 3. : -1., id==2 ? 3. : -1., 0., 1.);
    float t = s.canvas.w;
    float character = min(1.,s.canvas.z*.5);
    bool playful = s.canvas.z>1.5;
    float breathe = sin(t*6.2831853/3.25);
    float pen = s.activity.x, focus = s.activity.y, worry = s.activity.z, think = s.activity.w;
    float penHand = s.hands.x, moving = s.hands.y, chin = s.hands.w;
    float wink = s.accent.x, cheer = s.accent.y;
    float step = s.clocks.x, d = s.clocks.y, h = s.clocks.z, thought = s.accent.z;
    float3 writing = phrase(step);
    float weight = saturate(phrase(step-.055).y/5.)*moving;
    float2 writingOffset = character*float2((phrase(step+.065).x-12.)*.28*focus,
                                           4.*focus-3.*(pen-focus));
    float anticipation = wave(0.,.14,.29,h)*cheer;
    float leap = wave(.14,.39,.64,h)*cheer;
    float landing = wave(.52,.66,.86,h)*cheer;
    float present = gate(.49,.76,1.36,1.75,h)*cheer;
    float catchIt = playful ? present : 0.;
    float smile = s.gaze.w + cheer*gate(playful ? .55 : .10,playful ? .82 : .26,
                                       playful ? 1.18 : .73,playful ? 1.47 : 1.01,h);
    float c = s.gaze.z;
    float react = wave(.08,.24,.51,s.clocks.w)*wink;
    float breath = breathe*(1.-pen-worry-cheer)*(.9+character);
    float squash = .008*weight + (.018+.047*character)*(landing+anticipation)
                   - (.011+.033*character)*leap;
    float nod = -character*(5.*s.follow.w+6.*react+3.*s.follow.z);
    float2 follow = s.follow.xy;
    float2 offset = float2(2.8*character*follow.x,breath+nod+3.6*weight
                            + (8.+3.*character)*(anticipation+landing)-(18.+12.*character)*leap);
    out.body = float4(offset,1.+.55*squash,1.-squash);
    float tilt = character*(-.046*follow.x-.077*s.follow.z+.075*react-.055*think
                            +.075*leap-.047*catchIt);
    float2 look = s.gaze.xy + (s.gaze.xy-follow)*.12;
    look += float2(-.58-.22*rise(.24,.83,thought), -.47+1.13*character*rise(.55,1.16,thought))*think;
    look += float2(.6-.78*character,.25)*wink;
    if (playful) look += float2(.47*wave(.10,.34,.66,h),1.13*leap-.37*landing)*cheer;
    out.left = eyePose(-1.,look,c,smile,pen,focus,worry,character,writingOffset);
    out.right = eyePose(1.,look,c,smile,pen,focus,worry,character,writingOffset);
    float cycle = fmod(t,26.);
    float blink = wave(2.72,2.808,2.95,cycle)+wave(12.81,12.89,13.02,cycle)
                + wave(17.02,17.10,17.23,cycle)+wave(22.35,22.435,22.58,cycle);
    if (playful) blink += wave(3.01,3.073,3.18,cycle);
    if (character<.1) {
        out.left.xy += float2(.5,-13.)*cheer*smile;
        out.right.xy += float2(-23.5,-13.)*cheer*smile;
    }
    out.eyes = float4(blink*(1.-pen-worry-smile-wink), smile, wink, c);
    float penAngle = -.435 + .0174533*writing.z*moving*(1.+character*.55)
                   - (1.-penHand)*.54 + .07*character*(penHand-moving);
    out.expression = float4(pen,worry,penAngle,tilt);

    float lift = 4.*penHand*(1.-penHand);
    float2 near = float2(-132.+writing.x*moving+15.*(1.-penHand),
                        125.+(writing.y+3.)*moving-22.*(1.-penHand)-9.*lift);
    float2 far = float2(108.-14.*(1.-penHand),148.+.8*weight-24.*(1.-penHand));
    float2 pondering = float2(107.-16.*character*rise(.45,1.15,thought),123.+breath-8.*think);
    float2 left = near*penHand;
    float2 right = far*penHand+pondering*chin;
    float2 raised = float2(120.+26.*cheer+18.*leap,96.+14.*cheer-109.*leap+12.*landing);
    float hold = wave(.74,1.05,1.39,h)*catchIt;
    float recoil = wave(.646,.726,.9,h);
    float2 heroL = mix(raised*float2(-1.,1.), float2(-71.+7.*hold,112.-7.*hold-6.*recoil),catchIt);
    float2 heroR = mix(raised-float2(0.,30.*character*wave(.15,.30,.57,h)),
                       float2(82.-6.*hold,103.-8.*hold-6.*recoil),catchIt);
    if (playful) {
        float reach = gate(.21,.45,.59,.77,h)*cheer;
        heroR = mix(heroR,float2(186.,94.+4.*landing),reach);
    }
    float a = penHand+cheer, b = penHand+chin+cheer;
    out.palms = float4((left+heroL*cheer)/max(a,.001),(right+heroR*cheer)/max(b,.001));
    out.size = float4(54.*penHand+cheer*(58.-9.*catchIt),
                      50.*penHand+55.*chin+cheer*(57.-9.*catchIt),penHand,weight);

    float slide = rise(.12,1.52,d);
    float bead = gate(.015,.31,1.43,1.72,d)*worry;
    out.drop = float4(126.+14.*slide, -65.+(31.+23.*character)*slide,22.*bead,slide);
    float fall = rise(.337,.652,h);
    float pop = recoil;
    float2 star = float2(135.+35.*wave(.15,.395,.687,h)-128.*rise(.532,.724,h),
                         -87.-55.*wave(.13,.34,.64,h)+184.*fall-11.*pop-6.*hold);
    out.star = float4(star, playful ? (61.+16.*rise(.51,.714,h))*gate(.10,.36,1.36,1.66,h)*cheer : 0.,
                      -.4+1.70*rise(.11,.645,h)-.17*pop);
    out.cheer = float4(h,cheer,character,leap);
    if (s.canvas.z>2.5) act(out,s,float4(heroL,heroR),catchIt);
    return out;
}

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

float eyeDistance(float2 p,float4 pose,float side,float4 e,float2 role,float smallSmile) {
    p -= pose.xy;
    if (max(abs(p.x),abs(p.y))>83.) return 100.;
    float wink = e.z*(side>0. ? 1. : 0.);
    float grin = e.y+wink, pen = role.x, stress = role.y;
    float amount = saturate(grin+pen+stress);
    float2 wrapped = onFace(p+pose.xy,pose.xy);
    p = turn(mix(wrapped,p,amount),pose.z);
    float blink = saturate(e.x);
    float curiosity = e.w*side;
    float w = 15.*pose.w*(1.-.065*curiosity);
    float h = (42.-6.7*curiosity)*(1.-.045*side*e.w);
    float shut = rise(.0,.50,amount);
    float across = rise(.45,.98,amount);
    // A single contour goes from a vertical capsule to a stroke. Never dissolve
    // the eyes into a second drawing or shrink them to a zero area path.
    float radius = mix(mix(w,7.,blink),10.*pen+8.4*grin+6.5*stress+
                        9.*(1.-amount),shut);
    float span = (32.*pen+((30.-6.*smallSmile)*e.y+24.*wink)+18.*stress)/max(.001,amount);
    float width = mix(11.*rise(.64,1.,blink),span,across);
    float height = (h-w)*(1.-rise(0.,.67,blink))*(1.-shut);
    float dist = rounded(p,float2(width,height)+radius,radius);
    if (grin>0.001 && width>0.01) {
        float sag = ((22.-10.*smallSmile)*e.y+26.*wink)*across;
        // Circular cap with rounded ends. Mirror the x coordinate to test
        // which endpoint is closest without selecting an arc across a seam.
        float r = (width*width+sag*sag)/max(.001,2.*sag);
        float2 mid = float2(0.,r-.50*sag);
        float2 q = float2(abs(p.x),p.y)-mid;
        float2 tip = float2(width,.50*sag)-mid;
        float arc = q.x*(-tip.y) > tip.x*(-q.y) ? length(q-tip) : abs(length(q)-r);
        dist = mix(dist,arc-radius,rise(.52,.98,grin));
    }
    if (stress>.001) {
        float2 q = float2(p.x*side,abs(p.y));
        float chevron = line(q,float2(-width,0.),float2(width,31.*across));
        dist = mix(dist,chevron-radius,rise(.4,1.,stress));
    }
    return dist;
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
float4 pencil(float4 c,float2 q,float a,float full,float aa,bool dark,bool story) {
    if (full<.006) return c;
    q = turn(q,a)/full;
    if (abs(q.x)>20.+aa/full || abs(q.y)>125.+aa/full) return c;
    float3 wood = dark ? float3(.78,.74,.65) : float3(.87,.82,.74);
    float3 paint = dark ? float3(.39) : float3(.714,.698,.666);
    float3 lead = dark ? float3(.94) : float3(.055);
    if (story) {
        paint=dark ? float3(.345,.354,.4) : float3(.87,.83,.75);
        paint=mix(paint,float3(1.,.385,.30),1.-rise(-80.,-77.,q.y));
    }
    float rod = rounded(q+float2(0.,10.),float2(11.,89.),3.4);
    float tip = max((abs(q.x)-.285*(119.-q.y))*.962,76.-q.y);
    paint = mix(paint,wood,rise(76.,79.,q.y));
    paint = mix(paint,lead,rise(104.,107.,q.y));
    return ink(c,paint,coverage(min(rod,tip)*full,aa));
}
float4 hand(float4 c,float2 q,float r,float aa,float3 base,bool dark,bool familiar) {
    if (r<.01) return c;
    float mask = coverage(length(q)-r,aa);
    float3 color = base;
    if (familiar) {
        float k = saturate(.69-.38*(q.x+q.y)/r);
        color = float3(dark ? mix(.73,.94,k) : mix(.045,.172,k));
    }
    return ink(c,color,mask*min(1.,r/aa));
}

#include "Expressions.h"

fragment half4 draw(Vertex v [[stage_in]],constant Input &s [[buffer(0)]]) {
    float pixel = 512./s.canvas.x;
    float aa = .68*pixel;
    float2 p = v.position.xy*pixel-float2(256.,240.);
    bool dark = s.canvas.y>.5, familiar=s.canvas.z<.5;
    float2 q = (p-v.body.xy)/v.body.zw;
    float2 face = turn(q,v.expression.w);
    float3 paint = dark ? float3(.939,.939,.942) : float3(.048,.048,.054);
    if (familiar) {
        float k = saturate(.54-.00188*(q.x+q.y));
        paint = float3(dark ? mix(.835,.941,k) : mix(.012,.063,k));
    }
    float3 eyes = dark ? float3(.106) : float3(1.);
    float3 grip = dark ? float3(.76,.76,.775) : float3(.172,.172,.184);
    float3 gold = dark ? float3(1.,.685,.074) : float3(1.,.747,.061);
    bool story = v.orbit.x>0.;
    float rim = length(q)-184.;
    if (story) {
        float2 gap=(p-v.palms.zw)/float2(63.,54.);
        rim += (26.*v.contact.x+9.*v.contact.y)*exp(-.52*dot(gap,gap));
    }
    float body = coverage(rim,aa);
    float4 c = float4(paint*body,body);
    if (story && body>0.) {
        float3 local=localSurface(face,v.orbit);
        float d=min(patchEye(local,v.left,-1.,v),patchEye(local,v.right,1.,v));
        if (v.cues.y>0.) {
            float4 cheerEyes=float4(v.eyes.xy,0.,0.);
            float target=min(eyeDistance(face,v.catchLeft,-1.,cheerEyes,float2(0.),0.),
                             eyeDistance(face,v.catchRight,1.,cheerEyes,float2(0.),0.));
            d=mix(d,target,v.cues.y);
        }
        c=ink(c,eyes,coverage(d,aa)*body);
    } else if (body>0.) {
        float small = familiar ? v.cheer.y : 0.;
        float d = min(eyeDistance(face,v.left,-1.,v.eyes,v.expression.xy,small),
                      eyeDistance(face,v.right,1.,v.eyes,v.expression.xy,small));
        c = ink(c,eyes,coverage(d,aa));
        if (v.drop.z>.01) {
            float2 z = turn(q-v.drop.xy,-.16+.2*v.drop.w);
            float wet = coverage(dropDistance(z,v.drop.z),aa)*saturate(v.drop.z/aa);
            c = ink(c,dark ? float3(.38) : eyes,wet*body);
        }
    }
    if (v.cheer.y>.001 && !familiar) {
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
    if (story) c=punctuation(c,p,v,s,aa,dark);
    c = pencil(c,p-v.palms.xy,v.expression.z,v.size.z,aa,dark,story);
    c = hand(c,(p-v.palms.zw)/float2(1.+.05*v.contact.w,1.-.07*v.contact.w),v.size.y,aa,grip*(dark ? .974 : .88),dark,familiar);
    c = hand(c,(p-v.palms.xy)/float2(1.+.035*v.contact.z,1.-.055*v.contact.z),v.size.x,aa,grip,dark,familiar);
    return half4(c);
}
} // namespace OneTwo
