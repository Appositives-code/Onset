v/bin/python vmix.py $1
G=$(ffmpeg -hide_banner -nostats -i vm-$1.wav -af ebur128 -f null - 2>&1 | tail -10 | awk '/I:/{print -14-$2+0.2}')
ffmpeg -y -loglevel error -i vm-$1.wav -af "volume=${G}dB,aresample=192000,alimiter=limit=0.8:attack=3:release=60:level=false,aresample=48000" $2.wav
ffmpeg -y -loglevel error -i ../g.mp4 -i $2.wav -map 0:v -map 1:a -c:v copy -c:a aac -b:a 256k -movflags +faststart -t 42 $2.mp4
echo $2 gain $G $(ffmpeg -hide_banner -nostats -i $2.mp4 -vn -af ebur128=peak=true -f null - 2>&1 | tail -14 | grep -E "I:|Peak:")
v/bin/python hear.py $2.wav
