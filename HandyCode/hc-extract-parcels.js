;(function () {
  'use strict';
  if (window.__hcParcelsScript) return;
  var host = location.hostname, path = location.pathname;
  var isTaobao = host === 'pages-fast.m.taobao.com' && path.indexOf('m-end-school-tab') >= 0;
  var isPdd = /pinduoduo\.(net|com)$/.test(host) && path === '/mdkd/package';
  if (!isTaobao && !isPdd) return;
  window.__hcParcelsScript = true;

  var SHELF = /(?<![\d-])\d{1,2}-\d{1,2}-\d{3,6}(?![\d-])/;
  var LABELED = /取件码[:：]?\s*([A-Za-z0-9][A-Za-z0-9-]{2,15})/;

  function codeOf(text) {
    var m = text.match(LABELED);
    if (m) return m[1];
    m = text.match(SHELF);
    return m ? m[0] : '';
  }

  function tick() {
    try {
      var bodyText = document.body ? (document.body.innerText || '') : '';
      if (path.indexOf('login') >= 0 || bodyText.indexOf('您需要登录才能继续访问') >= 0
          || bodyText.indexOf('本机号码一键登录') >= 0) {
        window.__hcParcels = { state: 'login', items: [] };
        return;
      }
      var items = [], seen = {};
      var nodes = document.querySelectorAll('div,span,p,li,section');
      for (var i = 0; i < nodes.length && items.length < 20; i++) {
        var el = nodes[i];
        var own = el.textContent || '';
        if (own.length > 42) continue;
        var code = codeOf(own);
        if (!code || seen[code]) continue;
        // Only leaf-ish elements: no child element may contain the same code.
        var nested = false;
        for (var j = 0; j < el.children.length; j++) {
          if ((el.children[j].textContent || '').indexOf(code) >= 0) { nested = true; break; }
        }
        if (nested) continue;
        seen[code] = true;
        var block = el, detail = '';
        for (var up = 0; up < 6 && block; up++) {
          block = block.parentElement;
          if (!block) break;
          var t = (block.innerText || '').replace(/\s+/g, ' ').trim();
          if (t.length >= 40) { detail = t.slice(0, 160); break; }
        }
        var stationM = detail.match(/[^\s，,。：:]{2,24}(?:驿站|自提点|代收点|快递柜|丰巢)/);
        items.push({ code: code, title: stationM ? stationM[0] : '', detail: detail });
      }
      if (items.length) {
        window.__hcParcels = { state: 'items', items: items };
      } else if (/暂无待取|暂无包裹|没有待取件|待取件\s*0(?!\d)/.test(bodyText)) {
        window.__hcParcels = { state: 'empty', items: [] };
      } else {
        window.__hcParcels = { state: 'loading', items: [] };
      }
    } catch (e) {}
  }
  setInterval(tick, 1200);
  tick();
})();
