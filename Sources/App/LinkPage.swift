/// The page behind a link that expires. The sun goes down as the time runs out.
enum LinkPage {
    static let html = #"""
    <!doctype html>
    <html lang="en"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
    <meta name="referrer" content="no-referrer"><meta name="robots" content="noindex">
    <meta name="theme-color" content="#060a13">
    <title>Shared with Onset</title>
    <style>
    \#(PhonePage.look)
    li button { cursor: pointer }
    li button[disabled] { cursor: default; opacity: .5 }
    li button:focus-visible { border-radius: 8px }
    h1 { overflow-wrap: anywhere }
    </style></head>
    <body>
    <div class="sky" aria-hidden="true"><div class="sun"></div></div>
    <main id="main">
    <h1 id="say">Opening</h1><p id="more" aria-live="polite"></p>
    <ul id="list"></ul>
    </main>
    <script>
    \#(PhonePage.cipher)
    const home = location.pathname.replace(/\/+$/, ''), at = id => document.getElementById(id), piece = 2000000;
    const random = n => crypto.getRandomValues(new Uint8Array(n)), hex = b => [...b].map(v => v.toString(16).padStart(2, '0')).join('');
    const bytes = s => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
    const size = n => n < 1e6 ? Math.max(1, Math.round(n / 1e3)) + ' KB' : n < 1e9 ? (n / 1e6).toFixed(1) + ' MB' : (n / 1e9).toFixed(2) + ' GB';
    const rise = v => document.documentElement.style.setProperty('--rise', v), say = (a, b) => { at('say').textContent = a; at('more').textContent = b };
    const who = hex(random(8)); let key = null, ends = 0, whole = 1, busy = false, over = false;
    const finish = () => { over = true; rise(0); at('list').replaceChildren(); say('This link has ended', 'Ask for a new one if you still need the file.') };

    async function ask(head) {
      const nonce = random(12), r = await fetch(home + '/box', { method: 'POST', body: seal(key, text(JSON.stringify(head) + '\n'), 'link:ask', nonce) });
      if (!r.ok) throw r.status;
      const box = unseal(key, new Uint8Array(await r.arrayBuffer()), 'link:answer:' + hex(nonce)); if (!box) throw 403;
      const cut = box.indexOf(10), h = JSON.parse(new TextDecoder().decode(box.subarray(0, cut))); if (h.e) throw h.e;
      return [h, box.slice(cut + 1)];
    }
    function left() {
      const s = Math.max(0, Math.round((ends - Date.now()) / 1000));
      return s >= 172800 ? Math.floor(s / 86400) + ' days' : s >= 7200 ? Math.floor(s / 3600) + ' hours' : s >= 120 ? Math.floor(s / 60) + ' minutes' : s + (s === 1 ? ' second' : ' seconds');
    }
    function tick() {
      if (over) return; if (Date.now() >= ends && !busy) return finish();
      if (!busy) { rise(Math.min(1, Math.max(0, (ends - Date.now()) / whole))); at('more').textContent = 'This link ends in ' + left() + '.' }
      setTimeout(tick, 1000);
    }
    async function save(f, i, b) {
      if (busy) return; busy = true; b.disabled = true; const tip = b.lastElementChild;
      try {
        const parts = []; let h, got = 0, d;
        for (let n = 0; !h || !h.last; n++) {
          // Wi-Fi can blink, so a piece gets three tries.
          for (let go = 1; ; go++) try { [h, d] = await ask({ k: 'get', f: i, i: n, who }); break } catch (e) { if (typeof e === 'number' || typeof e === 'string' || go === 3) throw e; await new Promise(r => setTimeout(r, 900)) }
          parts.push(d); got += d.length; tip.textContent = Math.floor(100 * Math.min(1, got / (f.size || 1))) + '%';
        }
        const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob(parts, { type: h.type })); a.download = f.name; a.click(); tip.textContent = 'Saved';
      } catch (e) { tip.textContent = e === 404 ? 'Ended' : e === 'used' ? 'Already used' : e === 'gone' ? 'No longer there' : 'Try again' }
      busy = false; b.disabled = tip.textContent === 'Already used';
    }
    (async () => {
      try { key = bytes(location.hash.slice(1)); if (key.length !== 32) throw 0 } catch { return say('Part of this link is missing', 'Copy the whole link, with everything after the # sign.') }
      try {
        const [h] = await ask({ k: 'list' }); whole = h.whole * 1000; ends = Date.now() + h.left * 1000;
        at('say').textContent = h.files.length === 1 ? h.files[0].name : h.files.length + ' files';
        at('list').replaceChildren(...h.files.map((f, i) => {
          const row = document.createElement('li'), b = document.createElement('button'), name = document.createElement('span'), tip = document.createElement('span');
          b.type = 'button'; b.onclick = () => save(f, i, b); name.textContent = h.files.length === 1 ? 'Save this file' : f.name; tip.textContent = size(f.size); b.append(name, tip); row.append(b); return row;
        }));
        tick();
      } catch (e) { e === 404 ? finish() : e === 403 ? say('Part of this link is missing', 'Copy the whole link, with everything after the # sign.') : say("That Mac isn't answering", 'It has to be awake and on the same Wi-Fi as you.') }
    })();
    </script></body></html>
    """#
    /// What a link says once it has ended.
    static let ended = #"""
    <!doctype html>
    <html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"><meta name="theme-color" content="#060a13"><title>This link has ended</title>
    <style>
    \#(PhonePage.look)
    </style></head>
    <body><div class="sky" aria-hidden="true"><div class="sun"></div></div><main><h1>This link has ended</h1><p>Ask for a new one if you still need the file.</p></main></body></html>
    """#
}
