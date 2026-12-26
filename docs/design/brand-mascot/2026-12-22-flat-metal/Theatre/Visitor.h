// The little star is the one doing the looking this time. It hides on the far
// side, taps the crown, bounces, then settles between the two moving palms.
void visitor(thread Pose &v,float t) {
    float hi=gate(.02,.45,.79,1.14,t);
    float ha=gate(1.06,1.45,1.89,2.25,t);
    float search=gate(.41,.75,1.27,1.59,t);
    float found=gate(1.39,1.69,1.93,2.22,t);
    float space=gate(1.44,1.91,2.47,3.07,t);
    float crown=wave(2.14,2.30,2.52,t);
    float recoil=bump(t-2.30,17.,7.);
    float reach=wave(2.22,2.58,2.99,t);
    float catchIt=wave(2.82,3.01,3.25,t);
    float hug=rise(3.01,3.48,t);
    float check=wave(3.02,3.25,3.49,t);
    float nuzzle=wave(3.29,3.57,3.91,t)+.61*wave(3.95,4.17,4.52,t);
    v.zoom=1.-.173*space;
    v.squash=.032*search+.093*crown-.036*recoil-.064*reach+.102*catchIt+.042*nuzzle;
    v.center=float2(-13.*hi+10.*ha+8.*reach-4.*nuzzle,57.*space+16.*crown-13.*reach+16.*catchIt+3.*nuzzle);
    v.angle=-.16*search+.13*found+.067*recoil+.09*reach-.117*hug+.088*nuzzle;
    v.aim=float2(.472*search-.504*found+.34*reach+.056*check,-.02*hi+.286*search+.28*found+.37*space-.224*catchIt-.184*check-.017*hug);
    v.close=wave(.96,1.057,1.15,t)+crown+catchIt;
    v.asymmetric=search-.74*found;
    v.surprise=reach;
    v.dots=wave(1.03,1.23,1.51,t);
    v.smile=rise(3.22,3.49,t);
    v.blush=rise(3.28,3.62,t);
    float2 star=float2(63.+90.*hi,-34.-94.*hi-5.*bump(t-.47));
    float angle=.13+.17*hi;
    if (t>1.02) {
        star=float2(-69.-86.*ha,-27.-112.*ha-6.*bump(t-1.39));
        angle=-.34+.11*ha;
    }
    float2 top=float2(-8.,v.center.y-184.*(1.-v.squash)*v.zoom-37.);
    float flight=rise(1.68,2.245,t), down=rise(2.30,2.97,t);
    float2 arms=float2(33.-22.*hug,102.+13.*catchIt-10.*nuzzle-5.*hug);
    if (t>1.68) {
        star=curve(float2(-155.,-139.),float2(-111.,-171.),float2(-32.,-181.),top,flight);
        angle=mix(-.23,.14,flight)+.26*recoil;
    }
    if (t>2.30) {
        star=curve(top,float2(185.,-238.),float2(207.,41.),arms,down);
        angle=mix(.14,-.055,down)+.42*reach-.11*catchIt+.109*nuzzle;
    }
    float r=(54.+27.*rise(2.61,3.02,t))*(1.-.094*crown+.034*nuzzle);
    float back=1.-rise(1.83,1.94,t);
    v.a=float4(star,r,angle);
    float blink=wave(.49,.56,.67,t)+wave(1.39,1.47,1.57,t)+crown+catchIt;
    v.b=float4(back,blink,rise(3.57,3.81,t),nuzzle);
    float palm=rise(2.10,2.49,t);
    float hold=rise(2.52,3.08,t);
    float2 left=mix(float2(-137.-27.*reach,126.-107.*reach),arms+float2(-82.+6.*nuzzle,30.+5.*nuzzle),hold);
    float2 right=mix(float2(133.+43.*reach,109.-27.*reach),arms+float2(82.-6.*nuzzle,28.+7.*nuzzle),hold);
    v.left=float4(left,palm*(50.+3.*reach),.085*catchIt-.05*nuzzle);
    v.right=float4(right,palm*(50.+2.*reach),.085*catchIt-.05*nuzzle);
    v.c=float4(crown,reach,hug,catchIt);
}
float4 guest(float4 c,float2 p,Stage v,float t,float aa,bool detail) {
    float r=v.a.z;
    float2 q=turn(p-v.a.xy,v.a.w)*(76./r);
    float mask=1.-v.b.x*coverage(length((p-v.body.xy)/v.body.zw)-184.,aa);
    if (mask>0. && all(abs(q)<float2(82.+aa))) {
        float edge=starDistance(q,76.);
        float3 face=float3(.20,.114,.125);
        float4 star=ink(float4(0.),gold,1.);
        for(int i=-1;i<=1;i+=2) {
            float2 u=q-float2(15.*i,-3.);
            float g=v.b.z;
            float a=rounded(u,float2(5.+3.*v.b.y,11.-6.*v.b.y),5.);
            float2 z=float2(abs(u.x),u.y-4.);
            float grin=z.y>0.?length(z-float2(9.,0.)):abs(length(z)-9.);
            star=pigment(star,face,mix(a,grin-3.9,g),aa*76./r);
            star=dotAt(star,q-float2(27.*i,9.),5.5*g,red,aa*76./r);
        }
        c=pigment(c,star.rgb,edge*r/76.,aa,mask);
    }
    if (detail) {
        float u=rise(2.23,3.07,t);
        float k=wave(0.,.31,1.,u);
        for (int i=0;i<5;i++) {
            float2 dir=polar(3.51+float(i)*.53);
            float2 z=p-float2(-14.,-42.)-dir*(101.+78.*u);
            c=sparkle(c,z,(i%2==0?25.:15.)*k,i%2==0?gold:red,aa);
        }
        float2 top=v.body.xy+float2(127.,-144.);
        float a=rise(3.42,4.76,t);
        c=love(c,turn(p-top-float2(24.*a,-36.*a),.24),23.*pop(t,3.43,4.48,.30),red,aa);
        c=love(c,turn(p-top-float2(57.,21.-34.*a),-.17),14.*pop(t,3.90,4.51,.27),pink,aa);
    }
    return c;
}
