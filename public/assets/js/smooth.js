/* Gaasify smooth scrolling.
 * Mouse-wheel scrolling and in-page links glide (Lenis, self-hosted in vendor/lenis-1.3.30.min.js).
 * Touch screens keep their own native scrolling. Reduced-motion users keep plain browser scrolling.
 * To switch it off for everyone, set smoothScroll:false in config.js. */
(function () {
  'use strict';
  var cfg = window.GAASIFY_CONFIG || {};
  var calm = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (calm || cfg.smoothScroll === false || typeof window.Lenis !== 'function') return;

  var lenis;
  try {
    lenis = new window.Lenis({
      autoRaf: true,            // runs its own animation loop
      lerp: 0.1,                // how quickly the page catches up with the wheel
      smoothWheel: true,
      syncTouch: false,         // phones and tablets keep native touch scrolling
      allowNestedScroll: true,  // scrollable boxes (wide tables, text areas) scroll normally
      anchors: false            // in-page links are handled below so the address bar and focus behave like normal links
    });
  } catch (e) { return; }

  function distanceTime(px) { return Math.min(1.7, Math.max(0.75, 0.55 + px / 3200)); }

  document.addEventListener('click', function (e) {
    if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    var a = e.target.closest && e.target.closest('a[href]');
    if (!a || (a.target && a.target !== '_self') || a.hasAttribute('download')) return;
    var u;
    try { u = new URL(a.href, location.href); } catch (err) { return; }
    if (u.origin !== location.origin || u.pathname !== location.pathname || !u.hash || u.hash === '#') return;
    var id = decodeURIComponent(u.hash.slice(1));
    var target = document.getElementById(id);
    if (!target && id !== 'top') return;
    e.preventDefault();
    var from = window.scrollY;
    var ease = function (t) { return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; };
    // Content above the target can change height while we glide (images, fonts, animations),
    // so after landing we check once more and nudge into the exact spot.
    function land(tries) {
      if (!target) return;
      var pad = parseFloat(getComputedStyle(document.documentElement).scrollPaddingTop) || 0;
      var off = target.getBoundingClientRect().top - pad;
      if (Math.abs(off) > 2 && tries > 0) {
        lenis.scrollTo(window.scrollY + off, { duration: 0.45, onComplete: function () { land(tries - 1); } });
        return;
      }
      if (!target.hasAttribute('tabindex')) target.setAttribute('tabindex', '-1');
      try { target.focus({ preventScroll: true }); } catch (err) { /* ignore */ }
    }
    lenis.scrollTo(target || 0, {
      duration: distanceTime(Math.abs(target ? target.getBoundingClientRect().top : from)),
      easing: ease,
      onComplete: function () { land(2); }
    });
    if (history.pushState && location.hash !== u.hash) history.pushState(null, '', u.hash);
  });

  // Back/forward between in-page hashes: let the browser do it, Lenis follows the native jump.
  window.GAASIFY_SMOOTH = lenis;
})();
