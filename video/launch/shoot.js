// node shoot.js sheet name t1 t2 ...   |   node shoot.js film fps workers sub
const {chromium}=require('playwright'),http=require('http'),fs=require('fs'),cp=require('child_process'),D=__dirname+'/';
const ty={js:'text/javascript',html:'text/html',svg:'image/svg+xml',png:'image/png',woff2:'font/woff2'};
const srv=http.createServer((q,r)=>{const p=D+(q.url.split('?')[0].slice(1)||'index.html');fs.readFile(p,(e,d)=>{r.writeHead(e?404:200,{'content-type':ty[p.split('.').pop()]||'application/octet-stream'});r.end(d)})}).listen(0,async()=>{
const url='http://localhost:'+srv.address().port,open=async()=>{const b=await chromium.launch(),p=await b.newPage({viewport:{width:1920,height:1080}});p.on('pageerror',e=>{console.log('ERR',e.message);process.exit(1)});p.on('console',m=>m.type()=='error'&&console.log(m.text()));await p.goto(url);await p.waitForFunction('window.READY',{timeout:20000});return[b,p]};
const [m,...a]=process.argv.slice(2);
if(m=='sheet'){const dir=D+'st-'+a[0];fs.rmSync(dir,{recursive:true,force:true});fs.mkdirSync(dir);const[b,p]=await open();fs.writeFileSync(D+'events.json',JSON.stringify(await p.evaluate('EV')));let i=0;for(const t of a.slice(1)){await p.evaluate(t=>render(t),+t);await p.screenshot({path:`${dir}/${String(i++).padStart(3,'0')}.jpg`,type:'jpeg',quality:88})}await b.close();
 cp.execSync(`montage ${dir}/*.jpg -resize ${process.env.WD||640}x -tile ${process.env.TL||3}x -geometry +4+4 -background '#444' ${D}${a[0]}.jpg`)}
else{const fps=+a[0],W=+a[1],sub=+a[2]||1,N=Math.round((+a[3]||42)*fps),t0=Date.now();
 await Promise.all([...Array(W)].map(async(_,w)=>{const s=Math.floor(N*w/W),e=Math.floor(N*(w+1)/W),[b,p]=await open();
  const ff=cp.spawn('ffmpeg',['-y','-loglevel','error','-f','image2pipe','-c:v','mjpeg','-framerate',String(fps*sub),'-i','-',...(sub>1?['-vf',`tmix=frames=${sub},select=not(mod(n+1\\,${sub})),setpts=N/(${fps}*TB)`,'-r',String(fps)]:[]),'-c:v','libx264','-crf','14','-preset','veryfast','-pix_fmt','yuv420p','-threads','1',`${D}part${w}.mp4`]);ff.stderr.pipe(process.stdout);
  for(let i=s;i<e;i++)for(let k=0;k<sub;k++){await p.evaluate(t=>render(t),i/fps+k/(sub*2*fps));const q=await p.screenshot({type:'jpeg',quality:93});if(!ff.stdin.write(q))await new Promise(r=>ff.stdin.once('drain',r));if(!w&&!k&&i%60==0)console.log(i,e,((Date.now()-t0)/1000|0)+'s')}
  ff.stdin.end();await new Promise(r=>ff.on('close',r));await b.close()}));
 fs.writeFileSync(D+'parts.txt',[...Array(W)].map((_,w)=>`file part${w}.mp4`).join('\n'));cp.execSync(`cd ${D}&&ffmpeg -y -loglevel error -f concat -i parts.txt -c copy video.mp4`);console.log('film',((Date.now()-t0)/1000|0)+'s')}
srv.close()});
