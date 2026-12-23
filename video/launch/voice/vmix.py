import sys,numpy as np,soundfile as sf,subprocess
from scipy.signal import resample_poly,butter,sosfilt,fftconvolve
from say import L
v=sys.argv[1];F='../';R=48000;N=42*R;m,_=sf.read(F+'mix.wav');m=m[:N]*10**(2.8/20)
vo=np.zeros(N)
for i,(a,b,s) in enumerate(L):
    x,r=sf.read(f'{v}-{i}.wav');x=resample_poly(x,2,1);x=sosfilt(butter(2,75,'high',fs=R,output='sos'),x)
    act=np.abs(x)>.02;x*=.17/np.sqrt((x[act]**2).mean())
    n=int(.012*R);x[:n]*=np.linspace(0,1,n);x[-n:]*=np.linspace(1,0,n);j=int(a*R);vo[j:j+len(x)]+=x
# even compression, a little warmth, a little air
e=np.sqrt(np.maximum(sosfilt(butter(1,12,fs=R,output='sos'),vo**2),1e-9));vo*=np.minimum(1,(.13/e))**.45
vo=vo+.12*sosfilt(butter(1,[120,260],'band',fs=R,output='sos'),vo)+.16*sosfilt(butter(1,[3000,7000],'band',fs=R,output='sos'),vo)
t=np.arange(int(.5*R))/R;rng=np.random.default_rng(3);ir=rng.standard_normal((len(t),2))*np.exp(-t*13)[:,None];ir=sosfilt(butter(2,[300,5000],'band',fs=R,output='sos'),ir,axis=0);ir/=np.sqrt((ir**2).sum(0))
V=vo[:,None]*1.45+np.stack([fftconvolve(vo,ir[:,c])[:N] for c in(0,1)],1)*.09
# music steps back 8 dB just before each line and returns after it; dips a further touch in the speech band
g=np.zeros(N)
for i,(a,b,s) in enumerate(L):
    d=sf.info(f'{v}-{i}.wav').duration;g[max(0,int((a-.12)*R)):int((a+d+.08)*R)]=1
k=int(.22*R);g=np.clip(fftconvolve(g,np.hanning(k)/np.hanning(k).sum(),'same'),0,1)
band=sosfilt(butter(1,[700,3500],'band',fs=R,output='sos'),m,axis=0)
M=m*(10**(-8*g/20))[:,None]-band*(.3*g*10**(-8/20))[:,None]
sf.write(f'vm-{v}.wav',M+V,R,subtype='PCM_24')
I=[(int(a*R),int((a+sf.info(f"{v}-{i}.wav").duration)*R)) for i,(a,b,s) in enumerate(L)];db=lambda x:20*np.log10(np.sqrt((x**2).mean())+1e-9)
print(v,'voice above music, dB, line by line:',[round(float(db(V[p:q])-db(M[p:q]))) for p,q in I])
