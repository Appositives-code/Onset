import sys,json,numpy as np,soundfile as sf,sherpa_onnx,re
from kokoro_onnx import Kokoro
from scipy.signal import resample_poly
# start, latest end, words
L=[(.45,3.75,"There's an app for every little thing you do on your Mac."),
(6.25,8.1,"Or... there's just one."),
(8.4,11.05,"Your alerts, your music, your day."),
(11.4,13.85,"All of it, right there in the notch."),
(14.3,17.7,"Drag any file, and turn it into the one you need."),
(18.5,21.4,"Every app you own is a few letters away."),
(22.4,25.6,"Windows fall perfectly into place."),
(26.4,29.6,"It finds the clutter, and asks before it cleans."),
(30.6,33.8,"Sixty-seven more tools, ready when you are."),
(37.1,41.2,"Onset. One tool, for everything on your Mac.")]
def trim(x,r):
    e=np.abs(x);i=np.where(e>.012)[0];return x[max(0,i[0]-int(.02*r)):i[-1]+int(.09*r)]
if __name__=="__main__":
    k=Kokoro('k.onnx','voices.bin');D='sherpa-onnx-whisper-base.en/base.en-'
    rec=sherpa_onnx.OfflineRecognizer.from_whisper(encoder=D+'encoder.int8.onnx',decoder=D+'decoder.int8.onnx',tokens=D+'tokens.txt',num_threads=2)
    n=lambda s:re.sub(r'[^a-z0-9 ]','',s.lower().replace('sixty-seven','67').replace('67','67')).split()
    for v in sys.argv[2:]:
        sp=float(sys.argv[1]);bad=[];over=[];f0=[]
        for i,(a,b,s) in enumerate(L):
            x,r=k.create(s,voice=v,speed=sp,lang='en-gb' if v[0]=='b' else 'en-us');x=trim(x,r);sf.write(f'{v}-{i}.wav',x,r)
            st=rec.create_stream();st.accept_waveform(16000,resample_poly(x,2,3).astype('float32'));rec.decode_stream(st);h=st.result.text
            if n(h)!=n(s):bad.append((i,h.strip()))
            d=len(x)/r
            if d>b-a:over.append((i,round(d-(b-a),2)))
            for q in range(0,len(x)-1200,600):
                w=x[q:q+1200]-x[q:q+1200].mean()
                if np.sqrt((w**2).mean())>.03:
                    c=np.correlate(w,w,'full')[1199:];lo,hi=int(r/260),int(r/65);p=lo+np.argmax(c[lo:hi])
                    if c[p]>.5*c[0]:f0.append(r/p)
        print(v,sp,'pitch',round(np.median(f0)),'range',np.round(12*np.log2(np.percentile(f0,90)/np.percentile(f0,10)),1),'late',over,'misheard',bad)
