/* The waiting list on the home page, until Phosphor is out: an address, a code from an e-mail, done.
   What it says is in the data- attributes of #wait, which come from the content of the home page. So does the address
   of the server. The two fields have no name, so that no browser can ever put an e-mail address into a link. */
(function () {
  'use strict';
  var wait = document.getElementById('wait');
  if (!wait) return;

  var says = wait.dataset;
  var ask = document.getElementById('wait-ask'), email = document.getElementById('wait-email');
  var check = document.getElementById('wait-check'), code = document.getElementById('wait-code');
  var again = document.getElementById('wait-again'), other = document.getElementById('wait-other');
  var done = document.getElementById('wait-done');

  var address = '';   // where the code went
  var pause = 0;      // until when there is no new code
  var valid = 0;      // until when the code can be used
  var busy = false;
  var timer = 0;

  /* ---- A trip to the mail app and back ----------------------------------- */
  /* A phone may load the page again meanwhile. Where there is no storage, the visitor starts over. */

  var KEY = 'phosphor.waitlist';
  function keep() { try { sessionStorage.setItem(KEY, JSON.stringify({ address: address, pause: pause, valid: valid })); } catch (e) { /* not kept */ } }
  function forget() { try { sessionStorage.removeItem(KEY); } catch (e) { /* nothing was kept */ } }
  function kept() { try { return JSON.parse(sessionStorage.getItem(KEY)); } catch (e) { return null; } }

  // Clocks and not counters: a phone stops the page while the mail app is open.
  function tick() {
    var now = Date.now();
    clearTimeout(timer);
    again.disabled = pause > now;
    if (valid > now) timer = setTimeout(tick, (pause > now ? Math.min(pause, valid) : valid) - now + 50);
    else forget();
  }
  document.addEventListener('visibilitychange', tick);

  /* ---- The three steps --------------------------------------------------- */

  function show(step) {
    [ask, check, done].forEach(function (one) { one.hidden = one !== step; });
    document.getElementById('wait-to').textContent = address;
  }

  function say(form, text) { form.querySelector('.said').textContent = text; }

  function wrong(field, text) {
    field.setAttribute('aria-invalid', 'true');
    say(field.form, text);
    field.focus();
  }

  function fine(field) {
    field.removeAttribute('aria-invalid');
    say(field.form, '');
  }

  // The next full minute, as the visitor's own clock writes it.
  function clock(seconds) {
    return new Date(Math.ceil((Date.now() + seconds * 1000) / 60000) * 60000).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  }

  function refused(field, answer) {
    if (answer.error === 'wrong_code') return wrong(code, says.wrongCode);
    if (answer.error === 'bad_address') return field === email ? wrong(email, says.badAddress) : say(check, says.badAddress);
    if (answer.error !== 'too_many') return say(field.form, says.failed);
    say(field.form, answer.retryAfter > 0 && answer.retryAfter <= 3600 ? says.tooMany.replace('{time}', clock(answer.retryAfter)) : says.tooManyLong);
  }

  /* ---- The server -------------------------------------------------------- */

  /** One question at a time. No answer, a strange one and one that takes too long all count as an error. */
  function send(path, body, field, then) {
    var stop = new AbortController(), late = setTimeout(function () { stop.abort(); }, 20000);
    var buttons = wait.querySelectorAll('button');
    function work(on) {
      busy = on;
      // Not "disabled": that would take the focus away from the button.
      buttons.forEach(function (button) { button.setAttribute('aria-disabled', on); });
    }
    fine(field);
    work(true);
    fetch(says.to + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body), credentials: 'omit', signal: stop.signal })
      .then(function (response) {
        return response.json().then(function (answer) { return { ok: response.ok && answer.ok, error: answer.error, retryAfter: answer.retryAfter, resendAfter: answer.resendAfter, expiresIn: answer.expiresIn }; });
      })
      .catch(function () { return {}; })
      .then(function (answer) {
        clearTimeout(late);
        work(false);
        if (answer.ok) then(answer);
        else refused(field, answer);
      });
  }

  function sendCode(to, field, then) {
    send('', { email: to, topic: document.getElementById('wait-topic').value }, field, function (answer) {
      address = to;
      pause = Date.now() + answer.resendAfter * 1000;
      valid = Date.now() + answer.expiresIn * 1000;
      keep();
      code.value = '';
      then();
      code.focus();
      tick();
    });
  }

  ask.addEventListener('submit', function (e) {
    e.preventDefault();
    if (busy) return;
    var to = email.value.trim();
    if (!to) return wrong(email, says.noAddress);
    if (to.indexOf('@') < 1) return wrong(email, says.badAddress);
    // Back from "Use another address" with the same one: its code is on the way already.
    if (to === address && pause > Date.now()) { keep(); show(check); code.focus(); return; }
    sendCode(to, email, function () { fine(code); show(check); });
  });

  again.addEventListener('click', function () {
    if (!busy) sendCode(address, code, function () { say(check, says.newCode); });
  });

  check.addEventListener('submit', function (e) {
    e.preventDefault();
    if (busy) return;
    if (!code.value.trim()) return wrong(code, says.noCode);
    send('/verify', { email: address, code: code.value.replace(/[\s-]/g, '') }, code, function () {
      address = email.value = code.value = '';
      pause = valid = 0;
      tick();
      show(done);
      done.querySelector('h3').focus();
    });
  });

  other.addEventListener('click', function () {
    if (busy) return;
    forget();
    fine(email);
    email.value = address;
    show(ask);
    email.select();
    email.focus();
  });

  [email, code].forEach(function (field) { field.addEventListener('input', function () { fine(field); }); });

  var old = kept();
  if (old && old.valid > Date.now()) {
    address = old.address;
    pause = old.pause;
    valid = old.valid;
    show(check);
  }
  tick();
})();
