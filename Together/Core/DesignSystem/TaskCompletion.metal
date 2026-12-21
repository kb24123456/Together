#include <metal_stdlib>
using namespace metal;

namespace TaskCompletion {
float ease(float a, float b, float t) { return smoothstep(a,b,t); }
float cover(float d, float aa) { return 1.f-ease(-aa,aa,d); }
float line(float2 p, float2 a, float2 b) {
    float2 e=b-a;
    return length(p-a-e*saturate(dot(p-a,e)/max(1e-6f,dot(e,e))));
}
float4 draw(float2 p, float t, float aa, float4 outline, float4 coral, float emphasis) {
    if (max(abs(p.x),abs(p.y))>21.5f) return 0;
    // Contract the outline, then round it into one expanding ring.
    float press=ease(0,.074,t);
    float expansion=ease(.052,.322,t);
    float corner=5.*(1.-ease(.052,.218,t));
    float2 w=abs(p)-corner;
    float distance=length(max(w,0.))+min(max(w.x,w.y),0.)+corner;
    float ring=abs(distance-(11.4-1.2*press+8.2*expansion))-(.60+.58*press-.95*expansion);
    float peak=.50+.14*emphasis;
    float alpha=peak*(1.-ease(.116+.024*emphasis,.325,t));
    float4 v=mix(outline,coral*alpha,ease(.041,.116,t))*cover(ring,aa);

    // Draw the two strokes, overshoot slightly, then settle on the static path.
    float2 left=float2(-7.1,-.38);
    float2 knee=float2(-2.43,5.48);
    float2 tip=float2(7.58,-7.22);
    float visibility=ease(.048,.092,t);
    float first=ease(.041,.164,t);
    float last=ease(.148,.322,t);
    float follow=ease(.17,.322,t)*(1.f-ease(.322,.443,t));
    tip+=float2(.82,-1.03)*follow;
    knee.y+=.47*ease(.107,.177,t)*(1.-ease(.177,.304,t));
    float d=line(p,left,mix(left,knee,first));
    if(last>0) d=min(d,line(p,knee,mix(knee,tip,last)));
    v=mix(v,coral,visibility*cover(d-1.45,aa));
    float start=.289;
    // Three short rays leave the tip before it springs back.
    for(int i=0;i<3;i++){
        float onset=start+.013*i;
        float phase=saturate((t-onset)/(.497-onset));
        float s=1.-pow(1.-phase,2.65);
        float angle=i==0 ? -1.83 : (i==1 ? -.845 : .075);
        float2 ray=float2(cos(angle),sin(angle));
        float2 launch=float2(8.24,-8.05);
        float2 end=launch+ray*(1.85+s*(i==1?10.25:7.1));
        end.y+=1.55*phase*phase;
        float a=ease(.0,.20,phase)*(1.-ease(.38,1.,phase));
        float radius=(i==1?.92:.73)*sqrt(a);
        float len=(i==1?2.15:.93)*a;
        float mask=cover(line(p,end,end-ray*len)-radius,aa);
        float4 light=mix(coral,float4(1.,.73,.35,1.),i==1?.54:.2);
        v=mix(v,light,mask*a);
    }
    return v;
}
} // namespace TaskCompletion

// The three control sizes share a 24 pt coordinate system and a 44 pt canvas.
[[ stitchable ]] half4 taskCompletion(float2 position, float scale, float seconds,
                                      float displayScale, half4 outline, half4 coral, float emphasis) {
    return half4(TaskCompletion::draw(position / scale - 22.f, seconds,
        .56f / (displayScale * scale), float4(outline), float4(coral), emphasis));
}
