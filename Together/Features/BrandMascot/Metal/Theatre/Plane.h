// The centre crease is always the same edge, even as the paper turns into a hat.
float triangle(float2 p,float2 a,float2 b,float2 c) {
    float2 ab=b-a,bc=c-b,ca=a-c;
    float2 u=p-a,v=p-b,w=p-c;
    float s=sign(ab.x*ca.y-ab.y*ca.x);
    float edge=min(line(p,a,b),min(line(p,b,c),line(p,c,a)));
    float inside=min(s*(u.x*ab.y-u.y*ab.x),min(s*(v.x*bc.y-v.y*bc.x),s*(w.x*ca.y-w.y*ca.x)));
    return inside>0. ? -edge:edge;
}
void flight(thread Pose &v,float t) {
    float prep=wave(.01,.49,.77,t);
    float launch=wave(.48,.76,1.06,t);
    float distant=gate(1.05,1.57,2.10,2.48,t);
    float hat=gate(1.54,2.13,3.52,4.02,t);
    float land=wave(2.21,2.37,2.61,t);
    float wobble=bump(t-2.31,21.,6.)*(1.-rise(3.47,3.96,t));
    float salute=gate(2.53,2.88,3.21,3.55,t);
    float send=wave(3.34,3.60,3.99,t);
    float load=wave(3.20,3.39,3.64,t);
    v.zoom=1.-.157*hat;
    v.squash=.07*prep-.054*launch+.094*land-.06*wobble+.06*load-.036*send;
    v.center=float2(-18.*prep+14.*launch-11.*salute,36.*hat+11.*prep-11.*launch+11.*land-5.*wobble+9.*load-13.*send);
    v.angle=-.15*prep+.153*launch-.084*distant-.139*salute+.078*wobble;
    v.close=wave(1.40,1.487,1.61,t)+land;
    v.wink=gate(2.67,2.86,3.08,3.31,t);
    v.blush=.73*salute;
    v.asymmetric=-.94*distant;
    v.surprise=gate(1.65,2.05,2.24,2.37,t);
    float2 release=float2(-38.,109.);
    float2 hand=arcThrough(float2(-101.,136.),float2(-151.,143.),release,rise(.12,.77,t));
    hand+=float2(-42.,12.)*prep;
    float2 plane=hand-float2(0.,32.);
    float a=-.24-.18*prep;
    float2 crown=v.center+float2(5.,-184.*v.zoom*(1.-v.squash)-15.);
    float lift=rise(3.47,4.06,t);
    if (t>.77 && t<1.29) {
        float u=phase(t,.77,1.29);
        plane=curve(release-float2(0.,32.),float2(110.,62.),float2(230.,-31.),float2(173.,-131.),u);
        a=mix(-.24,-1.53,u*u);
    } else if (t>=1.29 && t<1.93) {
        float u=phase(t,1.29,1.93);
        plane=curve(float2(173.,-131.),float2(109.,-184.),float2(-147.,31.),float2(-153.,-31.),u);
        a=-1.53-1.70*u;
    } else if (t>=1.93) {
        float u=rise(1.93,2.34,t);
        plane=curve(float2(-153.,-31.),float2(-157.,-108.),float2(-49.,-189.),crown,u);
        a=mix(-3.23,-1.74,u)+.32*wobble-.099*salute;
        plane.y=max(plane.y,-134.);
        plane=mix(plane,float2(152.,-175.),lift);
        a+=1.34*lift;
    }
    float size=gate(.09,.40,3.56,4.03,t)*(1.-.56*gate(.89,1.29,1.97,2.26,t)+.15*hat);
    v.a=float4(plane,size,a);
    v.b=float4(gate(1.23,1.44,1.98,2.17,t),hat,salute,lift);
    float2 track=clamp(float2(plane.x-11.,v.center.y-31.-plane.y)*float2(.00268,.00229),-.46,.43);
    v.aim=track*gate(.03,.4,3.65,4.12,t)*(1.-.91*salute);
    v.aim.y+=.079*land;
    float l=gate(.04,.34,.79,1.22,t);
    float2 handoff=mix(hand,float2(40.,137.),rise(.78,1.20,t));
    v.left=float4(handoff,46.*l,.05*prep);
    float right=gate(2.38,2.75,3.29,3.74,t);
    float2 palm=arcThrough(float2(128.,97.),float2(186.,33.),float2(106.,-49.),salute);
    v.right=float4(palm,41.*right,.061*salute);
}

float4 paper(float4 c,float2 p,Stage v,float t,float aa,bool detail) {
    float r=v.a.z;
    float behind=v.b.x;
    if (detail && t>.73 && t<1.62) {
        for (int i=0;i<6;i++) {
            float u=phase(t,.78+.047*i,1.31+.047*i);
            float2 q=curve(float2(-38.,77.),float2(110.,62.),float2(230.,-31.),float2(173.,-131.),u);
            float k=wave(.0,.44,1.,u);
            c=dotAt(c,p-q,(6.8-.48*i)*k,i%2==0?blue:float3(.59,.844,1.),aa);
        }
    }
    if (r>.008) {
        float2 q=turn(p-v.a.xy,v.a.w)/r;
        if (abs(q.x)<83. && abs(q.y)<79.) {
            q.y/=mix(.69,1.,v.b.y);
            float2 a=float2(70.,0.), b=float2(-60.,-72.),d=float2(-28.,0.),
                   e=float2(-58.,72.), f=float2(-21.,19.);
            float body=min(triangle(q,a,b,d),min(triangle(q,a,d,e),triangle(q,a,d,f)));
            float fold=triangle(q,a,d,e);
            float3 color=mix(float3(.53,.856,1.),float3(.116,.448,.917),rise(-.7*aa,.7*aa,q.y*r));
            color=mix(color,blue,coverage(fold*r,aa));
            color=mix(color,float3(.082,.377,.716),coverage(triangle(q,a,d,f)*r,aa));
            float outside=1.-behind*coverage(length((p-v.body.xy)/v.body.zw)-184.,aa);
            c=pigment(c,color,body*r,aa,outside);
            c=pigment(c,float3(.8,.949,1.),(line(q,a,d)-2.7)*r,aa,outside);
        }
    }
    if (detail) {
        c=tick(c,p-float2(137.,-86.),-1.02,v.b.z,gold,aa);
        c=sparkle(c,p-float2(-128.,-109.),26.*wave(2.35,2.55,2.99,t),gold,aa);
    }
    return c;
}
