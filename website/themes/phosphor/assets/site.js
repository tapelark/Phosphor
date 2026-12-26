/* The light on the home page, and "Send a friend an ad". The page is lit and complete without this file.
   What it says is in the data- attributes of #hint and #make-form, which come from the content of the home page. */
(function () {
  'use strict';
  var hero = document.querySelector('.hero');
  if (!hero) return;

  var grab = document.getElementById('grab');
  var hit = grab.querySelector('.hit');
  var stem = hero.querySelector('.lit .perch');
  var range = document.getElementById('light');
  var hint = document.getElementById('hint');
  var hintText = hint.textContent;
  var calm = matchMedia('(prefers-reduced-motion: reduce)');
  var friend = '';

  /* ---- The light: 0 is on, 1 is off ------------------------------------- */

  var p = 0;          // what is on screen now
  var goal = 0;       // where it is going, and what assistive technology is told
  var speed = 0;      // change of p per second
  var lag = 0;        // how far the antennae trail behind
  var drag = null;
  var touched = false;
  var frame = 0;
  var last = 0;

  // Antennae, from the brand drawing: foot x, bend x, tip x, tip y.
  var stalks = [].map.call(grab.querySelectorAll('.ant path'), function (path, i) {
    return { path: path, ball: path.nextElementSibling, at: [[-28, -27, -52, -136], [30, 33, 64, -130]][i] };
  });

  function draw() {
    hero.style.setProperty('--p', p.toFixed(4));
    var droop = 0.3 * Math.min(1, Math.max(0, p)) + lag;
    stalks.forEach(function (s) {
      var x = (s.at[2] * (1 + droop * 0.6)).toFixed(1), y = (s.at[3] + droop * 70).toFixed(1);
      s.path.setAttribute('d', 'M' + s.at[0] + ' -80Q' + s.at[1] + ' -118 ' + x + ' ' + y);
      s.ball.setAttribute('cx', x);
      s.ball.setAttribute('cy', y);
    });
  }

  function step(now) {
    var dt = Math.min(0.04, Math.max(0.001, (now - last) / 1000));
    var before = p;
    last = now;
    if (drag) {
      p = drag.p;
      speed += ((p - before) / dt - speed) * 0.35;
    } else {
      // A spring with the app's own numbers: lively on the way up, settled on the way down.
      var w = 2 * Math.PI / (goal > 0.5 ? 0.42 : 0.55), damp = 2 * (goal > 0.5 ? 0.9 : 0.72) * w;
      for (var i = 0; i < 4; i++) {
        speed += (w * w * (goal - p) - damp * speed) * dt / 4;
        p += speed * dt / 4;
      }
    }
    var trail = Math.min(0.3, Math.max(-0.2, -speed * 0.07));
    lag += (trail - lag) * Math.min(1, dt * 16);
    var still = !drag && Math.abs(goal - p) < 0.0005 && Math.abs(speed) < 0.005 && Math.abs(lag) < 0.004;
    if (still) { p = goal; speed = lag = 0; }
    draw();
    frame = still ? 0 : requestAnimationFrame(step);
  }

  function run() {
    if (calm.matches) { p = drag ? drag.p : goal; speed = lag = 0; draw(); return; }
    if (!frame) { last = performance.now(); frame = requestAnimationFrame(step); }
  }

  function tell() {
    range.value = Math.round((1 - goal) * 100);
    range.setAttribute('aria-valuetext', goal < 0.15 ? 'Light on, ads off' : goal > 0.85 ? 'Light off, ads on' : 'Light dimmed');
    hero.classList.toggle('asleep', goal > 0.85);
    hero.classList.toggle('between', goal >= 0.15 && goal <= 0.85);
    if (friend) greet();
  }

  function go(to) {
    goal = Math.min(1, Math.max(0, to));
    tell();
    run();
  }

  function touch() {
    touched = true;
    if (!friend) hero.classList.add('dragged');
  }

  /* ---- Mouse, pen and finger -------------------------------------------- */

  // Past either end the firefly gives a little, then holds.
  function give(v) { return v < 0 ? Math.max(-0.05, v * 0.2) : v > 1 ? Math.min(1.04, 1 + (v - 1) * 0.2) : v; }

  // What a finger may move. At either end, outwards scrolls the page. So does down from the top once the page has been
  // scrolled: that finger is on its way back up.
  function mine(dy) {
    return !drag.finger || (dy < 0 ? drag.from > 0.02 : drag.from < 0.02 ? scrollY < 80 : drag.from < 0.98);
  }

  hit.addEventListener('pointerdown', function (e) {
    if (e.button || drag) return;
    drag = { id: e.pointerId, y: e.clientY, from: p, p: p, at: performance.now(), trail: [], moving: false, finger: e.pointerType === 'touch',
      travel: stem.offsetHeight - 2.24 * grab.offsetWidth / 3.2 };
    hit.setPointerCapture(e.pointerId);
    speed = 0;
  });

  hit.addEventListener('pointermove', function (e) {
    if (!drag || e.pointerId !== drag.id) return;
    var dy = e.clientY - drag.y;
    if (!drag.moving) {
      if (Math.abs(dy) < 3 || !mine(dy)) return;
      drag.moving = true;
      document.documentElement.classList.add('held');
      touch();
    }
    drag.p = give(drag.from + dy / drag.travel);
    drag.trail = drag.trail.filter(function (t) { return e.timeStamp - t.at < 80; }).concat({ at: e.timeStamp, p: drag.p });
    goal = Math.min(1, Math.max(0, drag.p));
    tell();
    run();
  });

  // Without this the browser takes a vertical finger for a scroll and ends the drag. It decides on the very first move,
  // so that one has to be claimed too, even if it is shorter than the 3 pixels that tell a slide from a tap.
  hit.addEventListener('touchmove', function (e) {
    if (drag && e.cancelable && (drag.moving || (e.touches.length === 1 && mine(e.touches[0].clientY - drag.y)))) e.preventDefault();
  }, { passive: false });

  // Speed at the moment of letting go, from the pointer's own times: a quick flick is over before many frames are drawn.
  function thrown(trail, now) {
    var a = trail[0], b = trail[trail.length - 1];
    return b && b.at > a.at && now - b.at < 60 ? (b.p - a.p) / (b.at - a.at) * 1000 : 0;
  }

  function release(e) {
    if (!drag || e.pointerId !== drag.id) return;
    var d = drag;
    drag = null;
    document.documentElement.classList.remove('held');
    if (d.moving) {
      p = d.p;
      speed = thrown(d.trail, e.timeStamp);
      var aim = p + speed * 0.16;
      // Near an end, or thrown at one, it goes there. Anywhere else it stays, so people can take their picture.
      if (aim < 0.15 || aim > 0.82) go(aim < 0.5 ? 0 : 1);
      else { speed = 0; go(p); }
    } else if (e.type === 'pointerup' && performance.now() - d.at < 500) {
      // A tap does the same as a slide, for people who can't drag.
      touch();
      go(goal > 0.5 ? 0 : 1);
    } else run();
  }
  hit.addEventListener('pointerup', release);
  hit.addEventListener('pointercancel', release);

  /* ---- Keyboard and screen readers: a real slider ------------------------ */

  range.addEventListener('input', function () { touch(); go(1 - range.value / 100); });
  // A link in the dark can't be seen, so reaching one switches the light on.
  document.getElementById('lit').addEventListener('focusin', function () { if (goal > 0.1) go(0); });

  /* ---- Small signs of life ----------------------------------------------- */

  function idle() { return !calm.matches && !drag && !document.hidden && scrollY < hero.offsetHeight * 0.6; }

  setTimeout(function () {
    if (touched || friend || goal || !idle() || document.activeElement === range) return;
    go(0.08);
    setTimeout(function () { if (!touched && !drag && goal === 0.08) go(0); }, 420);
  }, 3000);

  (function blink() {
    setTimeout(function () {
      if (goal < 0.1 && idle()) {
        grab.classList.add('blink');
        setTimeout(function () { grab.classList.remove('blink'); }, 160);
      }
      blink();
    }, 6000 + Math.random() * 5000);
  })();

  /* ---- Send a friend an ad: phosphor.online/#ad=Mondays ------------------- */
  /* The part after # stays in the browser: it is not in the request, and the page counter does not read it. */

  var MOST = 24;
  // Words nobody should get from us, in Base64 so that nobody has to read them here either.
  // To change a list: atob(it), edit, btoa(the result). The first is matched anywhere, the second only as a whole word.
  var ANYWHERE = atob('bmlnZ2VyIG5pZ2dhIG5pZ2xldCBmYWdnb3Qgd2V0YmFjayBiZWFuZXIgdG93ZWxoZWFkIHJhZ2hlYWQgcG9yY2htb25rZXkganVuZ2xlYnVubnkgemlwcGVyaGVhZCBraWtlcyB0cmFubnkgc2hlbWFsZSByZXRhcmRlZCBtb25nb2xvaWQgd2hpdGVwb3dlciBoZWlsaGl0bGVyIGhpdGxlciBraWxseW91cnNlbGYgZ2FzY2hhbWJlciBjaGlsZHBvcm4=').split(' ').map(function (w) { return new RegExp(w.split('').join('+')); });
  var WHOLE = atob('ZmFnIGtpa2Ugc3BpYyBjaGluayBnb29rIGNvb24gcGFraSBkeWtlIHRhcmQgcmV0YXJkIG5lZ3JvIG5hemkga3lzIHJhcGUgcmFwaXN0IHBlZG8gcGFlZG8gaGVpbCBra2sgd29wIGphcCBhYm8gY3VudA==').split(' ');

  // Capitals that look the same in Cyrillic and Greek, and digits that stand in for letters.
  var TWINS = 'авекмнорстухіѕјияαβεζηικμνορτυχıøłđ013456789!', THEIRS = 'abekmhopctyxisjnrabezhikmnoptyxioldoieasgtbgi';

  function plain(text) {
    return text.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase()
      .replace(/[^\sa-z!]|!(?=[a-z])/gu, function (c) { return THEIRS[TWINS.indexOf(c)] || c; });
  }

  function unkind(text) {
    var low = plain(text);
    var joined = low.replace(/[^a-z]/g, '');
    return ANYWHERE.some(function (w) { return w.test(joined); }) ||
      low.split(/[^a-z]+/).concat(joined).some(function (w) { return WHOLE.indexOf(w) > -1 || WHOLE.indexOf(w.replace(/s$/, '')) > -1; });
  }

  // Letters, digits, spaces and . , ! ? ' & - only. Accents stay, but not piles of them.
  function clean(text) {
    var kept = text.normalize('NFC').replace(/’/g, "'").replace(/[^\p{L}\p{M}\p{N} .,!?'&-]/gu, '').replace(/(\p{M}{2})\p{M}+/gu, '$1').replace(/\s+/g, ' ').trim();
    kept = Array.from(kept).slice(0, MOST).join('').trim();
    return /[\p{L}\p{N}]/u.test(kept) ? (unkind(kept) ? 'Nothing' : kept) : '';
  }

  function fit(big) {
    var style = getComputedStyle(big.parentNode);
    big.style.cssText = '';
    var room = big.parentNode.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
    big.style.cssText = 'white-space:nowrap;max-width:none;width:max-content';
    var size = parseFloat(getComputedStyle(big).fontSize) * Math.min(1, (room - 2) / big.offsetWidth);
    // Very long words wrap instead of getting tiny.
    big.style.cssText = 'font-size:' + Math.max(size, 34) + 'px';
  }

  function fill(ad, name) {
    var loud = name.toUpperCase(), bare = loud.replace(/[.,!?]+$/, '');
    var b = ad.querySelectorAll('b');
    b[0].textContent = loud;
    // On a phone a long word on both lines would push "Made by a visitor" under the firefly.
    b[1].textContent = bare.length > 14 ? 'NOW WITH MORE OF IT.' : ['NOW WITH MORE ' + bare, bare + '. AGAIN.', 'YOU LOOKED AT ' + bare + ' ONCE'][name.length % 3];
    fit(b[0]);
  }

  /* The friend's side */
  var ad = document.getElementById('friendad');
  var back = document.createElement('a');
  back.className = 'back';
  back.href = '#make';
  back.textContent = hint.dataset.back;

  function greet() {
    var text = goal < 0.15 ? hint.dataset.after.split('{word}').join(friend) : goal > 0.85 ? hint.dataset.hello : '';
    if (!text || hint.dataset.says === text) return;
    hint.dataset.says = text;
    hint.textContent = text;
    if (goal < 0.15) hint.append(document.createElement('br'), back);
  }

  function open() {
    var found = /^#ad=(.+)$/.exec(location.hash), name = '';
    if (found) try { name = clean(decodeURIComponent(found[1])); } catch (e) { /* a broken link is just the home page */ }
    document.documentElement.classList.remove('dark-start');
    if (!name) return false;
    friend = name;
    ad.hidden = false;
    fill(ad, friend);
    hint.setAttribute('role', 'status');
    hero.classList.remove('dragged');
    hero.classList.add('friendly');
    p = goal = 1;
    tell();
    draw();
    return true;
  }
  open();
  addEventListener('hashchange', function () { if (open()) scrollTo(0, 0); });

  /* The sender's side */
  var form = document.getElementById('make-form');
  var word = document.getElementById('word');
  var demo = document.getElementById('demo');
  var said = document.getElementById('made');
  var button = form.querySelector('button');
  // A phone has a share sheet people know. On a computer the copied link is quicker.
  var sheet = !!navigator.share && matchMedia('(pointer: coarse)').matches;
  if (sheet) button.textContent = form.dataset.share;

  function preview() { fill(demo, clean(word.value) || 'Nothing'); }
  word.addEventListener('input', preview);

  form.addEventListener('submit', function (e) {
    e.preventDefault();
    var name = clean(word.value);
    if (!name) { said.textContent = form.dataset.empty; word.focus(); return; }
    // Some apps drop a full stop or an exclamation mark from the end of a link, so those are written as codes.
    var code = encodeURIComponent(name).replace(/[!'.]/g, function (c) { return '%' + c.charCodeAt(0).toString(16).toUpperCase(); });
    var link = location.origin + location.pathname.replace(/index\.html$/, '') + '#ad=' + code;
    function copy() {
      var show = function () { said.textContent = link; };
      if (!navigator.clipboard) return show();
      navigator.clipboard.writeText(link).then(function () { said.textContent = form.dataset.copied; }, show);
    }
    if (sheet) navigator.share({ url: link }).catch(function (err) { if (err.name !== 'AbortError') copy(); });
    else copy();
  });

  var wide = innerWidth;
  function refit() { preview(); if (friend) fill(ad, friend); }
  addEventListener('resize', function () { if (innerWidth !== wide) { wide = innerWidth; refit(); } });
  if (document.fonts) document.fonts.ready.then(refit);

  hero.classList.add('ready');
})();
