// All pose and prop calculations are shared by the pixels of a frame.
float4 catchPose(float side,float2 look,float grin) {
    float far=side*look.x;
    float x=11.5+61.*look.x+side*(43.5-5.*look.x*look.x+13.*grin);
    float y=-35.-29.*look.y-4.5*far*look.y-4.*grin;
    return float4(x,y,-look.x*(.11+.065*look.y),1.-.112*far);
}
float2 arcThrough(float2 a,float2 b,float2 c,float u) {
    return mix(mix(a,b,u),mix(b,c,u),u);
}
void act(thread Vertex &v,constant Input &s,float4 hero,float catchIt) {
    float star = s.accent.y;
    float nodBeat=s.reactions.y, release=s.reactions.z, slip=s.reactions.w;
    float nod=s.beats.x, attention=s.beats.y, pick=s.beats.z;
    float pen=s.activity.x, focus=s.activity.y, worry=s.activity.z, think=s.activity.w;
    float hold=s.hands.x, writing=s.hands.y, chin=s.hands.w;
    float stroke=s.clocks.x, d=s.clocks.y, thought=s.accent.z, w=s.clocks.w;
    float wink=s.accent.x, curious=s.gaze.z, smile=s.gaze.w;
    float delayedSmile=s.follow.w;
    float peek=wave(.07,.26,.61,attention)*curious;
    float lean=wave(.03,.21,.52,nod)*smile;
    float snuggle=wave(.28,.59,1.12,nod)*smile;
    float greet=gate(.085,.247,.44,.67,w)*wink;
    float bob=wave(0.,.15,.36,w)*wink;
    float flick=wave(.16,.29,.57,w)*wink;
    float2 track=s.gaze.xy+.18*(s.gaze.xy-s.follow.xy);
    float jump=wave(.03,.206,.51,d)*worry;
    float wipe=gate(.55,.83,1.05,1.52,d)*worry;
    float dab=wave(.69,.88,1.08,d)*worry;
    float sigh=wave(1.22,1.49,1.96,d)*worry;
    float sink=gate(.25,.53,1.54,1.97,thought)*think;
    float tap=wave(.82,1.01,1.28,thought)*think;
    float idea=wave(1.50,1.81,2.23,thought)*think;
    float skim=rise(.70,1.25,thought);
    float ready=wave(.18,.38,.68,pick)*hold;
    float3 grip=phrase(stroke), ahead=phrase(stroke+.073);
    float pressure=saturate(phrase(stroke-.045).y/5.)*writing;
    float lift=saturate(-grip.y/6.)*writing;
    float scan=(ahead.x-15.)/30.*focus;
    float pause=max(0.,pen-focus);
    float inspect=s.canvas.z*pause;
    float readBack=wave(2.99,3.31,3.60,fmod(stroke,3.6))*focus;

    // Unlit sphere. Each eye is a fixed patch on the rotating surface. Eyes
    // anticipate contact. The body follows later and compresses on the beat.
    float2 aim = track*float2(.414,.297);
    aim += float2(.035,.098)*peek + float2(-.035,.04)*smile;
    aim += float2(.022,.036)*wink + float2(-.095,.055)*flick+float2(.14,.05)*wave(.41,.57,.76,w)*wink;
    aim += float2(-.12,.11)*worry+float2(-.12,.05)*jump+float2(-.07,-.12)*wipe;
    aim += float2(-.23+.45*skim,-.17+.31*rise(.24,.71,thought))*think;
    aim += float2(.07,.025)*sink+float2(.052,.16)*idea;
    aim += float2(-.105*pen+.16*scan+.105*inspect+.065*readBack,-.397*pen+.185*inspect+.093*readBack-.043*pressure);
    aim += float2(.07,-.025)*ready;
    // During an interruption keep tracking the incoming star until the new
    // action takes over. Its catch smile and the existing raised arms survive.
    aim += float2(.155*wave(.10,.34,.66,s.clocks.z),.183*v.cheer.w
                  -.06*wave(.52,.66,.86,s.clocks.z))*star;
    aim += float2(-.07,-.17)*nodBeat+float2(.06,.06)*release;
    aim += float2(-.07,-.11)*slip*hold;
    float yaw=clamp(aim.x,-.51,.51), pitch=clamp(aim.y,-.52,.41);
    v.orbit=float4(cos(yaw),sin(yaw),cos(pitch),sin(pitch));

    float squash=.040*lean+.027*snuggle+.036*bob-.038*flick-.040*jump
                +.042*sigh+.072*sink+.026*tap-.035*idea+.008*pressure+.051*nodBeat+.066*release;
    v.body.zw += float2(.63,-1.)*squash;
    v.body.x += -8.*wipe+14.*sink+4.*tap-3.*idea+4.*flick-3.*pressure;
    v.body.y += 8.*lean-4.*snuggle+6.*bob-12.*flick-10.*jump+8.*sigh
               +12.*sink+4.*tap-11.*idea-5.*ready+9.*nodBeat+12.*release-5.*slip*hold;
    v.expression.w += -.055*curious-.067*snuggle+.16*flick+.045*greet
                     -.105*jump+.035*wipe+.254*sink+.059*tap-.052*idea
                     +.035*focus+.02*pressure;
    float touched=gate(.68,.82,1.01,1.22,d)*worry;
    float shut=max(max(touched,.90*sigh),release);
    float flutter=wave(.90,1.025,1.15,thought)*think;
    float blink=max(v.eyes.x*(1.-think),flutter);
    smile = v.eyes.y;
    float2 center=float2(11.5,-35.);
    float space=43.5+smile*12.+wink*7.+worry*4.+think*2.+pen*29.5;
    center.y += -4.*smile+5.*think+6.*worry-6.*wink+3.*pressure;

    for (int i=0;i<2;i++) {
        float side=i==0 ? -1. : 1.;
        float2 eye=center+float2(side*space,side*(6.*curious+4.*worry+3.*pen+2.*sink));
        float angle=side*(.155*worry-.052*pen)+.033*pen+.04*scan-.04*curious;
        eye.y += side*(6.*sink-4.*greet);
        float height=42.-8.*curious*side+4.*peek+6.*jump-9.*worry-3.*sink
                      -3.*pen-7.*focus-2.*pressure-(i==0 ? 5.*greet : 0.);
        float4 patch=float4(eye,angle,height);
        if (i==0) v.left=patch; else v.right=patch;
    }
    v.eyes=float4(blink,smile,greet,curious);
    v.acting=float4(shut,greet,0.,jump);
    v.contact=float4(sink,dab,pressure,tap+dab);
    v.cues.x=idea;
    // Match C's exact eye contours as the last traces of another pose leave.
    // Blend the signed distances, never the images, so there is only one face.
    if (star>0.) {
        float4 others=max(max(abs(s.gaze),abs(s.follow)),max(s.activity,s.hands));
        float residual=max(max(others.x,others.y),max(others.z,max(others.w,wink)));
        v.cues.y=rise(0.,.35,star)*(1.-rise(0.,max(.32*star,.00001),residual));
        if (v.cues.y>0.) {
            float2 flight=float2(.47*wave(.10,.34,.66,s.clocks.z),
                                 1.13*v.cheer.w-.37*wave(.52,.66,.86,s.clocks.z))*star;
            v.catchLeft=catchPose(-1.,flight,smile);
            v.catchRight=catchPose(1.,flight,smile);
        }
    }

    // Anticipation, a descending drop, a palm following the temple and an
    // outward flick. Nothing travels across an eye.
    float chase=rise(.45,.86,d);
    float send=rise(.88,1.25,d);
    float slide=rise(.28,.85,d);
    float wet=gate(.15,.42,.83,1.015,d)*worry;
    v.drop=float4(112.+28.*slide,-104.+69.*slide,28.*wet,slide);
    float2 towel=arcThrough(float2(108.,97.),float2(211.,66.),float2(128.,-46.),chase);
    towel += float2(57.*send,129.*send);
    towel = mix(towel,float2(123.,86.),rise(1.15,1.43,d));
    float mop=mix(rise(.385,.66,d),1.,s.accent.w)*(1.-rise(1.18,1.53,d))*s.hands.z;
    float2 support=arcThrough(float2(122.,94.),float2(137.,141.),float2(88.,121.),
                              rise(.035,.43,thought));
    support += float2(19.*sink-10.*tap-14.*skim*think+41.*idea,19.*sink-8.*tap+10.*idea);
    // The writing hand leads. A second hand settles, bearing some of the weight.
    float2 nearPen=float2(-137.+grip.x*1.46*writing+18.*(1.-hold)-8.*inspect,
                          120.+(grip.y+3.)*1.72*writing-16.*(1.-hold)-13.*ready-8.*lift-15.*inspect);
    // On a cancelled swipe the pencil dips, then the hand catches it.
    nearPen+=float2(-9.,16.)*slip;
    nearPen+=float2(-8.,-13.)*s.moment.w;
    float2 brace=float2(104.-24.*(1.-hold)-5.*pressure-7.*inspect,139.-23.*(1.-hold)+4.*pressure+4.*ready-6.*readBack);
    float braceOn=hold*rise(.08,.39,pick);
    v.expression.z=-.43+.052*grip.z*writing-.89*(1.-hold)+.23*ready-.16*pause-.13*inspect+.32*slip-.29*s.moment.w;
    float cheek=delayedSmile*gate(.07,.39,1.32,1.68,nod);
    float relax=s.reactions.z;
    float2 cheekL=float2(-132.+14.*snuggle,98.-25.*snuggle);
    float2 cheekR=float2(134.-10.*snuggle,104.-26.*snuggle-10.*rise(.31,.52,nod));
    float hello=wink*gate(.045,.23,.45,.68,w);
    float2 helloHand=float2(110.+42.*flick,96.-61.*flick-10.*greet);
    float leftWeight=hold+cheek+relax, rightWeight=braceOn+chin+mop+hello+cheek+relax;
    float2 l=nearPen*hold+cheekL*cheek+float2(-117.-20.*relax,106.+24.*relax)*relax;
    float2 r=brace*braceOn+support*chin+towel*mop+helloHand*hello+cheekR*cheek+float2(117.+20.*relax,106.+24.*relax)*relax;
    v.palms.xy=(l+hero.xy*star)/max(.001,leftWeight+star);
    v.palms.zw=(r+hero.zw*star)/max(.001,rightWeight+star);
    v.size.xy=float2(52.*hold+46.*cheek,48.*braceOn+54.*chin+45.*mop+44.*hello+46.*cheek)
              +star*(float2(58.,57.)-9.*catchIt);
    v.size.xy=min(v.size.xy+41.*relax,60.);
}
