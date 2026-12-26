// Three beats without a reset: the drop she missed, an unexpected bloom,
// and a visitor who almost gets blown away. All contacts share world anchors.
void garden(thread Pose &v,float t) {
    float crouch=gate(.22,1.04,7.57,8.50,t);
    float listen=gate(.03,.30,.54,.89,t);
    float first=wave(.46,.59,.87,t);
    float second=wave(.78,.91,1.13,t);
    float canopy=gate(.90,1.37,2.76,3.33,t);
    float jolt=bump(t-1.27,19.,6.);
    float smug=gate(1.46,1.76,2.56,2.97,t);
    float see=gate(2.98,3.38,3.69,3.96,t);
    float hit=wave(3.74,3.91,4.15,t);
    float investigate=gate(4.03,4.34,5.28,5.57,t);
    float sprout=gate(4.26,4.79,7.47,7.94,t);
    float bloom=pop(t,5.29,7.28,.43);
    float gasp=wave(5.19,5.41,5.66,t);
    float joy=gate(5.53,5.81,6.58,6.96,t);
    float swing=sin(5.6*(t-5.65))*gate(5.58,6.02,7.08,7.45,t);
    float tip=gate(6.78,7.15,7.59,8.02,t);
    float tickle=wave(8.96,9.12,9.28,t)+wave(9.26,9.51,9.73,t);
    float wind=wave(9.33,9.66,9.82,t);
    float sneeze=wave(9.64,9.86,10.14,t);
    float bounce=bump(t-9.88,18.,7.)*(1.-rise(10.81,11.38,t));
    float greet=gate(10.06,10.54,11.28,11.75,t);
    float relief=gate(10.48,10.79,11.23,11.57,t);
    v.zoom=1.-.185*crouch;
    v.squash=.075*first+.08*second-.04*jolt+.095*hit+.028*investigate
        -.045*gasp+.033*joy+.04*tickle-.067*wind+.156*sneeze-.083*bounce;
    v.center=float2(-12.*canopy+9.*investigate-13.*swing-12.*tip+11.*sneeze+7.*greet,
        59.*crouch+9.*first+8.*second-8.*jolt+15.*hit-7.*gasp+5.*swing+
        8.*tickle-13.*wind+31.*sneeze-16.*bounce-5.*greet);
    v.angle=-.124*listen+.12*first-.112*second-.065*canopy+.14*investigate
        -.113*swing+.102*tip+.053*tickle-.11*wind+.255*sneeze-.12*bounce-.114*greet;
    v.aim=float2(-.23*listen+.118*first-.067*canopy-.10*investigate-.063*swing,
        .217*listen+.14*canopy+.255*see+.36*investigate+.28*gasp-.09*smug);
    v.dots=gate(.59,.77,1.02,1.23,t)+gate(3.38,3.64,4.10,4.27,t)+.62*investigate;
    v.close=first+second+hit+wave(4.72,4.8,4.92,t)+wave(8.12,8.21,8.32,t);
    v.smile=smug+joy+relief;
    v.rest=.72*tickle+gate(9.61,9.77,9.98,10.21,t);
    v.blush=.70*smug+joy+relief;
    v.asymmetric=.82*listen+.68*investigate;
    v.surprise=see+gasp+.73*tip;
    v.astonished=gate(5.22,5.38,5.54,5.68,t);
    v.spacing=5.*investigate+10.*v.astonished+13.*gate(8.20,8.6,9.61,9.80,t);
    float arms=gate(5.35,5.76,6.72,7.23,t);
    float ru=gate(9.28,9.62,10.07,10.37,t);
    float lu=gate(9.30,9.58,11.35,11.76,t);
    float2 little=float2(-121.+7.*swing,134.-20.*swing);
    float2 reach=mix(float2(-138.-12.*sneeze,74.-38.*sneeze),float2(-157.,56.-5.*relief),greet);
    v.left=float4(mix(little,reach,lu),40.*arms+lu*(42.+7.*greet),.065*sneeze);
    float2 right=mix(float2(121.-8.*swing,134.+22.*swing),float2(142.+18.*sneeze,78.-31.*sneeze),ru);
    v.right=float4(right,40.*arms+42.*ru,.061*sneeze);

    // Open a folded umbrella around the grip. Its shaft, cap and hand use
    // the same angle. The crown shivers for a moment under the rain.
    if (t<3.54) {
        float k=gate(.73,1.03,3.05,3.48,t);
        float fan=gate(1.00,1.32,2.91,3.17,t)+.11*jolt;
        float a=-.45+.05*canopy+.016*sin(9.*t)*canopy-.054*jolt+.56*(1.-canopy);
        float2 handle=mix(float2(149.,136.),float2(128.,93.),canopy);
        handle+=float2(5.*jolt,-11.*jolt+3.*canopy*sin(8.*t));
        float2 top=handle+turn(float2(0.,-293.*k),-a);
        v.a=float4(top,k,a);
        v.b=float4(fan,canopy,0.,0.);
        v.right=float4(handle,k*43.,-.052*jolt);
    }
    float bed=v.center.y-184.*v.zoom*(1.-v.squash);
    float seed=rise(4.12,4.57,t)*(1.-rise(7.53,7.91,t));
    float2 root=float2(v.center.x,bed+10.);
    float stem=70.*sprout+22.*bump(t-4.70)+9.*bump(t-5.40);
    float bend=-12.*sprout+25.*swing-34.*bump(t-4.63,14.,5.)+25.*bump(t-5.43,16.,4.);
    float2 bud=root+float2(bend,-stem);
    v.c=float4(root,bud);
    v.d=float4(seed,sprout,bloom,swing);

    // Perched on the flower, then the bridge between the eyes. The returning
    // butterfly's feet meet the actual top of the palm as it rises.
    if (t>6.60) {
        float2 start=float2(215.,-98.), perch=float2(-42.,-179.);
        float2 nose=v.center+turn(float2(11.,11.),-v.angle);
        float2 spot=v.left.xy-float2(2.,v.left.z+18.);
        float2 loc=curve(start,float2(122.,-218.),float2(65.,-117.),perch,rise(6.64,7.52,t));
        if (t>7.52) loc=curve(perch,float2(-207.,-182.),float2(-148.,32.),nose,rise(7.52,8.76,t));
        if (t>9.69) loc=curve(nose,float2(-7.,-241.),float2(-219.,-222.),spot,rise(9.69,10.64,t));
        float bye=rise(11.18,11.75,t);
        loc=mix(loc,float2(-210.,-190.),bye);
        float scale=gate(6.65,6.94,11.34,11.72,t)*(.84+.23*rise(7.57,8.64,t)-.25*bye);
        float flap=.33+.67*abs(sin(15.*t+.45*sin(7.*t)));
        float tilt=-.32*sin(8.*(t-7.52))*gate(7.43,7.71,8.48,8.88,t)-.44*bye;
        v.e=float4(loc,scale,flap);
        v.f=float4(tilt,sneeze,relief,0.);
        float track=gate(6.84,7.13,9.21,9.62,t)+gate(10.04,10.29,11.36,11.75,t);
        v.aim+=clamp(float2(loc.x-11.,-(loc.y-v.center.y+24.))*.00255,-.46,.36)*track;
        v.aim+=float2(.127*greet+.06*wind-.16*sneeze,.22*wind-.34*sneeze);
    }
}

float4 parasol(float4 c,float2 p,Stage v,float aa,bool dark) {
    if (v.a.z<.01) return c;
    float k=v.a.z, fan=v.b.x;
    float2 q=turn(p-v.a.xy,v.a.w)/k;
    float3 pole=dark?float3(.29,.266,.356):float3(.76,.695,.62);
    c=stripe(c,q,O,float2(0.,303.),6.,pole,aa/k);
    c=dotAt(c,q-float2(0.,-5.),9.,red,aa/k);
    float w=17.+146.*fan,h=173.-67.*fan;
    if (abs(q.x)>w+aa/k || q.y< -aa/k || q.y>h+aa/k) return c;
    float2 a=float2(abs(q.x)/w,q.y/h-1.);
    float outer=(length(a)-1.)*min(w,h);
    float arch=fract(a.x*2.);
    float rim=q.y-h+13.5*4.*arch*(1.-arch)*fan;
    float3 cherry=mix(float3(.946,.201,.183),red,
                      rise(.139,.168,a.x+.59*a.y+.24));
    float3 color=mix(cherry,float3(1.,.754,.181),1.-rise(.52-.006*aa,.52+.006*aa,a.x/max(.04,1.+a.y*.62)));
    return pigment(c,color,max(outer,rim)*k,aa,k);
}
float4 rain(float4 c,float2 p,Stage v,float t,float aa,bool dark,bool detail) {
    float3 water=dark?float3(.22,.605,1.):float3(.23,.703,.992);
    if (t<3.45) {
        float shower=gate(.81,1.22,2.48,2.93,t);
        if (shower>.01 && p.y<79.) {
            for(int i=0;i<8;i++) {
                float u=fract(t*1.78+float(i)*.381);
                float x=-204.+56.5*float(i);
                float y=mix(-218.,x<-173.||x>168.?43.:-123.-x*.26,u);
                float2 q=p-float2(x+17.*u,y);
                float l=gate(0.,.17,.76,1.,u)*shower;
                c=stripe(c,q,float2(-1.,-11.)*l,float2(1.,11.)*l,5.3*l,water,aa);
            }
        }
        c=parasol(c,p,v,aa,dark);
    }
    for (int i=0;i<3;i++) {
        float hit=i==0?.52:i==1?.85:3.80;
        float from=i==0?.09:i==1?.5:3.25;
        if (t<from || t>hit+.34) continue;
        float u=phase(t,from,hit);
        float2 anchor=float2(i==0?-48.:i==1?21.:0.,v.c.y-21.+(i==0?8.:0.));
        float2 z=p-mix(float2(anchor.x-14.,-207.),anchor,u*u);
        float r=(i==2?16.:11.)*gate(from,from+.135,hit,hit+.095,t);
        if (r>.01) c=pigment(c,water,dropDistance(z,r),aa,saturate(r/aa));
        if (detail) {
            float b=phase(t,hit,hit+.32);
            float amount=wave(0.,.34,1.,b);
            for (int j=-1;j<=1;j+=2) {
                float2 dir=float2(.72*j,-.64);
                float2 q=p-anchor-dir*(8.+55.*b)-float2(0.,31.*b*b);
                c=stripe(c,q,-dir*8.*amount,dir*8.*amount,5.*amount,water,aa);
            }
        }
    }
    return c;
}
float4 leaf(float4 c,float2 p,float side,float k,float aa) {
    if (k<.015) return c;
    float2 q=turn(p*float2(side,1.),-.51)/k;
    // A pointed almond formed by two circular edges.
    q.x-=28.;
    q.y=abs(q.y);
    float d=length(q+float2(0.,19.))-34.8;
    c=pigment(c,side<0.?float3(.145,.68,.397):float3(.44,.795,.275),d*k,aa);
    return c;
}
float4 gardenia(float4 c,float2 p,Stage v,float t,float aa,bool detail) {
    if (v.d.x<.01) return c;
    float2 root=v.c.xy, bud=v.c.zw;
    float bloom=v.d.z;
    float2 elbow=float2(root.x*.7+bud.x*.30,root.y*.48+bud.y*.52);
    float3 branch=float3(.166,.649,.35);
    c=stripe(c,p,root,elbow,6.3*v.d.x,branch,aa);
    c=stripe(c,p,elbow,bud,6.3*v.d.x,branch,aa);
    c=leaf(c,p-(root*.65+elbow*.35),-1.,pop(t,4.32,7.60,.27),aa);
    c=leaf(c,p-elbow,1.,pop(t,4.58,7.48,.31),aa);
    float2 z=p-bud;
    float r=gate(4.81,5.13,5.34,5.52,t)*13.;
    c=dotAt(c,z,r,red,aa);
    if (bloom>.01) {
        float2 q=turn(z,.16*v.d.w+.83*rise(5.24,5.78,t))*float2(1.,1.+.075*v.d.w);
        if (length(q)<(55.*bloom+aa)) {
            float sector=2.*pi/7.;
            float a=atan2(q.y,q.x+.0001);
            a-=sector*floor(a/sector+.5);
            float2 n=length(q)*polar(a);
            c=dotAt(c,n-float2(30.*bloom,0.),18.8*bloom,red,aa);
            c=dotAt(c,q,21.*bloom,gold,aa);
        }
    }
    if (detail) {
        float x=rise(5.26,6.,t);
        float k=wave(0.,.28,1.,x);
        c=sparkle(c,z+float2(53.+49.*x,6.-49.*x),24.*k,gold,aa);
        c=sparkle(c,z-float2(48.+54.*x,26.*x),19.*k,gold,aa);
        c=tick(c,p-root-float2(66.,-3.),-1.21,wave(4.37,4.59,5.07,t),gold,aa);
    }
    return c;
}
float4 butterfly(float4 c,float2 p,Stage v,float t,float aa,bool dark,bool detail) {
    float r=v.e.z;
    if (r>.01) {
        float2 q=turn(p-v.e.xy,v.f.x)/r;
        if (abs(q.x)<65.&&abs(q.y)<60.) {
            float size=v.e.w;
            q.x=abs(q.x);
            float2 m=q/float2(size,1.);
            float2 top=turn(m-float2(23.,-16.),.67);
            float2 low=turn(m-float2(20.,9.),-.54);
            c=pigment(c,float3(.045,.609,.68),egg(low,float2(18.,16.))*size*r,aa);
            c=pigment(c,float3(.12,.826,.68),egg(top,float2(19.5,28.))*size*r,aa);
            c=dotAt(c,q-float2(32.*size,-21.),6.5*size,gold,aa/r);
            float3 thorax=dark?float3(.127,.265,.3):float3(.312,.487,.613);
            c=stripe(c,q,float2(2.,-9.),float2(11.,-22.),2.25,thorax,aa/r);
            c=stripe(c,q,float2(0.,-11.),float2(0.,14.),4.7,thorax,aa/r);
            c=dotAt(c,q-float2(0.,-10.),6.6,thorax,aa/r);
        }
    }
    if (detail) {
        float u=phase(t,9.77,10.34);
        float k=wave(0.,.35,1.,u);
        for (int i=0;i<5;i++) {
            float2 dir=polar(2.27+float(i)*.32);
            float2 d=p-float2(0.,-13.)-dir*(107.+92.*u);
            float3 col=i%2==0?gold:mint;
            c=stripe(c,d,-dir*14.*k,dir*(i%2==0?18.:4.)*k,6.5*k,col,aa);
        }
        c=love(c,p-float2(-146.,-95.-35.*rise(10.43,11.3,t)),20.*pop(t,10.63,11.02,.35),pink,aa);
    }
    return c;
}
float4 paintGarden(float4 c,float2 p,Stage v,float t,float aa,bool dark,bool detail) {
    if (t<4.16) c=rain(c,p,v,t,aa,dark,detail);
    if (t>4.12&&t<7.94) c=gardenia(c,p,v,t,aa,detail);
    if (t>6.60) c=butterfly(c,p,v,t,aa,dark,detail);
    return c;
}
