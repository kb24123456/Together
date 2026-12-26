// A live performance. Eyes arrive before the body. Presses dimple the near
// edge, the palms squeeze in during a rub, then release their stored energy.
void pet(thread Pose &v,constant Input &s,float t) {
    float hold=s.hands.x, wake=s.hands.y, attend=s.hands.z;
    float2 gaze=clamp(s.gaze.xy,-1.,1.)*attend;
    float2 lean=clamp(s.follow.xy,-1.,1.)*attend;
    float press=saturate(s.follow.z), tickle=saturate(s.follow.w);
    float u=s.activity.x, strength=s.activity.y, side=s.activity.z, sleep=s.activity.w;
    float tap=wave(.0,.067,.18,u)*(1.-strength);
    float riseUp=wave(.015,.196,.47,u), land=wave(.28,.42,.72,u);
    float residual=bump(u-.41,19.,7.)*(1.-rise(.72,.89,u));
    float bliss=gate(.014,.18,.54,1.02,u)*saturate(strength*1.86);
    float wink=gate(.14,.27,.43,.64,u)*(1.-rise(0.,.39,strength));
    float smile=max(max(hold,tickle),bliss);
    float flutter=sin(23.*t)*tickle;
    float snooze=sin(3.6*t)*sleep;
    float breath=sin(2.39*t)*(1.-press);
    float rub=press*lean.x;
    float shake=sin(t*13.)*hold;
    float2 stretch=lean*(6.+23.*press);
    v.angle=lean.x*(.119+.158*press)+.091*flutter+.074*shake-.261*sleep
        +.031*snooze-.166*side*wink+.046*side*bliss;
    // Waking and springing back share the available height.
    v.squash=.013*breath+.098*press+.039*rub*rub+.025*flutter-.065*riseUp+
        .07*tap+.073*land-.058*residual+.09*sleep+.020*snooze-.065*wake*(1.-riseUp);
    v.center=float2(stretch.x+7.*flutter-11.*sleep-5.*side*wink,
        3.*breath+16.*press+stretch.y+6.*tap-19.*riseUp+13.*land-11.*residual+
        13.*sleep+7.*snooze-8.*wake*(1.-riseUp));
    v.center.y=max(v.center.y,-27.);
    v.aim=gaze*float2(.48,-.399)*(1.-.804*smile-.55*sleep);
    v.aim.y-=.081*sleep-.043*riseUp;
    v.close=wave(2.71,2.814,2.94,fmod(t,4.79))*(1.-max(sleep,smile))+tap;
    v.rest=sleep;
    v.wink=wink*(1.-smile);
    v.surprise=max(wake,riseUp*(1.-bliss));
    v.asymmetric=.76*gaze.x*(1.-smile);
    v.smile=smile;
    v.blush=max(max(.78*hold,tickle),max(.83*wink,bliss))+.44*sleep;
    v.spacing=7.*tickle;
    float lift=max(smile,sleep);
    float squeeze=sin(t*18.)*tickle;
    float2 L=float2(-130.+24.*smile+7.*squeeze,112.-44.*smile+8.*flutter);
    float2 R=float2(130.-19.*smile-7.*squeeze,112.-43.*smile-8.*flutter);
    L=mix(L,float2(-132.,62.+5.*snooze),sleep);
    v.left=float4(L+v.center*.65,lift*(48.+6.*tickle),.087*tickle);
    v.right=float4(R+v.center*.65,smile*(48.+5.*tickle),.082*tickle);
    v.pinch=16.*sleep+17.*tickle;
    float2 axis=normalize(float2(gaze.x,gaze.y-1.08));
    v.a=float4(v.center+axis*184.,32.*press,press);
    v.b=float4(u,strength,side,wink);
    v.c=float4(tickle,wake,0.,0.);
}
float4 delight(float4 c,float2 p,Stage v,float t,float aa) {
    float u=v.b.x, strength=v.b.y, side=v.b.z;
    float wink=v.b.w;
    float giggle=v.c.x, wake=v.c.y;
    if (wake>0.) c=tick(c,p-v.body.xy-float2(94.,-154.),-1.31,wake,gold,aa);
    if (giggle>.1) {
        float throb=.86+.14*sin(23.*t);
        c=tick(c,p-v.body.xy-float2(-152.,-70.),-2.79,throb*giggle,gold,aa);
        c=tick(c,p-v.body.xy-float2(143.,-93.),-1.11,(1.57-throb)*giggle,red,aa);
    }
    if (wink>.0) {
        float k=phase(u,.14,.66);
        float2 offset=mix(float2(91.,-59.),float2(162.,-120.),k);
        c=sparkle(c,p-v.body.xy-offset,38.*wink,gold,aa);
    }
    if (u<1.21 && strength>.06) {
        for (int i=0;i<3;i++) {
            float k=phase(u,.038+.104*i,.87+.155*i);
            float g=wave(0.,.36,1.,k)*rise(i==0?0.:.48+.13*i,.45+.235*i,strength);
            float dir=i==1?-side:side;
            float2 pos=arcThrough(float2(dir*83.,-39.),float2(dir*(194.+15.*i),-125.),
                float2(dir*(125.+32.*i),-187.+18.*i),k);
            c=love(c,turn(p-pos,dir*(.149+.38*k)),g*(29.-5.5*i),i==0?red:pink,aa);
        }
    }
    return c;
}
