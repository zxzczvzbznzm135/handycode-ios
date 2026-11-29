;(function () {
  'use strict';
  if (window.__hcParcelsScript) return;
  window.__hcParcelsScript = true;

  var SHELF = /(?<![\d-])\d{1,2}-\d{1,2}-\d{3,6}(?![\d-])/;
  var LABELED = /取件码[:：]?\s*([A-Za-z0-9][A-Za-z0-9-]{2,15})/;

  function codeOf(text) {
    var m = text.match(LABELED);
    if (m) return m[1];
    m = text.match(SHELF);
    return m ? m[0] : '';
  }

  function relevant() {
    if (/pinduoduo\.(net|com)$/.test(location.hostname) && location.pathname === '/mdkd/package') return true;
    var t = document.body ? (document.body.innerText || '') : '';
    return t.indexOf('待取件') >= 0 || t.indexOf('取件码') >= 0 || t.indexOf('待取包裹') >= 0;
  }

  function report(obj) {
    window.__hcParcels = obj;
    try { if (window.top !== window) window.top.__hcParcels = obj; } catch (e) {}
    try {
      if (window.webkit && webkit.messageHandlers && webkit.messageHandlers.hcParcels) {
        webkit.messageHandlers.hcParcels.postMessage(JSON.stringify(obj));
      }
    } catch (e) {}
  }

  function tick() {
    try {
      if (!document.body || !relevant()) return;
      var bodyText = document.body.innerText || '';
      if (location.pathname.indexOf('login') >= 0 || bodyText.indexOf('您需要登录才能继续访问') >= 0
          || bodyText.indexOf('本机号码一键登录') >= 0) {
        report({ state: 'login', items: [] });
        return;
      }
      // Collect candidate blocks: shortest elements whose text contains a code.
      var found = {}; // code -> {code, title, detail, len}
      var nodes = document.querySelectorAll('div,span,p,li,section,article');
      for (var i = 0; i < nodes.length; i++) {
        var el = nodes[i];
        var t = (el.textContent || '').replace(/\s+/g, ' ').trim();
        if (!t || t.length > 300) continue;
        var code = codeOf(t);
        if (!code) continue;
        var prev = found[code];
        if (prev && prev.len <= t.length) continue;
        var stationM = t.match(/[^\s，,。：:]{2,24}(?:驿站|自提点|代收点|快递柜|丰巢)/);
        found[code] = { code: code, title: stationM ? stationM[0] : '', detail: t.slice(0, 160), len: t.length };
      }
      var items = Object.keys(found).map(function (k) {
        return { code: found[k].code, title: found[k].title, detail: found[k].detail };
      }).slice(0, 20);
      if (items.length) {
        report({ state: 'items', items: items });
      } else if (/暂无待取|暂无包裹|没有待取件|待取件\s*0(?!\d)/.test(bodyText)) {
        report({ state: 'empty', items: [] });
      } else {
        report({ state: 'loading', items: [] });
      }
    } catch (e) {}
  }
  setInterval(tick, 1200);
  tick();
})();
