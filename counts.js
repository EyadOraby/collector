"use strict";
(() => {
  // analytics/client.ts
  var silent = (on = !1) => ({ on, page() {
  }, click() {
  }, error() {
  } });
  function mayCount({ navigator, doNotTrack }) {
    let { globalPrivacyControl } = navigator;
    return !(navigator.webdriver || globalPrivacyControl || navigator.doNotTrack === "1" || doNotTrack === "1");
  }
  function cameFrom(win) {
    let arrival = win.performance.getEntriesByType("navigation")[0];
    if (arrival && arrival.type !== "navigate") return;
    let own = new URLSearchParams(win.location.search).get("utm_source")?.toLowerCase();
    if (own && /^[a-z0-9-]{1,30}$/.test(own)) return `utm/${own}`;
    if (!win.document.referrer) return "direct";
    let host = "";
    try {
      host = new URL(win.document.referrer).hostname.toLowerCase();
    } catch {
    }
    if (host !== win.location.hostname)
      return /^(?=.{4,76}$)(?:[a-z0-9_-]{1,63}\.)+[a-z][a-z0-9-]{1,30}$/.test(host) ? host : "direct";
  }
  function errorKey(name, message, file, line, column) {
    let text = message.replace(/(["'`“‘«]).*?["'`”’»]/g, "").replace(/\S*:\/\/\S*/g, "").replace(/\d+/g, ""), sum = 2166136261;
    for (let i = 0; i < text.length; i++) sum = Math.imul(sum ^ text.charCodeAt(i), 16777619) >>> 0;
    let plain = (s) => s.toLowerCase().replace(/[^a-z0-9_.-]+/g, "-"), place = `${plain(file.split(/[?#]/)[0].split("/").at(-1) || "page").slice(-24)}-${line || 0}-${column || 0}`;
    return `${plain(name || "error").slice(0, 24)}-${sum.toString(16).padStart(8, "0").slice(0, 6)}/${place}`;
  }
  function places(stack) {
    return [...stack.matchAll(/([^\s()@]+?):(?:wasm-function\[(\d+)\]:0x([0-9a-f]+)|(\d+):(\d+))/g)].map(
      ([, file, func, offset, line, column]) => func ? [file, Number(func), parseInt(offset, 16)] : [file, Number(line), Number(column)]
    );
  }
  function startCounting({ site: site2, url: url2 }, win = window) {
    if (!site2 || !url2 || !mayCount(win)) return silent(!!(site2 && url2));
    function send(m, k, f) {
      try {
        win.fetch(url2, {
          method: "POST",
          body: JSON.stringify({ s: site2, m, k: k.toLowerCase().slice(0, 80), f }),
          mode: "no-cors",
          credentials: "omit",
          keepalive: !0,
          // Says which site this is and nothing about the page, also where the site itself sends no referrer.
          referrerPolicy: "strict-origin"
        }).catch(() => {
        });
      } catch {
      }
    }
    let seen = /* @__PURE__ */ new Set();
    function error(name, message, [file, line, column] = ["", 0, 0]) {
      if (/^[a-z-]*extension:/.test(file) || seen.size >= 5) return;
      let key = errorKey(name, message, file, line, column);
      seen.has(key) || (seen.add(key), send("error", key));
    }
    let about = (problem) => problem ?? {};
    win.addEventListener("error", (e) => {
      let { name, stack } = about(e.error);
      error(String(name ?? "error"), String(e.message), e.filename ? [e.filename, e.lineno, e.colno] : places(String(stack))[0]);
    }), win.addEventListener("unhandledrejection", (e) => {
      let { name, message, stack } = about(e.reason);
      error(String(name ?? "error"), String(message ?? e.reason), places(String(stack))[0]);
    });
    let first = cameFrom(win), last = "";
    return {
      on: !0,
      page(path, again) {
        path === last && !again || (last = path, send("page", path, first), first = void 0);
      },
      click: (key) => send("click", key),
      // The nearest place is where the framework throws; the one behind it is the site's own code.
      error(name, message, stack) {
        let [nearest, behind] = places(stack);
        error(name, message, behind ?? nearest);
      }
    };
  }

  // analytics/script.ts
  var { site, url, at, page } = document.currentScript?.dataset ?? {};
  if (site && url && at && location.href.startsWith(at)) {
    let counts = startCounting({ site, url }), push = ([what, ...about]) => counts[what](...about);
    page && counts.page(page);
    let here = window, waiting = Array.isArray(here.siteCounts) ? here.siteCounts : [];
    here.siteCounts = { push }, waiting.forEach(push);
  }
})();
