// SPDX-License-Identifier: MIT
// Omamobile location, worker: one GNSS helper (native messaging host
// org.omamobile.geolocation, from omamobile-gnss) per page request, its fixes
// passed to the page's bridge until either side goes away.
'use strict';

const HOST = 'org.omamobile.geolocation';

chrome.runtime.onConnect.addListener((port) => {
  if (port.name !== 'geolocation') return;
  let host = null;
  let open = true;
  const send = (msg) => { if (open) try { port.postMessage(msg); } catch (e) { open = false; } };

  port.onMessage.addListener((msg) => {
    if (host) return;
    try {
      host = chrome.runtime.connectNative(HOST);
    } catch (e) {
      send({ type: 'error', code: 2, message: String(e && e.message || e) });
      port.disconnect();
      return;
    }
    host.onMessage.addListener(send);
    host.onDisconnect.addListener(() => {
      const err = chrome.runtime.lastError;
      send({ type: 'error', code: 2, message: err ? err.message : 'Location helper exited' });
      host = null;
      if (open) try { port.disconnect(); } catch (e) { /* gone */ }
      open = false;
    });
    host.postMessage({ mode: msg && msg.mode === 'watch' ? 'watch' : 'once' });
  });

  port.onDisconnect.addListener(() => {
    open = false;
    if (host) try { host.disconnect(); } catch (e) { /* gone */ }
    host = null;
  });
});
