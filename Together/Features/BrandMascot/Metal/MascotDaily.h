// Poses are evaluated once at the three vertices, in the same 512-unit rig as the theatre.
namespace Daily {
using namespace Theatre;

// Look down at the list, get caught peeking, drop the hand a little late.
void peekAtYou(thread Pose &v,float t) {
    float list=gate(.00,.14,.22,.36,t);
    float notice=wave(.18,.30,.53,t);
    float hide=gate(.265,.52,.963,1.27,t);
    float peek=gate(.578,.78,1.08,1.30,t);
    float popout=wave(.982,1.242,1.58,t);
    float rebound=bump(t-1.26,17.,7.);
    float grin=gate(1.082,1.285,1.49,1.75,t);
    float palms=gate(.245,.408,1.273,1.59,t);
    v.center=float2(-5.*list+11.*peek-5.*grin,3.*list-8.*notice+15.*hide-12.*popout+5.*rebound);
    v.aim=float2(-.30*list+.102*peek,-.245*list-.054*notice-.04*peek);
    v.angle=-.082*list+.167*peek-.103*grin+.038*rebound;
    v.squash=-.053*notice+.1*hide-.048*popout+.046*rebound;
    v.pinch=14.*hide;
    v.blush=gate(.65,.88,1.394,1.706,t);
    v.close=gate(.30,.45,.63,.735,t);
    v.smile=grin;
    v.surprise=notice+.8*peek;
    float2 l=mix(float2(-119.,108.),float2(-46.,-30.),hide);
    float2 r=mix(float2(125.,104.),float2(57.,-30.),hide);
    l+=float2(32.,16.)*peek;
    r+=float2(78.,105.)*peek;
    l+=float2(16.,-31.)*grin;
    r+=float2(-8.,-25.)*grin;
    v.left=float4(l,palms*(43.+26.*hide),.05*hide);
    v.right=float4(r,palms*(43.+24.*hide-14.*peek),.075*hide);
}
// One beat of the knock scene, from the upper-right corner towards the list.
void helloThere(thread Pose &v,float t) {
    float listen=gate(.005,.19,.24,.41,t);
    float nod=wave(.19,.313,.531,t);
    float up=wave(.32,.55,.83,t);
    float smile=gate(.307,.52,1.09,1.42,t);
    float waveHand=gate(.255,.52,1.125,1.46,t);
    float rotation=sin((t-.474)*15.87)*gate(.43,.611,1.062,1.224,t);
    float settle=bump(t-1.12,15.,7.);
    v.center=float2(11.*waveHand-5.*listen,10.*nod-16.*up-3.2*rotation+4.*settle);
    v.aim=float2(-.286*listen-.052*waveHand,-.11*listen+.04*up);
    v.squash=.084*nod-.039*up+.018*rotation+.026*settle;
    v.angle=-.10*listen+.15*waveHand-.033*rotation-.04*settle;
    v.close=wave(.18,.26,.37,t);
    v.smile=smile;
    v.blush=gate(.45,.618,1.08,1.302,t);
    v.asymmetric=.6*listen;
    float2 wrist=float2(-125.,112.);
    float2 hand=float2(-170.+21.*rotation,-40.-19.*up+11.*rotation);
    v.left=float4(mix(wrist,hand,waveHand),50.*gate(.2,.41,1.26,1.47,t),-.05*rotation);
    v.right=float4(122.,103.-14.*smile,39.*gate(.26,.524,.94,1.24,t),0.);
}

// A look at the page. The second eye narrows a fraction later.
void listenIn(thread Pose &v,float t) {
    float turnHead=gate(.02,.28,.70,1.22,t);
    float lean=gate(.12,.39,.83,1.30,t);
    float twitch=wave(.43,.55,.72,t);
    v.aim=float2(-.394*turnHead,-.17*turnHead+.068*twitch);
    v.center=float2(-10.*lean,-6.*twitch);
    v.angle=-.149*lean+.038*twitch;
    v.squash=.046*wave(0.,.14,.33,t)-.032*twitch;
    v.asymmetric=1.05*lean;
    v.close=wave(.81,.898,1.03,t);
    v.surprise=.9*twitch;
}

// Two small hands try to meet, hesitate, then conjure a spark between them.
void fingertips(thread Pose &v,float t) {
    float palms=gate(.11,.42,1.43,1.79,t);
    float first=wave(.28,.57,.84,t);
    float hit=wave(.71,.986,1.25,t);
    float close=max(.80*first,hit);
    float recoil=bump(t-.983,16.,7.);
    float follow=gate(.96,1.28,1.47,1.91,t);
    v.aim=float2(-.076*first+.30*follow,-.305*palms+.405*follow);
    v.angle=-.14*first+.12*follow;
    v.dots=.75*first;
    v.close=wave(.91,1.01,1.14,t);
    v.surprise=follow;
    v.center=float2(6.*follow,6.*first+8.*hit-11.*follow+5.*recoil);
    v.squash=.044*first+.07*hit-.035*follow+.053*recoil;
    float gap=121.-76.*close+21.*recoil;
    float y=128.-16.*close+8.*recoil;
    v.left=float4(-gap,y-7.*first,46.*palms,.046*hit);
    v.right=float4(gap,y+6.*first,46.*palms,.046*hit);
    float riseUp=rise(.94,1.65,t);
    v.a=float4(172.*rise(.963,1.35,t),106.-233.*riseUp,35.*gate(.96,1.116,1.42,1.76,t),-.21+1.3*riseUp);
}

// The supporting hand slides out a little. Catch the weight with the other one.
void chinRest(thread Pose &v,float t) {
    float lean=gate(.22,.58,1.68,2.14,t);
    float slip=wave(1.38,1.61,1.91,t);
    float lift=wave(1.73,2.03,2.36,t);
    float catchIt=gate(1.5,1.73,2.01,2.42,t);
    v.aim=float2(-.35*lean+.33*slip,.22*lean-.44*slip);
    v.center=float2(18.*lean+7.*slip,14.*lean+18.*slip-6.*lift);
    v.squash=.063*lean+.102*slip-.039*lift;
    v.angle=.247*lean+.103*slip-.122*lift;
    v.rest=.68*gate(.48,.82,1.28,1.56,t);
    v.close=wave(1.38,1.5,1.68,t);
    v.surprise=wave(1.51,1.77,2.21,t);
    v.blush=catchIt;
    v.pinch=28.*lean;
    v.left=float4(-96.+24.*catchIt,139.-12.*lift,44.*catchIt,.105*slip);
    v.right=float4(112.+31.*slip,113.+21.*slip-14.*lift,56.*gate(.05,.38,1.82,2.29,t),.074*lean);
}

// Three syncopated beats. The hands play different parts.
void metronome(thread Pose &v,float t) {
    float a=wave(.13,.385,.68,t), b=wave(.56,.806,1.14,t), c=wave(1.23,1.56,1.94,t);
    float hit=a+b+c, sway=a-b+1.22*c;
    float rock=sin(7.6*t-.26)*gate(0.,.4,1.78,2.3,t);
    float hands=gate(.05,.36,1.73,2.19,t);
    v.squash=.073*hit-.025*rock;
    v.angle=.129*sway-.058*rock;
    v.center=float2(10.*sway,12.*hit-5.*rock);
    v.aim=float2(.18*sway,-.14*hit);
    v.smile=gate(.55,.94,1.71,2.19,t);
    v.close=a;
    v.blush=.75*c;
    v.left=float4(-123.+18.*sway,105.-57.*(a+c)+12.*b,45.*hands,.06*hit);
    v.right=float4(126.-13.*sway,106.-57.*b+10.*(a+c),45.*hands,.06*hit);
}

// Reach past the ears with slightly staggered hands, settle into the cheeks.
void stretch(thread Pose &v,float t) {
    float wind=wave(.02,.39,.77,t), high=gate(.43,.89,1.28,1.72,t);
    float drop=wave(1.36,1.67,2.06,t);
    float recoil=bump(t-1.67,16.,7.);
    v.center=float2(6.*wind-7.*high,12.*wind-10.*high+13.*drop-6.*recoil);
    v.squash=.083*wind-.105*high+.10*drop-.05*recoil;
    v.angle=.09*wind-.109*high+.08*drop;
    v.close=gate(.21,.45,1.44,1.73,t);
    v.smile=gate(.58,.94,1.63,2.12,t);
    v.blush=.67*high+.55*drop;
    v.aim=float2(-.10*high,.185*high);
    float L=gate(.35,.82,1.31,1.73,t), R=gate(.47,.98,1.43,1.83,t);
    float hands=gate(0.,.33,1.78,2.17,t);
    v.left=float4(-133.-31.*L,91.-194.*L,43.*hands,.09*drop);
    v.right=float4(132.+32.*R,106.-188.*R,43.*hands,.065*drop);
}

// A soft bubble rises and pops. A tiny start, a relieved smile, then awake.
void fortyWinks(thread Pose &v,float t) {
    float nod=wave(.12,.61,1.,t);
    float sleep=gate(.82,1.55,4.05,4.4,t);
    float breath=sin((t-1.46)*4.3)*sleep;
    float wake=wave(4.06,4.31,4.71,t);
    float bounce=wave(4.46,4.67,5.04,t);
    float settle=bump(t-4.67,16.,6.);
    v.center=float2(-14.*sleep-5.*nod,18.*sleep+7.*breath+11.*nod-17.*wake+12.*bounce-6.*settle);
    v.squash=.08*sleep+.032*breath+.056*nod-.072*wake+.09*bounce-.04*settle;
    v.angle=-.261*sleep+.031*breath-.101*nod+.095*wake;
    v.aim=float2(-.08*nod-.09*wake,-.133*nod+.16*wake);
    v.rest=max(.81*nod,sleep);
    v.close=wave(4.48,4.6,4.78,t);
    v.surprise=wake;
    v.smile=gate(4.7,4.95,5.15,5.48,t);
    v.blush=.56*sleep+.62*v.smile;
    v.left=float4(-134.,89.+6.*breath,47.*sleep,.085*breath);
    v.pinch=24.*sleep;
    float fly=rise(3.52,4.09,t);
    float bubble=gate(1.45,2.1,4.04,4.15,t);
    v.a=float4(137.+36.*fly,22.+5.*breath-98.*fly, (32.+8.*breath+8.*fly)*bubble, wave(4.05,4.18,4.46,t));
}

// The final bead of rain becomes the opening pose of the next visit. The
// flower and its visitor share the same stem, even hours apart.
void littleGarden(thread Pose &v,int key,float t) {
    float scene=t;
    if (key==32) scene=min(t,3.91)+.31*max(t-3.91,0.);
    if (key==33) scene=4.12+1.04*rise(.34,1.94,t);
    if (key==34) scene=4.98+1.59*rise(.04,2.75,t);
    if (key==35) scene=6.23+t;
    garden(v,scene);
    if (key==32) {
        float notice=rise(3.88,4.23,t);
        v.aim.y+=.31*notice;
        v.close*=1.-notice;
        if (t>3.78) v.a.z=16.*notice;
    }
    if (key==33) {
        float listen=wave(.06,.46,.89,t);
        float nod=wave(1.72,1.97,2.29,t);
        float smile=gate(1.94,2.22,2.56,2.86,t);
        float flick=sin(7.8*(t-1.53))*gate(1.43,1.78,2.39,2.91,t);
        v.a.z=16.*(1.-rise(.36,.90,t));
        v.angle+=.13*listen-.21*nod+.034*flick;
        v.aim.x+=.16*listen+.12*flick;
        v.surprise=wave(.76,1.05,1.39,t);
        v.dots*=1.-smile;
        v.close=max(v.close,nod);
        v.smile=smile;
        v.blush=.76*smile;
        v.c.z+=17.*flick;
        v.c.w+=5.*nod;
        v.right=float4(121.-19.*smile,94.-33.*nod,42.*gate(1.56,1.94,2.46,2.77,t),.03*nod);
    }
    if (key==34) {
        float sway=wave(2.28,2.59,2.98,t);
        v.angle-=.085*sway;
        v.c.z+=13.*sway;
        v.left.y-=18.*sway;
    }
    v.f.y=v.astonished;
    v.f.w=scene;
}

// Once the star has smiled back, tuck it away between the palms.
void keepStar(thread Pose &v,float t) {
    visitor(v,t);
    float tuckAway=rise(4.49,5.13,t);
    float squeeze=wave(4.42,4.72,4.98,t);
    v.a.z*=1.-.96*tuckAway;
    v.a.y+=14.*tuckAway;
    v.left.x+=39.*tuckAway;
    v.right.x-=39.*tuckAway;
    v.squash+=.057*squeeze;
    v.angle+=.083*squeeze;
}

// Interpolate the geometry rather than dissolving two independently rendered faces.
void blend(thread Vertex &out,Pose v,float weight,bool grip=false) {
    float2 scales=v.zoom*float2(1.+.74*v.squash,1.-v.squash);
    float2 aim=clamp(v.aim,float2(-.53,-.48),float2(.53,.56));
    out.orbit=mix(out.orbit,float4(cos(aim.x),sin(aim.x),cos(aim.y),sin(aim.y)),weight);
    out.orbit.xy=normalize(out.orbit.xy);
    out.orbit.zw=normalize(out.orbit.zw);
    out.body=mix(out.body,float4(v.center,scales),weight);
    out.expression.w=mix(out.expression.w,v.angle,weight);
    out.eyes=mix(out.eyes,float4(v.close,v.smile,v.wink,v.asymmetric),weight);
    out.acting=mix(out.acting,float4(v.rest,0.,0.,v.surprise*2.5),weight);
    float space=43.5+v.spacing+12.*v.smile+6.*v.wink;
    float4 L=float4(11.5-space,-35.-5.*v.asymmetric,-.05*v.dots,mix(42.+7.*v.surprise+10.*v.asymmetric,15.,v.dots));
    float4 R=float4(11.5+space,-35.+5.*v.asymmetric,.05*v.dots,mix(42.+7.*v.surprise-10.*v.asymmetric,15.,v.dots));
    out.left=mix(out.left,L,weight);
    out.right=mix(out.right,R,weight);
    float4 left=v.left, right=v.right;
    left.z*=weight;
    right.z*=weight;
    left=tuck(left,out.body.xy,out.body.zw);
    if (!grip) right=tuck(right,out.body.xy,out.body.zw);
    float2 radii=float2(left.z,right.z);
    float2 original=out.size.xy*(1.-weight);
    out.size.xy=radii+original;
    out.palms=(out.palms*original.xxyy+float4(left.xy,right.xy)*radii.xxyy)/max(.001,out.size.xxyy);
    out.contact.zw=mix(out.contact.zw,float2(left.w,right.w)*12.,weight);
    out.cues.xy*=1.-weight;
    out.cues.zw=mix(out.cues.zw,float2(v.blush,v.pinch),weight);
}
void perform(thread Vertex &out,float4 moment) {
    int key=int(moment.x);
    float t=moment.y;
    Pose v={}; v.zoom=1.;
    switch (key) {
        case 22: peekAtYou(v,t); break;
        case 23: helloThere(v,t); break;
        case 24: listenIn(v,t); break;
        case 25: fingertips(v,t); break;
        case 26: chinRest(v,t); break;
        case 27: metronome(v,t); break;
        case 28: stretch(v,t); break;
        case 29: fortyWinks(v,t); break;
        case 30: groove(v,t); break;
        case 31: flight(v,t); break;
        case 32: case 33: case 34: case 35: littleGarden(v,key,t); break;
        case 36: keepStar(v,t); break;
        case 37: knock(v,t); break;
        case 38: shy(v,t); break;
        default: return;
    }
    blend(out,v,moment.z,key==32 && t<3.54);
    out.propA=v.a; out.propB=v.b; out.propC=v.c;
    out.propD=v.d; out.propE=v.e; out.propF=v.f;
    if (key>=32 && key<=35) {
        // Attach the stem (and the last drop) to the interpolated silhouette.
        float2 delta=out.body.xy-v.center-float2(0.,184.*(out.body.w-v.zoom*(1.-v.squash)));
        out.propC+=delta.xyxy;
    }
}

float4 props(float4 c, float2 p, Vertex v, float4 moment, float aa, bool dark) {
    int key=int(moment.x);
    Stage stage={};
    stage.body=v.body; stage.a=v.propA; stage.b=v.propB; stage.c=v.propC;
    float4 a=stage.a;
    float4 base=c;
    if (key==25 && a.z>.01)
        c=sparkle(c,turn(p-a.xy,a.w),a.z,gold,aa);
    if (key==29) {
        float2 q=p-a.xy;
        if (a.z>.01) {
            c=pigment(c,blue,length(q)-a.z,aa,.68*saturate(a.z/aa));
            c=pigment(c,float3(.72,.92,1.),abs(length(q)-a.z)-3.8,aa,saturate(a.z/15.));
            c=dotAt(c,q+float2(.3,.36)*a.z,6.*saturate(a.z/20.),float3(1.),aa);
        }
        if (a.w>0.) c=tick(c,q,-1.34,a.w,gold,aa);
    }
    if (key==30) c=headphones(c,p,stage,moment.y,aa,false);
    if (key==31) c=paper(c,p,stage,moment.y,aa,false);
    if (key>=32 && key<=35) {
        stage.d=v.propD; stage.e=v.propE; stage.f=v.propF;
        // As the ball rises back to full size, fold the plant toward its
        // roots. Its petals must never pass through the top of the canvas.
        float k=key!=32 && stage.f.w<7.94 ? .28+.72*moment.z : 1.;
        float2 gardenPoint=stage.c.xy+(p-stage.c.xy)/k;
        c=paintGarden(c,gardenPoint,stage,stage.f.w,aa/k,dark,true);
        if ((key==32 && moment.y>3.78) || key==33) {
            float2 bead=stage.c.xy-float2(0.,13.+a.z*.60);
            c=dotAt(c,p-bead,a.z,blue,aa);
        }
    }
    if (key==36) c=guest(c,p,stage,moment.y,aa,true);
    if (key==38) c=paintPlay(c,p,stage,4,moment.y,aa,dark,false);
    return mix(base,c,moment.z);
}
} // namespace Daily
