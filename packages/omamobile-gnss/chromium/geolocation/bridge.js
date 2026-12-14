// SPDX-License-Identifier: MIT
// Omamobile location, bridge (the extension's isolated world). For each
// request from page.js it asks the browser's own location permission for the
// site (the usual prompt, the usual site setting), then streams the phone's
// fixes from the extension's worker, which reads them from the GNSS helper.
(() => {
  'use strict';
  const CHANNEL = 'omamobile-geolocation';
  const ports = new Map(); // id -> port
  const toPage = (msg) => window.postMessage({ channel: CHANNEL, ...msg }, '*');

  // The browser's geolocation here is the real one (page.js changes only the
  // page's world). Its permission prompt is the site's; its timeout counts
  // from the permission, so a 1 ms timeout answers TIMEOUT once allowed
  // (there is no position source behind it), and PERMISSION_DENIED if not.
  async function allowed() {
    try {
      const state = (await navigator.permissions.query({ name: 'geolocation' })).state;
      if (state === 'granted') return true;
      if (state === 'denied') return false;
    } catch (e) { /* ask below */ }
    return new Promise((resolve) => {
      navigator.geolocation.getCurrentPosition(
        () => resolve(true),
        (err) => resolve(err.code !== err.PERMISSION_DENIED),
        { timeout: 1, maximumAge: 0 });
    });
  }

  async function request(id, once) {
    if (ports.has(id)) return;
    ports.set(id, null);
    if (!(await allowed())) {
      ports.delete(id);
      toPage({ dir: 'error', id, code: 1, message: 'User denied Geolocation' });
      return;
    }
    if (!ports.has(id)) return; // cancelled while asking
    let port;
    try {
      port = chrome.runtime.connect({ name: 'geolocation' });
    } catch (e) {
      ports.delete(id);
      toPage({ dir: 'error', id, code: 2, message: 'Location helper unavailable' });
      return;
    }
    ports.set(id, port);
    port.onMessage.addListener((msg) => {
      if (msg.type === 'fix') toPage({ dir: 'fix', id, fix: msg });
      else if (msg.type === 'error') {
        ports.delete(id);
        toPage({ dir: 'error', id, code: msg.code || 2, message: msg.message });
      }
    });
    port.onDisconnect.addListener(() => {
      if (ports.get(id) === port) {
        ports.delete(id);
        toPage({ dir: 'error', id, code: 2, message: 'Location helper stopped' });
      }
    });
    port.postMessage({ mode: once ? 'once' : 'watch' });
  }

  function cancel(id) {
    const port = ports.get(id);
    ports.delete(id);
    if (port) try { port.disconnect(); } catch (e) { /* gone */ }
  }

  window.addEventListener('message', (event) => {
    const msg = event.data;
    if (event.source !== window || !msg || msg.channel !== CHANNEL) return;
    if (msg.dir === 'request') request(msg.id, !!msg.once);
    else if (msg.dir === 'cancel') cancel(msg.id);
  });
})();
