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
    float lengthY=max(0.,pose.w-15.)*(1.-rise(.0,.49,closure));
    float span=rise(.39,1.,closure)*(15.+wink*18.+smile*15.+squeeze*11.);
    // A small, rounded slant along the upper lid gives the writer focus.
    float openEye=rounded(p,float2(span,lengthY)+radius,radius);
    float lid=rise(.39,.97,closure);
    if (v.acting.z>0.) {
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
float splash(float2 p,float2 axis,float size,float aa) {
    return coverage(line(p,-axis*size,axis*size)-.55*size,aa);
}
float4 punctuation(float4 c,float2 p,Vertex v,constant Input &s,float aa,bool dark) {
    float d=s.clocks.y,w=s.clocks.w,h=s.accent.z;
    float3 honey=dark ? float3(1.,.72,.18) : float3(1.,.68,.035);
    float3 blue=dark ? float3(.15,.60,.96) : float3(.35,.76,1.);
    float3 coral=dark ? float3(1.,.43,.34) : float3(1.,.365,.29);
    if (v.drop.z>.01) {
        float2 q=turn(p-v.drop.xy,.29-.46*v.drop.w);
        float wet=coverage(dropDistance(q,v.drop.z),aa)*saturate(v.drop.z/aa);
        c=ink(c,blue,wet);
    }
    if (s.beats.w<.5) return c;
    if (s.activity.z>.001) {
        // Sweep the bead off the temple in a pair of small droplets.
        for (int i=0;i<2;i++) {
            float u=rise(.84+.056*i,1.29+.077*i,d);
            float life=wave(0.,.26,1.,u)*s.activity.z;
            float2 axis=i==0 ? float2(.56,-.82) : float2(.91,-.41);
            float2 q=p-float2(139.,-36.)-axis*(31.+u*70.)-float2(0.,32.*u*u);
            c=ink(c,blue,splash(q,axis,(13.-4.*i)*life,aa)*life);
        }
    }
    if (s.accent.x>.001) {
        float a=wave(.12,.292,.565,w)*s.accent.x;
        float b=wave(.25,.39,.64,w)*s.accent.x;
        float2 q=p-float2(75.+128.*rise(.135,.475,w),-40.-91.*rise(.12,.525,w));
        c=ink(c,honey,shine(turn(q,-.31+.71*rise(.14,.52,w)),46.*a,aa)*a);
        c=ink(c,honey,shine(q-float2(27.,36.),21.*b,aa)*b);
    }
    if (s.activity.w>.001) {
        float2 anchor=float2(119.,-151.);
        for(int i=0;i<2;i++){
            float a=gate(.32+.39*i,.55+.39*i,1.50+.055*i,1.66+.05*i,h)*s.activity.w;
            float2 q=p-anchor-float2(37.*i,-14.*i-11.*a);
            c=ink(c,dark?float3(.78):float3(.39),coverage(length(q)-(9.+3.*i)*a,aa)*a);
        }
        float a=v.cues.x;
        c=ink(c,honey,shine(p-float2(164.,-154.-22.*a),40.*a,aa)*a);
    }
    if (s.hands.y>.001) {
        float u=fmod(s.clocks.x,3.6);
        float a=(wave(.47,.56,.73,u)+wave(1.87,2.04,2.27,u)+wave(2.72,2.93,3.17,u))*s.hands.y;
        float2 tip=v.palms.xy+turn(float2(0.,119.),-v.expression.z)*v.size.z;
        for (int i=0;i<2;i++) {
            float2 axis=i==0 ? float2(.96,-.28):float2(.62,-.78);
            float2 q=p-tip-axis*(9.+(i==0?20.:17.)*a);
            c=ink(c,coral,splash(q,axis,(10.-2.*i)*a,aa)*a);
        }
    }
    if (v.eyes.w>.001) {
        for(int i=0;i<2;i++) {
            float u=rise(.055+.085*i,.63+.045*i,s.beats.y);
            float a=wave(0.,.37,1.,u)*v.eyes.w;
            float2 axis=i==0 ? float2(-.83,-.56) : float2(-.51,-.86);
            c=ink(c,honey,splash(p-axis*(185.+39.*u),axis,(15.-3.*i)*a,aa)*a);
        }
    }
    if (s.gaze.w>.001) {
        for(int i=0;i<2;i++) {
            float side=i==0?-1.:1.;
            float2 ofs=float2(side*91.,-1.-6.*side)+v.body.xy;
            float amount=gate(.20,.48,1.08,1.43,s.beats.x)*s.gaze.w;
            float2 q=turn(p-ofs,-.1);
            c=ink(c,coral,coverage(rounded(q,float2(17.,7.)*amount,6.*amount),aa)*amount);
        }
    }
    return c;
}
