#include <metal_stdlib>
using namespace metal;

namespace SubtaskStar {
float ease(float a, float b, float t) { return smoothstep(a,b,t); }
float cover(float d, float aa) { return 1.-ease(-aa,aa,d); }
float line(float2 p,float2 a,float2 b) {
    float2 v=b-a;
    return length(p-a-v*saturate(dot(p-a,v)/max(.000001,dot(v,v))));
}
float circle(float2 p,float r) { return cover(length(p)-r,.22); }
float lobe(float x,float a,float b,float c) {return ease(a,b,x)*(1.-ease(b,c,x));}
float2 polar(float f) {return float2(sin(6.2831853*f),-cos(6.2831853*f));}
float spark(float2 p,float r) {
    float2 a=abs(p);
    return cover(a.x+a.y+2.7*sqrt(a.x*a.y)-r,.38);
}
float2 pathAt(float s,float2 start,float2 end) {
    // Lift off tangentially from the line, arch into the open column, then dock.
    float u=saturate(s);
    float2 ctrl1=start+float2(min(63.,max(8.,(end.x-start.x)*.65)),0.);
    float2 ctrl2=float2(end.x+min(22.,max(0.,(end.x-start.x)*.22)),mix(start.y,end.y,.64)+9.);
    float v=1.-u;
    return start*v*v*v+3.*v*v*u*ctrl1+3.*v*u*u*ctrl2+u*u*u*end;
}
float4 paintOver(float4 base,float3 pigment,float opacity) {
    return mix(base,float4(pigment,1.),saturate(opacity));
}
float4 flight(float4 c,float2 p,float2 start,float2 end,float t,float3 coral,float3 honey) {
    if(t<.32 || t>.74)return c;
    float u=(t-.345)/.305;
    float life=ease(.32,.377,t)*(1.-ease(.633,.715,t));
    float2 h=pathAt(u,start,end);
    // Skip the tail distance loop outside the short active part of the path.
    float2 tailEnd=pathAt(u-.29,start,end);
    if (p.y<min(h.y,tailEnd.y)-14. || p.y>max(h.y,tailEnd.y)+14.) return c;
    float2 v=h;
    float tail=0.;
    for(int k=1;k<=9;k++) {
        float f=float(k)/9.;
        float2 w=pathAt(u-f*.245,start,end);
        float2 seg=w-v;
        float along=saturate(dot(p-v,seg)/max(.00001,dot(seg,seg)));
        float taper=f-(1.-along)/9.;
        tail=max(tail,cover(length(p-v-along*seg)-(1.8-1.5*taper),.27)*(1.-taper)*.82);
        v=w;
    }
    c=paintOver(c,mix(coral,honey,.32),tail*life);
    for(int k=0;k<2;k++) {
        float f=float(k);
        float2 bead=pathAt(u-.185-f*.103,start,end)+float2(-3.-f*3.2,4.-8.5*f)*sin(3.14159*saturate(u));
        c=paintOver(c,k==0?coral:honey,circle(p-bead,1.28-f*.35)*lobe(u,.12,.5,1.08)*.92);
    }
    float2 z=p-h;
    float r=3.22+1.1*lobe(t,.575,.65,.722);
    c=paintOver(c,coral,.17*life*exp(-.033*dot(z,z)));
    c=paintOver(c,mix(coral,honey,.38-.11*z.y),circle(z,r)*life);
    return paintOver(c,float3(1.,.96,.79),circle(z+float2(.71,1.1),1.02)*life*.9);
}
// A rounded five-point star, defined in one mirrored 36-degree wedge.
float starShape(float2 p,float radius,float softness) {
    float sector=1.25663706;
    float a=atan2(p.x,-p.y+.000001);
    float b=abs(a-sector*floor(a/sector+.5));
    float2 z=length(p)*float2(sin(b),cos(b));
    float2 u=float2(0.,.84)*radius;
    float2 v=float2(.224,.309)*radius;
    float2 e=v-u;
    float2 n=z-u;
    float d=length(n-e*saturate(dot(e,n)/max(.000001,dot(e,e))));
    float sd=(e.x*n.y-e.y*n.x>0.?d:-d)-.155*radius;
    return cover(sd,softness);
}
float2 turn(float2 p,float a) {
    return float2(p.x*cos(a)+p.y*sin(a),p.y*cos(a)-p.x*sin(a));
}
float gradientSphere(float2 q) {
    return saturate(1.-length(q+float2(.43,.67))*.65);
}
float3 spherePaint(float2 q,bool dark) {
    float k=gradientSphere(q);
    return dark ? mix(float3(.833,.836,.856),float3(1.),k)
                : mix(float3(.009,.009,.012),float3(.119,.119,.134),k*k);
}
// The last glint springs free, then drops into two waiting hands.
float4 catchStar(float4 c,float2 p,float t,bool dark,float aa) {
    float pinch=lobe(t,.90,1.029,1.141);
    float up=lobe(t,1.032,1.20,1.434);
    float land=lobe(t,1.25,1.432,1.624);
    float look=ease(1.016,1.218,t)*(1.-ease(1.232,1.50,t));
    float blink=lobe(t,1.385,1.455,1.541);
    float show=ease(.944,1.099,t);
    float r=14.34+2.71*(1.-show);
    float2 anchor=float2(-1.15*show,1.37*pinch-4.1*up+1.26*land);
    float2 scale=float2(1.+.045*pinch-.034*up+.068*land,1.-.125*pinch+.070*up-.104*land);
    float2 q=(p-anchor)/scale;
    float body=cover(length(q)-r,aa);
    float3 shell=spherePaint(q/r,dark);
    c=paintOver(c,shell,body);

    float2 eyes=turn(q-float2(1.52+1.84*look,-3.65-1.22*look+.26*land),-.065-.225*look);
    float2 eye=float2(abs(eyes.x)-3.55,eyes.y);
    float h=2.11*ease(1.008,1.135,t)*(1.-blink);
    float mark=length(float2(eye.x,max(abs(eye.y)-h,0.)));
    c=paintOver(c,dark?float3(.075,.067,.068):float3(1.),cover(mark-1.23+.34*blink,aa)*ease(1.,1.085,t));

    float appear=ease(.921,1.102,t);
    float fall=ease(1.142,1.427,t);
    float floatUp=ease(.949,1.179,t);
    float bounce=lobe(t,1.425,1.529,1.725);
    float2 sp=float2(17.35*floatUp-14.45*ease(1.299,1.489,t)+.85*bounce,
                    -15.45-4.15*floatUp+28.73*fall-1.22*bounce);
    float sr=appear*(7.34+1.01*up+.41*land);
    float2 z=turn(p-sp,.122+1.25664*floatUp-.15*fall+.19*bounce);
    if(appear>.001) {
        float glow=exp(-dot(z,z)*.009)*(1.-ease(28.,32.,max(abs(p.x),abs(p.y))));
        c=paintOver(c,float3(1.,.619,.066),glow*(.17*up+.10*body));
        float sd=starShape(z-float2(.08,.61),sr+.11,aa);
        c=paintOver(c,float3(.855,.341,.032),sd*appear);
        float3 gold=mix(float3(1.,.592,.052),float3(1.,.914,.342),saturate(.56-.067*z.y-.028*z.x));
        c=paintOver(c,gold,starShape(z,sr,aa)*appear);
    }

    float grasp=ease(1.164,1.452,t);
    float hands=ease(1.048,1.21,t);
    for(int i=0;i<2;i++){
        float side=i==0?-1.:1.;
        float2 start=float2(side*11.+3.*look,4.-(side>0.?12.:5.3)*look);
        float2 stop=float2(2.45+side*6.52,9.82-.62*side-1.1*bounce);
        float2 center=mix(start+anchor,stop,grasp)+float2(i==1?5.65*lobe(t,1.204,1.327,1.477):0.,0.);
        float2 m=p-center;
        float hr=3.89*hands;
        float shade=cover(length(m-float2(.13,.62))-hr,aa+.54);
        c=paintOver(c,dark?float3(.49,.49,.54):float3(.0),shade*.39*hands*body);
        float k=gradientSphere(m/3.89);
        float3 mitt=dark ? mix(float3(.844,.848,.857),float3(1.),k)
                         : mix(float3(.042,.04,.042),float3(.256,.253,.261),k*k);
        c=paintOver(c,mitt,cover(length(m)-hr,aa)*hands);
    }
    return c;
}
// Keep the rounded ends separate until the final step.
float visibleArc(float f) {
    return f-.033*ease(.92,.976,f)*(1.-ease(.99,1.,f));
}
float4 dial(float4 c,float2 p,float progress,float hit,float t,float3 coral,float3 honey,bool dark,float aa) {
    if(max(abs(p.x),abs(p.y))>33.)return c;
    float arrive=lobe(hit,.53,.664,.84);
    float heat=max(arrive,lobe(hit,.615,.785,1.));
    float2 q=p/float2(1.+.052*arrive,1.-.043*arrive);
    float r=length(q);
    float rad=15.65;
    float thickness=1.43;
    float visual=visibleArc(progress);
    float2 tip=polar(visual)*rad;
    float angle=atan2(q.x,-q.y+.00001)/6.2831853;
    if(angle<0.)angle+=1.;
    float d=angle<=visual ? abs(r-rad) : min(length(q-tip),length(q+float2(0.,rad)));
    float3 track=dark ? float3(.28,.283,.30):float3(.899,.902,.915);
    float4 plain=c;
    c=paintOver(c,track,cover(abs(r-rad)-thickness,aa));
    float head=length(q-tip);
    float bead=heat*exp(-head*head*.034);
    float3 paint=mix(coral,honey,.87*bead);
    c=paintOver(c,paint,cover(d-thickness-1.43*bead,aa)*ease(0.,.007,progress));
    c=paintOver(c,honey,circle(q-tip,1.55+1.65*heat)*heat);
    if(t<.862)return c;
    float close=ease(.87,1.019,t);
    float hole=14.24*(1.-close);
    float inkFill=circle(q,17.06)*(1.-circle(q-float2(0.,3.3*sin(close*3.14159)),hole)*(1.-ease(.96,1.,close)));
    c=paintOver(c,coral,inkFill*ease(.867,.92,t));
    float join=ease(.904,1.042,t);
    float4 ball=catchStar(plain,p,t,dark,aa);
    c=mix(c,ball,join);
    float wave=lobe(t,1.018,1.167,1.49);
    float size=16.+10.*ease(.998,1.378,t);
    c=paintOver(c,coral,cover(abs(length(p)-size)-.48,.21)*wave*.23*(1.-ease(0.,.7,p.x/20.)));
    for(int i=0;i<5;i++) {
        float phase=saturate((t-1.08-.031*float(i%3))/.482);
        float life=lobe(phase,0.,.32,1.);
        float2 ray=polar(i==0?.72:(i==1?.858:(i==2?.93:(i==3?.218:.31))));
        float2 pos=ray*(16.+(1.-pow(1.-phase,2.5))*(i%2==0?12.8:9.7));
        pos.y+=phase*phase*4.-3.;
        float a=i==1||i==3 ? spark(p-pos,4.85*life) : cover(line(p,pos,pos+ray*2.12*life)-.82*life,.22);
        c=paintOver(c,i%2==0?coral:honey,a*life);
    }
    return c;
}
} // namespace SubtaskStar

[[ stitchable ]] half4 subtaskDial(float2 point, float progress, float hit, float finale,
                                   half4 coral, float dark, float scale) {
    return half4(SubtaskStar::dial(float4(0.),point-33.,progress,hit,finale,
        float3(coral.rgb),float3(1.,.68,.21),dark>.5,.58/scale));
}

[[ stitchable ]] half4 subtaskFlight(float2 point, float2 start, float2 target,
                                     float landing, float time, half4 coral) {
    using namespace SubtaskStar;
    float2 end=target+polar(visibleArc(landing))*15.65;
    return half4(flight(float4(0.),point,start,end,time,float3(coral.rgb),float3(1.,.68,.21)));
}

[[ stitchable ]] half4 subtaskInk(float2 point, float width, float phase, float scale,
                                  half4 ink, half4 coral) {
    using namespace SubtaskStar;
    float x=width*ease(0.,1.,phase);
    float hot=lobe(phase,.05,.67,1.);
    float2 p=point-float2(2.,2.);
    float4 lineColor=mix(float4(ink),float4(coral),hot*exp(-abs(p.x-x)*.028));
    float4 c=lineColor*cover(line(p,float2(0.),float2(x,0.))-.49,.58/scale)*ease(0.,.13,phase);
    return half4(paintOver(c,mix(float3(coral.rgb),float3(1.,.68,.21),.5),
        circle(p-float2(x,0.),1.53)*hot));
}
