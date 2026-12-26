// Nine pulses, including a missed beat. On the sixth, the right cup slips.
// Its center is shared by the cushion and the palm putting it back.
void groove(thread Pose &v,float t) {
    float on=gate(.08,.52,4.13,4.70,t);
    float seat=wave(.22,.51,.83,t);
    float down=0., swing=0., skip=0.;
    for(int i=0;i<10;i++) {
        if (i==6) continue;
        float hit=.80+.36*float(i);
        float k=i%2==0 ? 1. : -1.;
        float pressure=wave(hit-.13,hit,hit+.22,t);
        down+=pressure*(i==5?1.5:1.);
        swing+=k*wave(hit-.18,hit+.04,hit+.26,t);
        skip+=wave(hit-.31,hit-.17,hit,t);
    }
    float slip=gate(2.57,2.82,2.97,3.24,t);
    float reset=bump(t-3.23,22.,8.)*(1.-rise(4.15,4.66,t));
    float surprise=gate(2.43,2.69,3.08,3.38,t);
    float delight=gate(3.16,3.42,4.12,4.57,t);
    float drop=gate(.69,1.0,2.43,2.68,t);
    v.zoom=1.-.123*on;
    v.squash=.073*down-.042*skip+.035*seat;
    v.center=float2(14.*swing-7.*surprise,17.*on+11.*down-13.*skip-8.*delight);
    v.angle=-.224*swing+.18*surprise+.042*reset;
    v.aim=float2(-.096*swing+.395*surprise,-.157*surprise+.088*skip);
    v.rest=drop;
    v.smile=delight;
    v.dots=.55*surprise;
    v.asymmetric=surprise;
    v.close=wave(.41,.51,.62,t);
    v.blush=.64*drop+delight;
    float angle=-.137*swing+.093*surprise-.06*reset;
    float2 center=v.center+float2(0.,-19.*(1.-on)+2.*down);
    float2 l=center+turn(float2(-167.-22.*(1.-on),-9.+5.*swing),-angle);
    float2 r=center+turn(float2(167.+22.*(1.-on)-12.*slip,-9.+66.*slip-16.*reset),-angle);
    v.a=float4(center,on,angle);
    v.b=float4(l,r);
    v.c=float4(slip,reset,down,surprise);
    float fit=gate(.14,.41,.60,1.09,t);
    float fix=gate(2.39,2.84,3.26,3.66,t);
    float dance=gate(.67,.91,2.29,2.72,t)+gate(3.04,3.48,4.13,4.54,t);
    float2 pl=mix(float2(-127.+12.*swing,103.-36.*swing),l+float2(0.,39.),fit);
    float2 pr=mix(float2(124.+12.*swing,102.+36.*swing),r+float2(0.,39.),max(fit,fix));
    v.left=float4(pl,43.*max(fit,dance),.055*down);
    v.right=float4(pr,43.*max(max(fit,dance),fix),.053*down+.12*reset);
}
float4 note(float4 c,float2 p,float size,float angle,float3 color,float aa) {
    if (size<.02) return c;
    float2 q=turn(p,angle)/size;
    if (abs(q.x)>37. || abs(q.y)>48.) return c;
    float foot=egg(turn(q-float2(-10.,18.),-.36),float2(15.,10.));
    float stroke=min(line(q,float2(0.,15.),float2(0.,-25.))-5.,
                     line(q,float2(1.,-23.),float2(17.,-17.))-6.);
    return pigment(c,color,min(foot,stroke)*size,aa,saturate(size*4.));
}
float4 headphones(float4 c,float2 p,Stage v,float t,float aa,bool detail) {
    float on=v.a.z;
    if (on<.003) return c;
    float2 z=turn(p-v.a.xy,v.a.w);
    float2 band=z*float2(1.,.94);
    float d=abs(length(band)-171.);
    float cap=max(d-12.*on,band.y+155.-170.*on);
    c=pigment(c,float3(.727,.20,.215),cap,aa,on);
    c=pigment(c,red,max(abs(length(band)-176.)-8.4*on,band.y+153.-155.*on),aa,on);
    for (int i=0;i<2;i++){
        float side=i==0?-1.:1.;
        float2 anchor=i==0?v.b.xy:v.b.zw;
        float2 q=turn(p-anchor,v.a.w+(i==1?.35*v.c.x-.09*v.c.y:0.))/on;
        q.x*=side;
        float scale=1.-.084*v.c.z;
        float cushion=rounded(q+float2(10.,0.),float2(23.,55.*scale),19.);
        float pad=rounded(q-float2(9.,0.),float2(22.,48.*scale),19.);
        c=pigment(c,float3(.26,.23,.32),cushion*on,aa,on);
        c=pigment(c,red,pad*on,aa,on);
        c=pigment(c,gold,rounded(q-float2(10.,0.),float2(6.,19.),6.)*on,aa,on);
    }
    if (!detail) return c;
    for(int i=0;i<10;i++){
        if (i==5 || i==6) continue;
        float u=phase(t,.68+.36*float(i),1.51+.36*float(i));
        if (u<=0. || u>=1.) continue;
        float side=i%2==0 ? -1.:1.;
        float2 center=float2(side*(171.+26.*sin(4.*u)), -68.-127.*u);
        float3 col=i%3==0?gold:i%3==1?mint:lilac;
        c=note(c,p-center,gate(0.,.21,.58,1.,u),side*(.12+.53*u),col,aa);
    }
    float k=wave(2.53,2.78,3.19,t);
    c=tick(c,p-v.b.zw-float2(11.,66.),.90,k,gold,aa);
    return c;
}
