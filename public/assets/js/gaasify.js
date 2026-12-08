/* Gaasify website helper.
   1) Saves contact-form messages (database function submit_lead).
   2) Counts visits and button use anonymously (database function track_events).
   Both go to Supabase. If anything here fails, the website keeps working.
   Settings live in config.js. Privacy: see privacy.html. */
(function () {
  'use strict';

  var C = window.GAASIFY_CONFIG || {};
  var BASE = String(C.supabaseUrl || '').replace(/\/+$/, '');
  var KEY = C.supabasePublishableKey || '';
  var configured = !!(BASE && KEY);

  // Respect "Do Not Track" and "Global Privacy Control". Skip automated browsers.
  var n = navigator;
  var dnt = n.doNotTrack === '1' || n.doNotTrack === 'yes' || window.doNotTrack === '1' || n.msDoNotTrack === '1';
  var gpc = n.globalPrivacyControl === true;
  var counting = configured && C.tracking !== false && !dnt && !gpc && n.webdriver !== true;

  // ---- anonymous ids ------------------------------------------------------
  var memory = {};
  function randomId(len) {
    var out = '', i, bytes;
    try {
      bytes = new Uint8Array(len);
      (window.crypto || window.msCrypto).getRandomValues(bytes);
      for (i = 0; i < len; i++) out += (bytes[i] % 36).toString(36);
    } catch (e) {
      for (i = 0; i < len; i++) out += Math.floor(Math.random() * 36).toString(36);
    }
    return out;
  }
  function keep(kind, key, len) {
    try {
      var box = window[kind], v = box.getItem(key);
      if (v && /^[a-z0-9-]{8,48}$/.test(v)) return v;
      v = randomId(len);
      box.setItem(key, v);
      return v;
    } catch (e) {
      return memory[kind + key] || (memory[kind + key] = randomId(len));
    }
  }
  var vid = counting ? keep('localStorage', 'gx_vid', 24) : null; // same browser, many visits
  var sid = counting ? keep('sessionStorage', 'gx_sid', 20) : null; // one visit

  // ---- network ------------------------------------------------------------
  function call(fn, payload, opts) {
    opts = opts || {};
    var ctrl = window.AbortController ? new AbortController() : null;
    var timer = ctrl && opts.timeout ? setTimeout(function () { ctrl.abort(); }, opts.timeout) : null;
    return fetch(BASE + '/rest/v1/rpc/' + fn, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', apikey: KEY },
      body: JSON.stringify({ payload: payload }),
      keepalive: !!opts.keepalive,
      credentials: 'omit',
      signal: ctrl ? ctrl.signal : undefined
    }).then(function (res) {
      if (timer) clearTimeout(timer);
      return res.json().catch(function () { return null; }).then(function (json) {
        return { status: res.status, json: json };
      });
    }, function (err) {
      if (timer) clearTimeout(timer);
      throw err;
    });
  }

  // ---- usage counts -------------------------------------------------------
  var queue = [], timer = null;

  function context() {
    var q = new URLSearchParams(location.search), ref = '';
    try {
      if (document.referrer) {
        var host = new URL(document.referrer).hostname.replace(/^www\./, '');
        if (host && host !== location.hostname.replace(/^www\./, '')) ref = host;
      }
    } catch (e) { /* ignore */ }
    var w = innerWidth;
    return {
      path: location.pathname,
      ref: ref,
      src: q.get('utm_source') || '',
      med: q.get('utm_medium') || '',
      cmp: q.get('utm_campaign') || '',
      dev: w < 700 ? 'mobile' : w < 1100 ? 'tablet' : 'desktop',
      scr: (screen.width || w) + 'x' + (screen.height || innerHeight),
      lang: String(n.language || '').slice(0, 12)
    };
  }

  function flush() {
    if (timer) { clearTimeout(timer); timer = null; }
    while (queue.length) {
      var batch = queue.splice(0, 25);
      call('track_events', { sid: sid, vid: vid, ctx: context(), events: batch }, { keepalive: true, timeout: 8000 })
        .catch(function () { /* counting is best effort */ });
    }
  }

  function small(props) {
    var out = {}, k, v, i = 0;
    for (k in props) {
      if (!Object.prototype.hasOwnProperty.call(props, k) || i >= 6) continue;
      v = props[k];
      if (typeof v === 'string') out[k] = v.replace(/\s+/g, ' ').trim().slice(0, 80);
      else if (typeof v === 'number' || typeof v === 'boolean') out[k] = v;
      else continue;
      i++;
    }
    return out;
  }

  // Never put what a visitor typed (names, messages, dates) into an event.
  function track(name, props) {
    if (!counting || !/^[a-z0-9_]{2,40}$/.test(name)) return;
    var e = { e: name, path: location.pathname };
    if (props) e.p = small(props);
    queue.push(e);
    if (queue.length >= 10) flush();
    else if (!timer) timer = setTimeout(flush, 1500);
  }

  // ---- contact form -------------------------------------------------------
  // f = { name, contact, message, topic, website }. Always resolves: { ok: true } or { ok: false, error }.
  function saveLead(f) {
    if (!configured) return Promise.resolve({ ok: false, error: 'not_configured' });
    var body = {
      name: f.name || '',
      contact: f.contact || '',
      message: f.message || '',
      topic: f.topic || '',
      website: f.website || '',
      page: location.pathname
    };
    if (vid) body.vid = vid;
    if (sid) body.sid = sid;
    return call('submit_lead', body, { timeout: 10000 }).then(function (r) {
      var ok = r.status >= 200 && r.status < 300 && r.json && r.json.ok === true;
      track('form_submit', { ok: ok });
      return ok ? { ok: true } : { ok: false, error: (r.json && r.json.error) || 'http_' + r.status };
    }, function () {
      return { ok: false, error: 'network' };
    });
  }

  window.Gaasify = { lead: saveLead, track: track, counting: counting };

  if (!counting) return;

  // ---- what we count ------------------------------------------------------
  track('page_view');

  addEventListener('visibilitychange', function () { if (document.visibilityState === 'hidden') flush(); });
  addEventListener('pagehide', flush);

  // Buttons and links.
  function place(el) {
    if (el.closest('#float')) return 'float';
    var s = el.closest('#ready, #contact, #agents, #bench, #faq, footer, header, section[id]');
    return s ? (s.id || s.tagName.toLowerCase()) : 'page';
  }
  document.addEventListener('click', function (ev) {
    var el = ev.target && ev.target.closest ? ev.target.closest('a, button') : null;
    if (!el) return;
    var href = el.getAttribute('href') || '';
    if (/^https:\/\/wa\.me\//.test(href)) {
      track('click_whatsapp', { where: place(el) });
    } else if (/\.html([?#]|$)/.test(href) && !/^[a-z]+:/i.test(href)) {
      track('guide_click', { to: href.replace(/[?#].*$/, '') });
    } else if (el.id === 'ccopy') {
      track('copy_client_message');
    } else if (el.closest('.fchips')) {
      track('faq_filter', { topic: el.getAttribute('data-f') || '' });
    }
  }, true);

  // Try-it tools on the home page.
  var touched = false;
  ['pointerdown', 'keydown', 'touchstart'].forEach(function (t) {
    addEventListener(t, function () { touched = true; }, { once: true, passive: true });
  });

  var run = document.getElementById('run'), seg = document.getElementById('seg');
  if (run) run.addEventListener('click', function () { track('bench_run'); });
  if (seg) seg.addEventListener('change', function () { track('bench_run'); });

  var lastTool = 0;
  function tool() {
    var now = Date.now();
    if (now - lastTool < 20000) return;
    lastTool = now;
    track('deadline_tool');
  }
  ['arr', 'fd'].forEach(function (id) {
    var el = document.getElementById(id);
    if (el) el.addEventListener('input', tool);
  });
  document.querySelectorAll('.fdc button').forEach(function (b) { b.addEventListener('click', tool); });

  // Questions that visitors open.
  document.addEventListener('toggle', function (ev) {
    var d = ev.target;
    if (!touched || !d || d.tagName !== 'DETAILS' || !d.open || !d.closest('#faq')) return;
    var s = d.querySelector('summary');
    track('faq_open', { q: s ? s.textContent : '' });
  }, true);

  // Form: someone started typing.
  var form = document.getElementById('form'), started = false;
  if (form) form.addEventListener('focusin', function () {
    if (started) return;
    started = true;
    track('form_start');
  });

  // Sections seen (once each).
  if ('IntersectionObserver' in window) {
    var seen = {};
    var io = new IntersectionObserver(function (list) {
      list.forEach(function (e) {
        if (e.isIntersecting && !seen[e.target.id]) {
          seen[e.target.id] = 1;
          track('section_view', { id: e.target.id });
          io.unobserve(e.target);
        }
      });
    }, { threshold: 0.35 });
    ['bench', 'agents', 'guides', 'process', 'start', 'faq', 'contact'].forEach(function (id) {
      var el = document.getElementById(id);
      if (el) io.observe(el);
    });
  }

  // How far down the page.
  var marks = [25, 50, 75, 100], hit = {}, ticking = false;
  addEventListener('scroll', function () {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(function () {
      ticking = false;
      var h = document.documentElement.scrollHeight - innerHeight;
      if (h <= 0) return;
      var pct = Math.min(100, Math.round((scrollY / h) * 100));
      marks.forEach(function (m) {
        if (pct >= m - (m === 100 ? 2 : 0) && !hit[m]) { hit[m] = 1; track('scroll_depth', { pct: m }); }
      });
    });
  }, { passive: true });
})();
