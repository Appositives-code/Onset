/// The page the phone opens. The sun comes up over the horizon as files cross to the Mac.
enum PhonePage {
    /// The look both pages share.
    static let look = #"""
    :root { color-scheme: dark; --rise: 0; --sun: #f58c45; --sky: #5aa9ff }
    * { box-sizing: border-box; -webkit-tap-highlight-color: transparent }
    body { margin: 0; min-height: 100dvh; background: #060a13; color: #f2f5fa; font: 17px/1.4 -apple-system, system-ui, sans-serif }
    .sky { position: relative; height: 36dvh; min-height: 200px; overflow: hidden; background: linear-gradient(#060a13, #132a52); border-bottom: 1px solid rgba(255, 255, 255, .3) }
    .sky::before { content: ""; position: absolute; inset: 0; background: radial-gradient(70% 90% at 50% 100%, rgba(245, 140, 69, .75), rgba(245, 140, 69, 0)); opacity: calc(.35 + var(--rise) * .65); transition: opacity .4s }
    .sun { position: absolute; left: 50%; bottom: -92px; width: 92px; height: 92px; margin-left: -46px; border-radius: 50%; background: var(--sun); box-shadow: 0 0 80px 10px rgba(245, 140, 69, .55); transform: translateY(calc(-30px - var(--rise) * 118px)); transition: transform .45s cubic-bezier(.2, .8, .3, 1) }
    main { max-width: 520px; margin: 0 auto; padding: 26px 22px calc(28px + env(safe-area-inset-bottom)) }
    h1 { margin: 0; font-size: 28px; line-height: 1.15; letter-spacing: -.02em }
    p { margin: 6px 0 22px; color: #a9b4c6 }
    .go, button { display: block; width: 100%; min-height: 54px; padding: 15px 18px; border: 0; border-radius: 18px; font: inherit; font-weight: 650; text-align: center; background: var(--sky); color: #04101f }
    .go:active, button:active { opacity: .75 }
    .busy .go, .busy button { opacity: .45; pointer-events: none }
    #pick { position: absolute; opacity: 0; width: 1px; height: 1px }
    #pick:focus-visible + .go, input:focus-visible, button:focus-visible, a:focus-visible { outline: 3px solid var(--sun); outline-offset: 3px }
    form { display: flex; gap: 10px; margin-top: 14px }
    form input { flex: 1; min-width: 0; min-height: 54px; padding: 0 16px; border: 1px solid rgba(255, 255, 255, .16); border-radius: 18px; background: rgba(255, 255, 255, .07); color: inherit; font: inherit }
    form button { width: auto; background: rgba(255, 255, 255, .14); color: inherit }
    h2 { margin: 30px 0 8px; font-size: 17px }
    ul { margin: 0; padding: 0; list-style: none }
    li a, li button { display: flex; justify-content: space-between; gap: 14px; min-height: 0; padding: 14px 2px; border-radius: 0; border-bottom: 1px solid rgba(255, 255, 255, .1); background: none; color: inherit; font-weight: 400; text-align: left; text-decoration: none }
    li img { display: block; width: 100%; margin-top: 12px; border-radius: 18px }
    li span:first-child { overflow: hidden; text-overflow: ellipsis; white-space: nowrap }
    li span:last-child { color: #a9b4c6; flex: none }
    .got span:last-child { color: var(--sky); font-weight: 650 }
    @media (prefers-reduced-motion: reduce) { .sun, .sky::before { transition: none } }
    """#
    /// Shared with the page behind a link that expires.
    static let cipher = #"""
    // Sealing: ChaCha20-Poly1305 (RFC 8439). The key comes from the code on the Mac and never crosses the network.
    const words = b => new Uint32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
    function stream(key, nonce, count, data) {
      const k = words(key), n = words(nonce), out = new Uint8Array(data.length), b = new Uint32Array(16), bytes = new Uint8Array(b.buffer);
      const s = [0x61707865, 0x3320646e, 0x79622d32, 0x6b206574, ...k, count, ...n].map(v => v | 0);
      for (let p = 0; p < data.length; p += 64) {
        let x0 = s[0], x1 = s[1], x2 = s[2], x3 = s[3], x4 = s[4], x5 = s[5], x6 = s[6], x7 = s[7], x8 = s[8], x9 = s[9], x10 = s[10], x11 = s[11], x12 = s[12], x13 = s[13], x14 = s[14], x15 = s[15];
        for (let r = 0; r < 10; r++) {
      x0=x0+x4|0;x12^=x0;x12=x12<<16|x12>>>16;x8=x8+x12|0;x4^=x8;x4=x4<<12|x4>>>20;x0=x0+x4|0;x12^=x0;x12=x12<<8|x12>>>24;x8=x8+x12|0;x4^=x8;x4=x4<<7|x4>>>25;
      x1=x1+x5|0;x13^=x1;x13=x13<<16|x13>>>16;x9=x9+x13|0;x5^=x9;x5=x5<<12|x5>>>20;x1=x1+x5|0;x13^=x1;x13=x13<<8|x13>>>24;x9=x9+x13|0;x5^=x9;x5=x5<<7|x5>>>25;
      x2=x2+x6|0;x14^=x2;x14=x14<<16|x14>>>16;x10=x10+x14|0;x6^=x10;x6=x6<<12|x6>>>20;x2=x2+x6|0;x14^=x2;x14=x14<<8|x14>>>24;x10=x10+x14|0;x6^=x10;x6=x6<<7|x6>>>25;
      x3=x3+x7|0;x15^=x3;x15=x15<<16|x15>>>16;x11=x11+x15|0;x7^=x11;x7=x7<<12|x7>>>20;x3=x3+x7|0;x15^=x3;x15=x15<<8|x15>>>24;x11=x11+x15|0;x7^=x11;x7=x7<<7|x7>>>25;
      x0=x0+x5|0;x15^=x0;x15=x15<<16|x15>>>16;x10=x10+x15|0;x5^=x10;x5=x5<<12|x5>>>20;x0=x0+x5|0;x15^=x0;x15=x15<<8|x15>>>24;x10=x10+x15|0;x5^=x10;x5=x5<<7|x5>>>25;
      x1=x1+x6|0;x12^=x1;x12=x12<<16|x12>>>16;x11=x11+x12|0;x6^=x11;x6=x6<<12|x6>>>20;x1=x1+x6|0;x12^=x1;x12=x12<<8|x12>>>24;x11=x11+x12|0;x6^=x11;x6=x6<<7|x6>>>25;
      x2=x2+x7|0;x13^=x2;x13=x13<<16|x13>>>16;x8=x8+x13|0;x7^=x8;x7=x7<<12|x7>>>20;x2=x2+x7|0;x13^=x2;x13=x13<<8|x13>>>24;x8=x8+x13|0;x7^=x8;x7=x7<<7|x7>>>25;
      x3=x3+x4|0;x14^=x3;x14=x14<<16|x14>>>16;x9=x9+x14|0;x4^=x9;x4=x4<<12|x4>>>20;x3=x3+x4|0;x14^=x3;x14=x14<<8|x14>>>24;x9=x9+x14|0;x4^=x9;x4=x4<<7|x4>>>25;
        }
        b[0] = x0 + s[0]; b[1] = x1 + s[1]; b[2] = x2 + s[2]; b[3] = x3 + s[3]; b[4] = x4 + s[4]; b[5] = x5 + s[5]; b[6] = x6 + s[6]; b[7] = x7 + s[7]; b[8] = x8 + s[8]; b[9] = x9 + s[9]; b[10] = x10 + s[10]; b[11] = x11 + s[11]; b[12] = x12 + s[12]; b[13] = x13 + s[13]; b[14] = x14 + s[14]; b[15] = x15 + s[15];
        const end = Math.min(64, data.length - p); for (let i = 0; i < end; i++) out[p + i] = data[p + i] ^ bytes[i];
        s[12] = s[12] + 1 | 0;
      }
      return out;
    }
    function tag(key, blocks) {
      const le = b => b.reduceRight((n, v) => n << 8n | BigInt(v), 0n), r = le(key.subarray(0, 16)) & 0x0ffffffc0ffffffc0ffffffc0fffffffn;
      const [r0, r1, r2, r3, r4, r5, r6, r7, r8, r9] = Array.from({ length: 10 }, (_, i) => Number(r >> BigInt(13 * i) & 8191n)), f1 = r1 * 5, f2 = r2 * 5, f3 = r3 * 5, f4 = r4 * 5, f5 = r5 * 5, f6 = r6 * 5, f7 = r7 * 5, f8 = r8 * 5, f9 = r9 * 5;
      let h0 = 0, h1 = 0, h2 = 0, h3 = 0, h4 = 0, h5 = 0, h6 = 0, h7 = 0, h8 = 0, h9 = 0;
      for (const m of blocks) for (let p = 0; p < m.length; p += 16) {
        const t0 = m[p + 0] | m[p + 1] << 8, t1 = m[p + 2] | m[p + 3] << 8, t2 = m[p + 4] | m[p + 5] << 8, t3 = m[p + 6] | m[p + 7] << 8, t4 = m[p + 8] | m[p + 9] << 8, t5 = m[p + 10] | m[p + 11] << 8, t6 = m[p + 12] | m[p + 13] << 8, t7 = m[p + 14] | m[p + 15] << 8;
        h0 += t0 & 8191; h1 += (t0 >>> 13 | t1 << 3) & 8191; h2 += (t1 >>> 10 | t2 << 6) & 8191; h3 += (t2 >>> 7 | t3 << 9) & 8191; h4 += (t3 >>> 4 | t4 << 12) & 8191;
        h5 += t4 >>> 1 & 8191; h6 += (t4 >>> 14 | t5 << 2) & 8191; h7 += (t5 >>> 11 | t6 << 5) & 8191; h8 += (t6 >>> 8 | t7 << 8) & 8191; h9 += t7 >>> 5 | 2048;
        let c;
        c = h0*r0 + h1*f9 + h2*f8 + h3*f7 + h4*f6 + h5*f5 + h6*f4 + h7*f3 + h8*f2 + h9*f1; const d0 = c & 8191;
        c = (c >>> 13) + h0*r1 + h1*r0 + h2*f9 + h3*f8 + h4*f7 + h5*f6 + h6*f5 + h7*f4 + h8*f3 + h9*f2; const d1 = c & 8191;
        c = (c >>> 13) + h0*r2 + h1*r1 + h2*r0 + h3*f9 + h4*f8 + h5*f7 + h6*f6 + h7*f5 + h8*f4 + h9*f3; const d2 = c & 8191;
        c = (c >>> 13) + h0*r3 + h1*r2 + h2*r1 + h3*r0 + h4*f9 + h5*f8 + h6*f7 + h7*f6 + h8*f5 + h9*f4; const d3 = c & 8191;
        c = (c >>> 13) + h0*r4 + h1*r3 + h2*r2 + h3*r1 + h4*r0 + h5*f9 + h6*f8 + h7*f7 + h8*f6 + h9*f5; const d4 = c & 8191;
        c = (c >>> 13) + h0*r5 + h1*r4 + h2*r3 + h3*r2 + h4*r1 + h5*r0 + h6*f9 + h7*f8 + h8*f7 + h9*f6; const d5 = c & 8191;
        c = (c >>> 13) + h0*r6 + h1*r5 + h2*r4 + h3*r3 + h4*r2 + h5*r1 + h6*r0 + h7*f9 + h8*f8 + h9*f7; const d6 = c & 8191;
        c = (c >>> 13) + h0*r7 + h1*r6 + h2*r5 + h3*r4 + h4*r3 + h5*r2 + h6*r1 + h7*r0 + h8*f9 + h9*f8; const d7 = c & 8191;
        c = (c >>> 13) + h0*r8 + h1*r7 + h2*r6 + h3*r5 + h4*r4 + h5*r3 + h6*r2 + h7*r1 + h8*r0 + h9*f9; const d8 = c & 8191;
        c = (c >>> 13) + h0*r9 + h1*r8 + h2*r7 + h3*r6 + h4*r5 + h5*r4 + h6*r3 + h7*r2 + h8*r1 + h9*r0; const d9 = c & 8191;
        c = d0 + (c >>> 13) * 5; h0 = c & 8191; h1 = d1 + (c >>> 13); h2 = d2; h3 = d3; h4 = d4; h5 = d5; h6 = d6; h7 = d7; h8 = d8; h9 = d9;
      }
      let h = 0n; [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9].forEach((v, i) => h += BigInt(v) << BigInt(13 * i));
      h = h % ((1n << 130n) - 5n) + le(key.subarray(16, 32));
      return Uint8Array.from({ length: 16 }, (_, i) => Number(h >> BigInt(8 * i) & 255n));
    }
    const join = (...l) => { const o = new Uint8Array(l.reduce((n, a) => n + a.length, 0)); let p = 0; for (const a of l) { o.set(a, p); p += a.length } return o };
    const text = s => new TextEncoder().encode(s), even = b => b.length % 16 ? join(b, new Uint8Array(16 - b.length % 16)) : b;
    function mark(key, nonce, about, body) {
      const n = new Uint8Array(16), v = new DataView(n.buffer); v.setUint32(0, about.length, true); v.setUint32(8, body.length, true);
      return tag(stream(key, nonce, 0, new Uint8Array(32)), [even(about), even(body), n]);
    }
    function seal(key, data, about, nonce = crypto.getRandomValues(new Uint8Array(12))) {
      const body = stream(key, nonce, 1, data); return join(nonce, body, mark(key, nonce, text(about), body));
    }
    function unseal(key, box, about) {
      if (box.length < 28) return null;
      const nonce = box.slice(0, 12), body = box.slice(12, -16), a = mark(key, nonce, text(about), body), b = box.subarray(-16);
      return a.reduce((n, v, i) => n | v ^ b[i], 0) ? null : stream(key, nonce, 1, body);
    }
    """#
    static let html = #"""
    <!doctype html>
    <html lang="en"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
    <meta name="referrer" content="no-referrer">
    <meta name="apple-mobile-web-app-capable" content="yes">
    <meta name="apple-mobile-web-app-title" content="Onset">
    <meta name="theme-color" content="#060a13">
    <title>Onset</title>
    <style>
    \#(look)
    </style></head>
    <body>
    <div class="sky" aria-hidden="true"><div class="sun"></div></div>
    <main id="main">
    <div aria-live="polite"><h1 id="say">Send to your Mac</h1><p id="more">Photos, videos and files land right by the notch.</p></div>
    <input id="pick" type="file" multiple><label class="go" for="pick">Choose photos or files</label>
    <form id="note"><input id="text" type="text" placeholder="A link or some text" aria-label="A link or some text" autocomplete="off"><button>Send</button></form>
    <section id="back" hidden><h2>From your Mac</h2><ul id="list"></ul></section>
    </main>
    <script>
    \#(cipher)
    const home = location.pathname.replace(/\/+$/, ''), at = id => document.getElementById(id), place = 'onset' + home, piece = 2000000;
    const say = (a, b) => { at('say').textContent = a; at('more').textContent = b };
    const rise = v => document.documentElement.style.setProperty('--rise', v);
    const lost = () => say("Your Mac isn't answering", 'Open the Phone page in Onset and scan the code again.');
    const why = code => code === 'space' ? 'There is not enough space on your Mac.' : code === 'gone' ? 'Your Mac no longer offers this file.' : code === 403 || code === 404 ? 'This code has expired. Scan the new one in Onset.' : 'Something went wrong. Try again.';
    const failed = code => { rise(0); code ? say("That didn't go through", why(code)) : lost() };
    const random = n => crypto.getRandomValues(new Uint8Array(n)), hex = b => [...b].map(v => v.toString(16).padStart(2, '0')).join('');
    const bytes = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
    let busy = false, last = '', me = null, scan = null;

    function post(path, data, onPart) {
      return new Promise((done, no) => {
        const x = new XMLHttpRequest();
        x.open('POST', home + path); x.responseType = 'arraybuffer'; x.timeout = 60000;
        if (onPart) x.upload.onprogress = e => onPart(e.loaded);
        x.onload = () => x.status === 200 ? done(new Uint8Array(x.response)) : no(x.status);
        x.onerror = x.ontimeout = () => no(0);
        x.send(data);
      });
    }
    // Sends one sealed message and opens the sealed answer.
    async function ask(head, body, onPart) {
      const who = me ? me.id : '', key = me ? me.key : scan, nonce = random(12), data = join(text(JSON.stringify(head) + '\n'), body || new Uint8Array());
      const box = unseal(key, await post('/box' + (who ? '?d=' + who : ''), seal(key, data, 'ask:' + who, nonce), onPart), 'answer:' + who + ':' + hex(nonce));
      if (!box) throw 403;
      const cut = box.indexOf(10), h = JSON.parse(new TextDecoder().decode(box.subarray(0, cut))); if (h.e) throw h.e;
      return [h, box.slice(cut + 1)];
    }
    // The part of an address after # stays on the phone, so that is where the key lives.
    async function meet() {
      const mark = location.hash.slice(1); let kept = null;
      try { kept = localStorage.getItem(place) } catch {}
      for (const s of [mark.includes('.') ? mark : null, kept]) if (s && !me) {
        const [id, key] = s.split('.'); me = { id, key: bytes(key) };
        try { await ask({ k: 'list' }) } catch (code) { if (code !== 403) throw code; me = null }
      }
      if (!me && mark && !mark.includes('.')) {
        scan = bytes(mark); const a = navigator.userAgent, name = /iPad/.test(a) ? 'iPad' : /iPhone/.test(a) ? 'iPhone' : /Android/.test(a) ? 'Android phone' : 'Browser';
        const [h] = await ask({ k: 'pair', name }); me = { id: h.id, key: bytes(h.key) }; const s = h.id + '.' + h.key;
        history.replaceState(null, '', '#' + s); try { localStorage.setItem(place, s) } catch {}
      }
      if (!me) throw 403;
    }
    function lock(on) { busy = on; at('main').className = on ? 'busy' : '' }

    at('pick').onchange = async e => {
      const files = [...e.target.files]; if (!files.length || busy) return;
      const total = files.reduce((n, f) => n + f.size, 0) || 1; let sent = 0;
      lock(true); rise(0);
      try {
        for (const [i, f] of files.entries()) {
          say(files.length > 1 ? `Sending ${i + 1} of ${files.length}` : 'Sending', f.name);
          const x = hex(random(8)), count = Math.max(1, Math.ceil(f.size / piece));
          for (let p = 0; p < count; p++) {
            const part = new Uint8Array(await f.slice(p * piece, (p + 1) * piece).arrayBuffer()), head = { k: 'part', x, i: p, last: p === count - 1, name: f.name, size: f.size, n: i + 1, of: files.length };
            // Wi-Fi can blink, so a piece gets three tries.
            for (let go = 1; ; go++) try { await ask(head, part, n => rise(Math.min(1, (sent + Math.min(n, part.length)) / total))); break } catch (code) { if (code || go === 3) throw code; await new Promise(r => setTimeout(r, 900)) }
            sent += part.length;
          }
        }
        rise(1); say("It's on your Mac", files.length > 1 ? `All ${files.length} arrived.` : files[0].name);
      } catch (code) { failed(code) }
      e.target.value = ''; lock(false);
    };
    at('note').onsubmit = async e => {
      e.preventDefault(); const t = at('text').value.trim(); if (!t || busy) return;
      lock(true);
      try { await ask({ k: 'text' }, text(t)); at('text').value = ''; rise(1); say("It's on your Mac", /^https?:\/\/\S+$/i.test(t) ? 'The link is waiting in the notch.' : 'The text is ready to paste.') } catch (code) { failed(code) }
      lock(false);
    };

    const size = n => n < 1e6 ? Math.max(1, Math.round(n / 1e3)) + ' KB' : n < 1e9 ? (n / 1e6).toFixed(1) + ' MB' : (n / 1e9).toFixed(2) + ' GB';
    async function save(f, row) {
      if (busy) return; lock(true); rise(0); say('Getting it from your Mac', f.name);
      try {
        const parts = []; let h, got = 0, b;
        for (let i = 0; !h || !h.last; i++) { [h, b] = await ask({ k: 'get', id: f.id, i }); parts.push(b); got += b.length; rise(Math.min(1, got / (f.size || 1))) }
        const blob = new Blob(parts, { type: h.type }), a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = f.name; a.className = 'got';
        const name = document.createElement('span'), tip = document.createElement('span'); name.textContent = f.name; tip.textContent = 'Save'; a.append(name, tip); row.replaceChildren(a);
        if (h.type.startsWith('image/')) { const p = document.createElement('img'); p.src = a.href; p.alt = f.name; row.append(p); say("It's here", 'Press and hold the picture to keep it in Photos.') } else { say("It's here", 'Tap Save if your phone doesn\'t ask by itself.'); a.click() }
      } catch (code) { failed(code) }
      lock(false);
    }
    async function look() {
      if (document.visibilityState === 'visible' && !busy) {
        try {
          const [{ files }] = await ask({ k: 'list' }), now = JSON.stringify(files);
          if (now !== last) {
            last = now; at('back').hidden = !files.length;
            at('list').replaceChildren(...files.map(f => {
              const row = document.createElement('li'), a = document.createElement('button'), name = document.createElement('span'), big = document.createElement('span');
              a.type = 'button'; a.onclick = () => save(f, row); name.textContent = f.name; big.textContent = size(f.size); a.append(name, big); row.append(a); return row;
            }));
          }
        } catch (code) { if (code === 404 || code === 403) return say('This code has expired', 'Scan the new one in Onset.') }
      }
      setTimeout(look, 2500);
    }
    lock(true); meet().then(() => { lock(false); look() }, code => code ? say('Scan the code on your Mac', 'Open the Phone page in Onset and point the camera at it.') : lost());
    </script></body></html>
    """#
}
