// SPDX-License-Identifier: MIT
// Omamobile location, page side (the page's own world). Chromium on Linux
// asks only Google's web service for positions, so navigator.geolocation
// gets nothing on the phone. This replaces its three methods; bridge.js asks
// the browser's own location permission for the site first and passes the
// phone's GNSS fixes in.
(() => {
  'use strict';
  const geo = navigator.geolocation;
  if (!geo || geo.__omamobile) return;
  const CHANNEL = 'omamobile-geolocation';
  const requests = new Map(); // id -> { success, error, once, timer, got }
  let last = null;            // the newest position, for maximumAge
  let seq = 0;

  const proto = (name) => (typeof window[name] === 'function' ? window[name].prototype : Object.prototype);

  function position(fix) {
    const coords = Object.create(proto('GeolocationCoordinates'), {
      latitude: { value: fix.lat, enumerable: true },
      longitude: { value: fix.lon, enumerable: true },
      altitude: { value: fix.alt ?? null, enumerable: true },
      accuracy: { value: fix.acc, enumerable: true },
      altitudeAccuracy: { value: null, enumerable: true },
      heading: { value: fix.heading ?? null, enumerable: true },
      speed: { value: fix.speed ?? null, enumerable: true },
    });
    Object.defineProperty(coords, 'toJSON', {
      value() {
        const { latitude, longitude, altitude, accuracy, altitudeAccuracy, heading, speed } = this;
        return { latitude, longitude, altitude, accuracy, altitudeAccuracy, heading, speed };
      },
    });
    const pos = Object.create(proto('GeolocationPosition'), {
      coords: { value: coords, enumerable: true },
      timestamp: { value: fix.ts, enumerable: true },
    });
    Object.defineProperty(pos, 'toJSON', {
      value() { return { coords: coords.toJSON(), timestamp: this.timestamp }; },
    });
    return pos;
  }

  function positionError(code, message) {
    return Object.create(proto('GeolocationPositionError'), {
      code: { value: code, enumerable: true },
      message: { value: message || '', enumerable: true },
      PERMISSION_DENIED: { value: 1 },
      POSITION_UNAVAILABLE: { value: 2 },
      TIMEOUT: { value: 3 },
    });
  }

  const post = (msg) => window.postMessage({ channel: CHANNEL, ...msg }, '*');
  const call = (fn, arg) => { if (typeof fn === 'function') try { fn(arg); } catch (e) { setTimeout(() => { throw e; }); } };

  function finish(id) {
    const r = requests.get(id);
    if (!r) return;
    clearTimeout(r.timer);
    requests.delete(id);
    post({ dir: 'cancel', id });
  }

  function armTimeout(id, options) {
    const r = requests.get(id);
    const t = Number(options && options.timeout);
    if (!r || !Number.isFinite(t) || t < 0) return;
    clearTimeout(r.timer);
    r.timer = setTimeout(() => {
      if (!requests.has(id)) return;
      if (r.once) finish(id);
      call(r.error, positionError(3, 'Timeout expired'));
    }, t);
  }

  function start(success, error, options, once) {
    if (typeof success !== 'function') throw new TypeError('success callback is not a function');
    const id = ++seq;
    const age = Number(options && options.maximumAge) || 0;
    if (once && last && age > 0 && Date.now() - last.ts <= age) {
      const fix = last;
      setTimeout(() => call(success, position(fix)));
      return id;
    }
    requests.set(id, { success, error, once, timer: 0 });
    armTimeout(id, options);
    post({ dir: 'request', id, once });
    return id;
  }

  window.addEventListener('message', (event) => {
    const msg = event.data;
    if (event.source !== window || !msg || msg.channel !== CHANNEL) return;
    const r = requests.get(msg.id);
    if (!r) return;
    if (msg.dir === 'fix' && msg.fix) {
      last = msg.fix;
      clearTimeout(r.timer);
      if (r.once) finish(msg.id);
      call(r.success, position(msg.fix));
    } else if (msg.dir === 'error') {
      finish(msg.id);
      call(r.error, positionError(msg.code || 2, msg.message));
    }
  });

  const methods = {
    getCurrentPosition(success, error, options) { start(success, error, options, true); },
    watchPosition(success, error, options) { return start(success, error, options, false); },
    clearWatch(id) { finish(id); },
  };
  for (const [name, fn] of Object.entries(methods)) {
    Object.defineProperty(fn, 'name', { value: name });
    Object.defineProperty(fn, 'toString', { value: () => `function ${name}() { [native code] }` });
    Object.defineProperty(Geolocation.prototype, name, { value: fn, writable: true, configurable: true });
  }
  Object.defineProperty(geo, '__omamobile', { value: true });
})();
