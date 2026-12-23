import sys,sherpa_onnx,soundfile as sf
from scipy.signal import resample_poly
from say import L
D='sherpa-onnx-whisper-base.en/base.en-';rec=sherpa_onnx.OfflineRecognizer.from_whisper(encoder=D+'encoder.int8.onnx',decoder=D+'decoder.int8.onnx',tokens=D+'tokens.txt',num_threads=2)
x,r=sf.read(sys.argv[1]);x=resample_poly(x.mean(1),1,3)
for a,b,s in L:
    st=rec.create_stream();st.accept_waveform(16000,x[int((a-.1)*16000):int((b+.25)*16000)].astype('float32'));rec.decode_stream(st);print(' ',a,st.result.text)
