;(function () {
  'use strict';
  if (window.__hcParcelsScript) return;
  window.__hcParcelsScript = true;

  var SHELF = /(?<![\d-])\d{1,2}-\d{1,2}-\d{3,6}(?![\d-])/;
  var LABELED = /取件码[:：]?\s*([A-Za-z0-9][A-Za-z0-9-]{2,15})/;

  function codeOf(text) {
    if (!text || typeof text !== 'string') return '';
    var m = text.match(LABELED);
    if (m) return m[1];
    m = text.match(SHELF);
    return m ? m[0] : '';
  }

  // ---- results gathered from API JSON (rendering-independent) ----
  var apiItems = {}; // code -> {code, title, detail}
  var nodeBudget = 0;
  var keyNames = {};
  var bigLen = 0;
  var bigHead = '';
  var pkgHead = '';
  var pkgBest = -1;
  var pkgZeroAt = 0;

  function summarise(obj, code) {
    var parts = [];
    var title = '';
    Object.keys(obj).forEach(function (k) {
      var v = obj[k];
      if (typeof v !== 'string') return;
      var t = v.replace(/\s+/g, ' ').trim();
      if (!t || t.length > 60) return;
      if (!title && (/驿站|自提|快递柜|丰巢|代收/.test(t) || /station|site/i.test(k))) title = t;
      if (t !== code && parts.length < 4 && t.indexOf(code) < 0) parts.push(t);
    });
    return { title: title, detail: parts.join(' · ').slice(0, 160) };
  }

  function walk(node, parent, depth) {
    if (nodeBudget-- <= 0 || depth > 7 || node == null) return;
    if (typeof node === 'string') {
      var code = codeOf(node);
      if (code && parent && typeof parent === 'object' && !apiItems[code]) {
        var s = summarise(parent, code);
        apiItems[code] = { code: code, title: s.title, detail: s.detail };
        dirty = true;
      }
      return;
    }
    if (Array.isArray(node)) {
      for (var i = 0; i < node.length; i++) walk(node[i], node, depth + 1);
      return;
    }
    if (typeof node === 'object') {
      var keys = Object.keys(node);
      for (var ki = 0; ki < keys.length; ki++) {
        if (Object.keys(keyNames).length < 40) keyNames[keys[ki]] = true;
      }
      for (var j = 0; j < keys.length; j++) walk(node[keys[j]], node, depth + 1);
    }
  }

  function scanText(text) {
    scanCount++;
    if (!text || text.length < 20 || text.length > 3000000) return;
    var head = text.slice(0, 200);
    if (head.indexOf('{') < 0 && head.indexOf('[') < 0) return;
    var data;
    try { data = JSON.parse(text); } catch (e) {
      // JSONP (MTOP): unwrap callback({...}) by slicing to the outer braces.
      var a = text.indexOf('{'), b = text.lastIndexOf('}');
      if (a < 0 || b <= a) return;
      try { data = JSON.parse(text.slice(a, b + 1)); } catch (e2) { return; }
    }
    if (data && typeof data === 'object' && typeof data.api === 'string'
        && /packages/i.test(data.api)) {
      // Sum the tab counts (tabKey/count pairs) of the packages payload.
      var total = 0, budget = 4000;
      (function countWalk(o, d) {
        if (!o || typeof o !== 'object' || d > 8 || budget-- <= 0) return;
        if (typeof o.tabKey === 'string' && typeof o.count === 'number') total += o.count;
        Object.keys(o).forEach(function (k) { countWalk(o[k], d + 1); });
      })(data, 0);
      if (total > 0) { pkgZeroAt = 0; } else if (!pkgZeroAt) { pkgZeroAt = Date.now(); }
      if (total >= pkgBest) {
        pkgBest = total;
        try {
          var str = JSON.stringify(data);
          var gi = str.indexOf('stationPkgGroup');
          pkgHead = str.slice(gi >= 0 ? gi : 0, (gi >= 0 ? gi : 0) + 700).replace(/\s+/g, ' ');
        } catch (e) {}
      }
    }
    if (text.length > bigLen) {
      bigLen = text.length;
      var bi = text.indexOf('{');
      bigHead = text.slice(bi, bi + 130).replace(/\s+/g, ' ');
    }
    nodeBudget = 20000;
    walk(data, null, 0);
  }

  var dirty = false;
  var scanCount = 0;
  var recentPaths = [];
  function notePath(u) {
    try {
      var path = new URL(String(u), location.href).pathname;
      if (recentPaths.indexOf(path) === -1) {
        recentPaths.push(path);
        if (recentPaths.length > 20) recentPaths.shift();
      }
    } catch (e) {}
  }
  try {
    var origOpen = XMLHttpRequest.prototype.open;
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function (method, url) {
      this.__hcUrl = String(url || '');
      return origOpen.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function () {
      var xhr = this;
      notePath(this.__hcUrl || '');
      xhr.addEventListener('load', function () {
        try {
          var t = xhr.responseType;
          if (t === '' || t === 'text') scanText(xhr.responseText);
          else if (t === 'json' && xhr.response) { nodeBudget = 20000; walk(xhr.response, null, 0); }
        } catch (e) {}
      });
      return origSend.apply(this, arguments);
    };
    if (typeof window.fetch === 'function') {
      var origFetch = window.fetch;
      window.fetch = function () {
        try { notePath(typeof arguments[0] === 'string' ? arguments[0] : (arguments[0] && arguments[0].url) || ''); } catch (e) {}
      return origFetch.apply(this, arguments).then(function (res) {
          try {
            res.clone().text().then(scanText).catch(function () {});
          } catch (e) {}
          return res;
        });
      };
    }
  } catch (e) {}

  // ---- DOM fallback (also detects login / empty states) ----
  function relevant() {
    if (/pinduoduo\.(net|com)$/.test(location.hostname) && location.pathname === '/mdkd/package') return true;
    var t = document.body ? (document.body.innerText || '') : '';
    return t.indexOf('待取件') >= 0 || t.indexOf('取件码') >= 0 || t.indexOf('待取包裹') >= 0;
  }

  function report(obj) {
    obj.debug = 'dom:' + (window.__hcDomSample || '-')
      + '\napi:' + Object.keys(apiItems).length
      + ' scan:' + scanCount
      + '\nkeys:' + Object.keys(keyNames).slice(0, 25).join(',')
      + (recentPaths.length ? '\n' + recentPaths.map(function (x) { return x.replace('/h5/', '').replace(/\/1\.0\/$/, ''); }).join(' | ') : '')
      + (pkgHead ? '\npkg:' + pkgHead : (bigHead ? '\nbig:' + bigHead : ''));
    window.__hcParcels = obj;
    try { if (window.top !== window) window.top.__hcParcels = obj; } catch (e) {}
    try {
      if (window.webkit && webkit.messageHandlers && webkit.messageHandlers.hcParcels) {
        webkit.messageHandlers.hcParcels.postMessage(JSON.stringify(obj));
      }
    } catch (e) {}
  }

  function domItems() {
    var found = {};
    var nodes = document.querySelectorAll('div,span,p,li,section,article');
    for (var i = 0; i < nodes.length; i++) {
      var t = (nodes[i].textContent || '').replace(/\s+/g, ' ').trim();
      if (!t || t.length > 300) continue;
      var code = codeOf(t);
      if (!code) continue;
      var prev = found[code];
      if (prev && prev.len <= t.length) continue;
      var stationM = t.match(/[^\s，,。：:]{2,24}(?:驿站|自提点|代收点|快递柜|丰巢)/);
      found[code] = { code: code, title: stationM ? stationM[0] : '', detail: t.slice(0, 160), len: t.length };
    }
    return found;
  }

  // MTOP-style data often arrives as JSONP <script> loads, invisible to the
  // XHR/fetch hooks. Watch for those scripts and re-fetch their payload.
  function watchScript(node) {
    if (!node || node.tagName !== 'SCRIPT') return;
    var src = node.src || '';
    if (!/pickup/i.test(src)) return;
    notePath(src);
    node.addEventListener('load', function () {
      try {
        origFetch(src, { credentials: 'include' })
          .then(function (r) { return r.text(); })
          .then(scanText)
          .catch(function () {});
      } catch (e) {}
    });
  }
  try {
    new MutationObserver(function (recs) {
      recs.forEach(function (r) {
        if (!r.addedNodes) return;
        r.addedNodes.forEach(function (n) {
          watchScript(n);
          if (n && n.querySelectorAll) n.querySelectorAll('script').forEach(watchScript);
        });
      });
    }).observe(document.documentElement || document, { childList: true, subtree: true });
  } catch (e) {}

  function tick() {
    try {
      if (!document.body || !relevant()) return;
      var bodyText = document.body.innerText || '';
      if (location.pathname.indexOf('login') >= 0 || bodyText.indexOf('您需要登录才能继续访问') >= 0
          || bodyText.indexOf('本机号码一键登录') >= 0) {
        report({ state: 'login', items: [] });
        return;
      }
      var dm = bodyText.match(/\d{1,2}\s*-\s*\d{1,2}\s*-\s*\d{2,6}/) || bodyText.match(/取件码[^\n]{0,30}/);
      window.__hcDomSample = dm ? dm[0] : '';
      var merged = {};
      Object.keys(apiItems).forEach(function (k) { merged[k] = apiItems[k]; });
      var dom = domItems();
      Object.keys(dom).forEach(function (k) { if (!merged[k]) merged[k] = dom[k]; });
      var items = Object.keys(merged).map(function (k) {
        return { code: merged[k].code, title: merged[k].title, detail: merged[k].detail };
      }).slice(0, 20);
      if (items.length) {
        report({ state: 'items', items: items });
      } else if (/暂无待取|暂无包裹|没有待取件|暂无[^。]{0,16}(快递|包裹)|待取件\s*0(?!\d)/.test(bodyText)
          || (pkgZeroAt && Date.now() - pkgZeroAt > 2500
              && !/待取件\s*[1-9]|待取\s*[1-9]\s*件/.test(bodyText))) {
        // The packages API says every group is empty (and the page shows no
        // pending badge): report the native empty state.
        report({ state: 'empty', items: [] });
      } else {
        report({ state: 'loading', items: [] });
      }
    } catch (e) {}
  }
  setInterval(tick, 1200);
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', tick);
  } else {
    tick();
  }
})();
