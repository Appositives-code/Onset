# Original score and effects, made here from sine waves and noise. 120 BPM, D major leaning on B minor.
import numpy as np,json,soundfile as sf
from scipy.signal import butter,sosfilt,fftconvolve
R=48000;N=42*R;rng=np.random.default_rng(7);ev=json.load(open('events.json'))
M={k:np.zeros((N+R*4,2)) for k in('drums','bass','keys','pad','fx')}
def T(d):return np.arange(int(d*R))/R
def filt(x,lo=None,hi=None,o=2):
    if lo:x=sosfilt(butter(o,lo,'high',fs=R,output='sos'),x,axis=0)
    if hi:x=sosfilt(butter(o,hi,'low',fs=R,output='sos'),x,axis=0)
    return x
def add(b,x,t,g=1,p=0,peak=False):
    if peak:t-=np.argmax(np.abs(x))/R
    i=int(round(t*R));
    if i<0:x=x[-i:];i=0
    x=x[:len(M[b])-i]
    if x.ndim==1:x=np.stack([x*np.cos((p+1)*np.pi/4),x*np.sin((p+1)*np.pi/4)],1)*1.2
    M[b][i:i+len(x)]+=x*g
f=lambda m:440*2**((m-69)/12)
fade=lambda x,a=.002,r=.01:x*np.minimum(1,np.arange(len(x))/(a*R))*np.minimum(1,np.arange(len(x))[::-1]/(r*R))
def noise(d):return rng.standard_normal(int(d*R))
def kick():t=T(.34);return fade(np.sin(2*np.pi*(46*t+34*(1-np.exp(-t*32))/ 8))*np.exp(-t*9)*1.0+filt(noise(.34),2500)*np.exp(-t*260)*.16,.0005)
def clap():
    t=T(.24);e=sum(np.exp(-np.maximum(t-o,0)*k)*(t>=o) for o,k in((0,190),(.011,190),(.023,24)));return filt(noise(.24),900,6500)*e*.34
def hat(d=.05):t=T(d);return filt(noise(d),7500)*np.exp(-t*(5/d))*.2
def pluck(m,d=.5,b=9):
    t=T(d);x=sum(np.sin(2*np.pi*f(m)*k*t+k)*np.exp(-t*(b+k*4.5))/k**1.25 for k in range(1,8));return fade(x*.3,.002,.05)
def bass(m,d):
    t=T(d);x=np.sin(2*np.pi*f(m)*t)+.42*np.sin(4*np.pi*f(m)*t)+.2*np.sin(6*np.pi*f(m)*t);return fade(np.tanh(x*1.2)*.42*np.exp(-t*2.2),.006,.03)
def pad(ms,d,a=.5,r=.6,hi=1900):
    t=T(d);o=np.zeros((len(t),2))
    for m in ms:
        for c,det in enumerate((-.055,.06)):
            for q in(0,.03):
                w=f(m+det+q);o[:,c]+=sum(np.sin(2*np.pi*w*k*t+rng.random()*6)/k**1.7 for k in range(1,7))
    e=np.minimum(1,t/a)*np.minimum(1,(d-t)/r);return filt(o,120,hi)*e[:,None]*.05
def whoosh(d,lo,hi,rise=.7):
    n=noise(d);t=np.linspace(0,1,len(n));o=np.zeros(len(n));c=np.geomspace(lo,hi,14)
    for i,q in enumerate(c):o+=filt(n,q*.8,q*1.25)*np.exp(-((t*13-i)/1.7)**2)
    e=np.where(t<rise,(t/rise)**2.2,((1-t)/(1-rise))**1.6);return o*e*1.4
def tap(i):  # a card on a table: short wood knock, rising a little
    t=T(.09);w=310*2**(i/12);return fade(np.sin(2*np.pi*w*t)*np.exp(-t*70)*.5+filt(noise(.09),1800,7000)*np.exp(-t*160)*.5,.0005)
def click():
    t=T(.07);a=filt(noise(.07),1500,9000)*np.exp(-t*420);b=np.roll(a,int(.028*R))*.55;b[:int(.028*R)]=0;return(a+b+np.sin(2*np.pi*190*t)*np.exp(-t*120)*.3)*.9
def bell(m,d=1.6,b=3.2):t=T(d);return fade(sum(np.sin(2*np.pi*f(m)*k*t)*np.exp(-t*b*(1+i*.9))*g for i,(k,g) in enumerate(((1,1),(2,.35),(3.01,.16),(5.4,.05))))*.28,.003,.2)
def boom(d=2.2):
    t=T(d);return fade(np.sin(2*np.pi*(38*t+60*(1-np.exp(-t*16))/16*1.0))*np.exp(-t*2.1)+.35*np.sin(2*np.pi*(76*t+120*(1-np.exp(-t*16))/16))*np.exp(-t*4)+filt(noise(d),200,2600)*np.exp(-t*15)*.35,.001)
# chords, one per bar
C={'Bm':(47,[59,62,66,69]),'G':(43,[59,62,67,69]),'D':(50,[57,62,66,69]),'A':(45,[57,61,64,69]),'Em':(40,[59,64,67,71])}
prog=['Bm','G']+['D']+['D','Bm','G','A','D','Bm','G','A','Bm','G','D','A','G','A']  # bars 0..16
prog=['Bm','Bm','G','D','D','Bm','G','D','A','Bm','G','D','A','G','A','Bm','A','G']
for b in range(18):
    t=b*2.0;root,ch=prog[b]and C[prog[b]]
    if b<2:add('pad',pad([c-12 for c in ch[:3]],2.4,.8,.5,700),t,1.5+.5*b)
    if b==3:add('pad',pad(ch+[74],2.5,.02,.6,3400),t,1.5)
    if 4<=b<17:add('pad',pad(ch,2.3,.12,.3,1500 if b<13 else 2600),t,.8 if b<13 else 1.05)
    if b==17:add('pad',pad([c for c in ch],2.0,.3,.7,900),t,.7)
    if 4<=b<17:
        full=b>=7
        for k in range(4):
            if not(b==16 and k>1):add('drums',kick(),t+k*.5,.85)
            if k%2 and full:add('drums',clap(),t+k*.5,.8,.05)
            add('drums',hat(),t+k*.5+.25,.8,.25)
            if full:
                for q in(.125,.375):add('drums',hat(.03),t+k*.5+q,.38,-.3)
        for o,l,s in((0,.42,0),(.75,.22,0),(1,.4,0),(1.5,.22,12),(1.75,.22,7)):
            if full or o in(0,1):add('bass',bass(root-(12 if root>46 else 0)+s*(full),l),t+o,.8)
        pat=[0,2,1,3,2,1,3,2];
        for k in range(8):
            if full or k%2==0:add('keys',pluck(ch[pat[k]]+12,.45),t+k*.25,.42 if b<13 else .52,.45*(-1)**k)
        if b>=15:
            for k in range(8):add('keys',pluck(ch[pat[k]]+24,.3,14),t+k*.25+.125,.24,-.5*(-1)**k)
# final
add('pad',pad([50,57,62,66,69,74],6.2,.01,3.6,3600),36,1.9);add('bass',bass(38,2.6),36,1)
for i,m in enumerate((62,69,74,78,81)):add('keys',bell(m,3.4,1.5),36+[0,.5,1,1.5,2][i],.62,(-.4,.3,-.2,.4,0)[i])
# effects: the loudest point of each sits on its event
scale=[59,62,64,66,69,71,74,76,78,81,83,86]
for e in ev:
    t,k,v,x=e['t'],e['type'],e['v'],int(e['x'])
    if k=='tap':add('fx',tap(x),t,(1.25 if t<4 else .6)*v,(x%6-2.5)/4);t<4 and add('keys',pluck(scale[x%12],.5,8),t,.5,(x%6-2.5)/4)
    elif k=='gulp':add('fx',pluck(scale[x%12]-12,.22,22)+0*T(.22),t,.55);add('fx',whoosh(.2,500,2600,.85),t,.13,peak=True)
    elif k=='suck':add('fx',whoosh(1.45,140,5200,.96),5.47,.5,peak=True)
    elif k=='dawn':add('fx',boom(2.6),6,.95);add('fx',bell(74,2.6,1.6),6,.7,-.2);add('fx',bell(81,2.6,1.8),6.02,.45,.3)
    elif k=='tick':add('fx',filt(noise(.02),3000)*np.exp(-T(.02)*300),t,.16*v)
    elif k=='pop':add('fx',tap(5+x*4),t,.5)
    elif k=='chime':add('fx',bell(78,1.1,5),t,.5);add('fx',bell(83,1.2,5),t+.1,.5)
    elif k=='click':add('fx',click(),t,.75)
    elif k in('open','close'):add('fx',whoosh(.34,300 if k=='open' else 1600,2200 if k=='open' else 300,.35),t+.1,.24*v,peak=True)
    elif k=='fly':add('fx',whoosh(.4,400,4200,.8),t+.3,.28,peak=True)
    elif k=='ding':add('fx',bell(81,1.3,4),t,.5);add('fx',bell(86,1.4,4),t+.09,.42,.2)
    elif k=='woosh':add('fx',whoosh(.6,260,3000,.55),t,.3,peak=True)
    elif k=='key':add('fx',click(),t,.4,(x-1)*.3)
    elif k=='snap':add('fx',tap(-4),t,.75*v);add('fx',click(),t,.3*v)
    elif k=='drain':add('fx',whoosh(.7,3600,300,.4),t+.25,.24,peak=True)
    elif k=='boom':add('fx',boom(1.8),t,.8*v)
    elif k=='cut':pass
    elif k=='note':add('keys',bell(scale[x*2+3],1.6,3),t,.55,(x-1)*.4)
    elif k=='final':add('fx',boom(3.6),36,1.1);add('fx',whoosh(1.5,150,5200,.97),36,.36,peak=True)
add('fx',whoosh(1.7,150,4600,.97),30,.3,peak=True);add('fx',whoosh(.9,200,3800,.97),18,.2,peak=True)
# duck the music under the kick, add a small room
kt=[b*2+k*.5 for b in range(4,17) for k in range(4) if not(b==16 and k>1)];env=np.ones(N+R*4)
for t in kt:i=int(t*R);q=np.arange(int(.3*R))/(.3*R);env[i:i+len(q)]=np.minimum(env[i:i+len(q)],.45+.55*q**.8)
for k in('bass','pad'):M[k]*=env[:,None]
ir=rng.standard_normal((int(1.9*R),2))*np.exp(-T(1.9)*3.4)[:,None];ir=filt(ir,350,5200);ir/=np.sqrt((ir**2).sum(0))
def room(x,w):return x+w*np.stack([fftconvolve(x[:,c],ir[:,c])[:len(x)] for c in(0,1)],1)
music=room(M['keys'],.4)+room(M['pad'],.25)+M['bass']*.72+room(M['drums'],.06);fx=room(M['fx'],.22)
# true silence before the turn
gate=np.ones(N+R*4);a,b=int(5.62*R),int(5.98*R);gate[a:b]=0;gate[a-R//12:a]=np.linspace(1,0,R//12)
end=np.ones(N+R*4);end[int(40.6*R):N]=np.linspace(1,0,N-int(40.6*R))**1.4
def master(x):
    x=(x*(gate*end)[:,None])[:N];x=filt(x,28);x/=np.sqrt(np.mean(x**2))/.13;return np.tanh(x*1.05)*.86
sf.write('mix.wav',master(music*.9+fx*.8),R,subtype='PCM_24');sf.write('fx.wav',(fx*(gate*end)[:,None])[:N]*.5/np.abs(fx).max()*1.6,R,subtype='PCM_24')
