#include "Theatre.metal"

// Each half is performed in local coordinates, with the glass at x = 256.
// No live state. The same clock drives both sides of the contact and wipe.
namespace Duet {
using namespace Theatre;

void encounter(thread Pose &v,float t,bool echo) {
    float meet=gate(.17,.57,1.76,2.17,t);
    float tip=wave(.34,.72,1.18,t);
    float hi=gate(.85,1.16,1.72,2.01,t);
    float waveHi=hi*sin(17.*(t-1.22));
    float u=t-(echo?.45:0.);
    float hide=gate(1.93,2.19,2.72,3.01,u);
    float peek=gate(2.31,2.49,2.67,2.92,u);
    float hands=rise(.84,1.16,t)*(1.-rise(2.79,3.14,u));
    float left=gate(1.79,2.08,2.88,3.20,u);

    v.center=float2(23.*meet+4.*waveHi+10.*peek,6.*tip-14.*hi+12.*hide);
    v.squash=.055*tip-.047*hi+.016*waveHi+.081*hide;
    v.angle=-.212*tip+.132*hi+.051*waveHi+.11*peek;
    v.aim=float2(.391*meet-.37*hi+.08*peek,.055*meet+.027*hi);
    v.asymmetric=tip;
    v.close=wave(.59,.68,.79,t)+gate(1.94,2.14,2.27,2.48,u);
    v.wink=gate(1.13,1.34,1.59,1.81,t);
    v.blush=.82*hi;
    v.surprise=peek;
    float2 a=mix(float2(-126.,114.),float2(-41.,-20.),hide)+float2(22.,1.)*peek;
    float2 b=mix(float2(145.,92.),float2(196.+8.*waveHi,-77.-17.*waveHi),hi);
    b=mix(b,float2(68.,-19.),hide)+float2(106.,89.)*peek;
    v.left=float4(a,left*(45.+18.*hide),.065*hide);
    v.right=float4(b,hands*(44.+21.*hide-8.*peek),.055*hide);
}

void bluff(thread Pose &v,float t,bool echo) {
    float stare=gate(2.81,3.11,3.64,4.09,t);
    float caught=gate(3.35,3.60,3.99,4.44,t);
    float doubt=gate(3.44,3.89,4.22,4.49,t);
    float pout=gate(4.22,4.70,5.59,6.27,t);
    float pretend=gate(4.38,4.96,5.88,6.27,t);
    float check=gate(5.11,5.48,5.81,6.02,t);
    float back=wave(5.82,6.09,6.34,t);
    float jolt=wave(6.04,6.32,6.64,t);
    float squeeze=wave(6.34,6.50,6.72,t);
    float jump=wave(5.98,6.22,6.42,t);
    float reach=gate(3.63,4.03,6.03,6.42,t);
    float twitch=sin(17.*t)*wave(3.67,4.04,4.59,t);
    if (!echo) {
        v.center+=float2(18.*stare+29.*doubt-29.*pout+18.*check,
                         8.*doubt+11.*pout-7.*check+15.*back);
        v.angle+=.18*stare-.23*doubt-.18*pout+.14*check;
        v.aim+=float2(.431*stare+.30*doubt-.49*pout+.84*check,.13*pout-.12*doubt);
        v.dots=gate(2.81,3.11,3.32,3.62,t);
        v.asymmetric=-doubt;
        v.a.x=.489*doubt;
        v.close+=wave(3.47,3.56,3.67,t)+pout*(1.-check);
        v.a.y=check;
        v.squash+=.048*stare+.064*pout+.10*back;
        v.surprise+=.65*check;
    } else {
        float avoid=gate(3.68,3.91,4.41,4.78,t);
        float wobble=sin(7.2*t)*pretend;
        v.center+=float2(-13.*caught-16.*avoid-18.*pretend,4.*twitch+17.*pretend+6.*wobble);
        v.aim+=float2(.41*caught-.76*avoid+.28*check,.241*avoid-.16*check);
        v.angle+=.117*caught-.143*avoid-.24*pretend+.054*wobble;
        v.squash+=.029*twitch+.084*pretend+.035*wobble;
        v.close+=wave(3.64,3.71,3.83,t);
        v.rest=pretend*(1.-check);
        v.a.y=check;
        v.a.x=.27*check;
        v.dots=avoid;
        v.surprise+=caught;
        v.blush+=.73*avoid;
    }
    float weight=echo?pretend:pout;
    if (reach>0.) {
        float2 arms=v.center+float2(echo?-12.:12.,105.-28.*weight);
        float2 a=arms+float2(-59.+32.*weight+6.*twitch,11.+10.*weight);
        float2 b=arms+float2(59.-36.*weight-6.*twitch,-14.*weight);
        if (echo) {
            a=mix(a,v.center+float2(-123.,61.),pretend);
            b+=float2(78.,42.)*pretend;
        }
        v.left=float4(a,47.*reach,.06*weight);
        v.right=float4(b,(46.+6.*weight)*reach,.05*weight);
    }
    v.center.y+=-23.*jump+14.*squeeze;
    v.angle+=.125*jolt;
    v.aim+=float2(.38*jolt,.05*jump);
    v.surprise+=jolt;
    v.close+=squeeze;
    v.squash+=-.087*jump+.106*squeeze;
}

void truce(thread Pose &v,float t,bool echo) {
    float u=t-(echo?0.:.145);
    float laugh=gate(6.44,6.74,7.28,7.76,u);
    float chuckle=sin(21.*u)*laugh;
    float wait=gate(7.42,7.84,8.55,8.86,t);
    float draw=wave(8.06,8.38,8.73,t);
    float offer=echo?gate(7.48,7.97,9.04,9.53,t):gate(8.39,8.73,9.04,9.53,t);
    float contact=wave(8.62,8.77,9.06,t);
    float recoil=bump(t-8.75,18.,5.9)*(1.-rise(9.49,10.05,t));
    float lean=gate(8.38,8.73,8.91,9.39,t);
    float observe=gate(9.07,9.45,10.16,10.53,u);
    float turnHand=sin(11.1*(u-9.51))*observe;
    float delighted=wave(10.12,10.38,10.74,u);
    float springUp=wave(10.43,10.72,11.07,u);
    float nest=rise(10.61,11.17,t);
    float snuggle=wave(10.93,11.24,11.64,t)+.72*wave(11.69,11.94,12.38,t);
    float smile=rise(10.62,11.01,u);
    v.center+=float2(12.*laugh+8.*chuckle+19.*offer+21.*lean-17.*recoil
        -(!echo?27.*draw:0.)+17.*observe+nest*73.+7.*snuggle,
        -9.*laugh+9.*chuckle+10.*draw+10.*contact-9.*recoil+8.*observe-
        8.*delighted-18.*springUp+5.*snuggle);
    v.squash+=.044*chuckle+.055*draw+.067*contact-.055*recoil-.052*delighted
        -.057*springUp+.049*snuggle;
    v.angle+=.12*laugh+.051*chuckle+.064*wait+.117*offer-.046*recoil-.12*observe
        +.072*turnHand+.141*nest+.073*snuggle;
    v.aim+=float2(.16*laugh+.32*wait+.17*offer+.14*lean+.121*observe-.063*turnHand-.171*nest,
        .05*chuckle-.168*wait-.15*offer-.193*observe+.12*delighted);
    v.dots+=(!echo?.82*wait:0.);
    v.blush+=laugh+.71*offer+.96*smile;
    v.smile+=laugh+.48*contact+smile;
    v.asymmetric+=!echo?.83*wait:.44*wait;
    v.close+=contact+wave(9.64,9.74,9.83,u);
    v.surprise+=.68*observe+.66*delighted;
    v.astonished=delighted;
    float palms=gate(6.45,6.81,7.32,7.79,u);
    float hand=gate(echo?7.35:7.86,echo?7.69:8.19,10.42,10.78,t);
    float finalHands=rise(10.4,10.93,t);
    if (t>6.45) {
        float2 a=v.center+float2(-69.-10.*chuckle,82.+8.*chuckle);
        float2 b=v.center+float2(76.+11.*chuckle,71.-10.*chuckle);
        float r=max(palms,hand);
        float2 searching=v.center+float2(101.-61.*draw,99.+17.*draw);
        b=mix(b,searching,hand);
        b=mix(b,float2(207.-6.*contact,60.+7.*recoil),offer);
        b=mix(b,v.center+float2(110.+16.*turnHand,115.+14.*turnHand),observe);
        a=mix(a,v.center+float2(-129.,84.-16.*snuggle),finalHands);
        b=mix(b,float2(206.-5.*snuggle,75.-8.*snuggle),finalHands);
        v.left=float4(a,46.*max(palms,finalHands),.059*chuckle);
        v.right=float4(b,49.*max(max(r,finalHands),offer),.126*contact+.106*snuggle);
    }
    v.b=float4(620.*rise(8.735,9.71,t),contact,observe,delighted);
    v.c=float4(0.,snuggle,laugh,echo?1.:0.);
}

vertex Stage perform(uint id [[vertex_id]], constant Input &s [[buffer(0)]]) {
    float t=s.canvas.w;
    bool echo=s.canvas.y>.5;
    Pose v={};
    v.zoom=1.;
    encounter(v,t,echo);
    bluff(v,t,echo);
    truce(v,t,echo);
    Stage result=project(id,v);
    // The two hands meet exactly at the seam, even at full extension.
    if (t>7.48) result.right=v.right;
    return result;
}

fragment half4 draw(Stage v [[stage_in]],constant Input &s [[buffer(0)]]) {
    float pixel=512./s.canvas.x;
    float aa=.72*pixel;
    float2 p=(v.position.xy-float2(s.beats.z,0.))*pixel-float2(256.,240.);
    bool echo=v.c.w>.5;
    if (echo) p.x=-p.x;
    float2 meet=float2(256.,60.);
    float band=length(p-meet)-v.b.x;
    float flip=coverage(band,aa)*saturate(v.b.x);
    float night=echo?1.-flip:flip;
    float3 bg=mix(float3(1.),float3(.082,.082,.09),night);
    float3 fur=mix(float3(.048,.048,.054),float3(.939,.939,.942),night);
    float3 eyes=mix(float3(1.),float3(.106),night);
    float3 grip=mix(float3(.18,.18,.195),float3(.755,.755,.774),night);
    float d=length((p-v.body.xy)/v.body.zw)-184.;
    float body=coverage(d*v.body.w,aa);
    float4 c=ink(float4(bg,1.),fur,body);
    if (body>0.) c=portrait(c,p,v,eyes,aa,body,v.a.x,v.a.y);
    c=palm(c,p,v.right,grip*.917,aa);
    c=palm(c,p,v.left,grip,aa);
    float t=s.canvas.w;
    float k=gate(8.72,8.83,9.45,9.70,t);
    if (s.beats.w>.5 && k>0.) c=pigment(c,gold,abs(band)-5.8*k,aa,k);
    if (s.beats.w>.5) for (int i=0;i<3;i++) {
        float z=phase(t,8.69+.047*i,9.44+.068*i);
        float2 q=meet+float2(-39.-87.*z,-59.-109.*z)*float2(1.+.43*i,i==2?-.88:1.-.49*i);
        c=sparkle(c,p-q,(i==1?15.:28.)*wave(0.,.31,1.,z),i==1?pink:gold,aa);
    }
    float g=rise(10.99,11.84,t);
    float2 heartPos=float2(256.,-84.-91.*g);
    float r=(34.+4.*v.c.y)*pop(t,11.05,12.76,.28);
    c=love(c,p-heartPos,r,red,aa);
    return half4(c);
}
} // namespace Duet
