;(function () {
  'use strict';
  if (window.__hcExtractTaobao) return;
  window.__hcExtractTaobao = true;
  var lastSig = '';
  function pickBarcode() {
    var el = document.querySelector('#auth-code-id');
    if (el) return el;
    var best = null, bestArea = 0;
    var nodes = document.querySelectorAll('img, canvas, svg');
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i];
      var w = n.naturalWidth || n.width || n.clientWidth || 0;
      var h = n.naturalHeight || n.height || n.clientHeight || 0;
      if (w < 120 || h < 30) continue;
      if (w / h < 1.6) continue;
      var area = w * h;
      if (area > bestArea) { bestArea = area; best = n; }
    }
    return best;
  }
  function capture(el, done) {
    try {
      if (el.tagName === 'CANVAS') {
        done(el.toDataURL('image/png').replace(/^data:image\/png;base64,/, ''), '');
        return;
      }
      if (el.tagName === 'SVG') {
        var xml = new XMLSerializer().serializeToString(el);
        var img = new Image();
        img.onload = function () {
          try {
            var c = document.createElement('canvas');
            c.width = img.width || 600; c.height = img.height || 200;
            c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
            done(c.toDataURL('image/png').replace(/^data:image\/png;base64,/, ''), '');
          } catch (e) { done('', ''); }
        };
        img.onerror = function () { done('', ''); };
        img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(xml);
        return;
      }
      var src = el.currentSrc || el.src || '';
      if (src.indexOf('data:image') === 0) {
        done(src.slice(src.indexOf(',') + 1), '');
        return;
      }
      var w = el.naturalWidth, h = el.naturalHeight;
      if (w && h) {
        try {
          var c2 = document.createElement('canvas');
          c2.width = w; c2.height = h;
          c2.getContext('2d').drawImage(el, 0, 0);
          done(c2.toDataURL('image/png').replace(/^data:image\/png;base64,/, ''), '');
          return;
        } catch (e) {}
      }
      done('', src);
    } catch (e) { done('', ''); }
  }
  function tick() {
    try {
      if (location.pathname.indexOf('identity-code') < 0) { window.__hcCode = null; return; }
      var el = pickBarcode();
      var text = document.body ? (document.body.innerText || '') : '';
      var codeM = text.match(/XNST\d{6,}/) || text.match(/[A-Z]{4}\d{8,}/);
      var phoneM = text.match(/\d{3}\*{4}\d{4}/);
      if (!el || !codeM) { window.__hcCode = null; return; }
      var sigSrc = (el.currentSrc || el.src || el.tagName) + '';
      var sig = sigSrc + '|' + codeM[0];
      if (sig === lastSig) return;
      lastSig = sig;
      capture(el, function (png, imgURL) {
        var out = { kind: 'taobao', code: codeM[0], phone: phoneM ? phoneM[0] : '', note: '', sig: sig };
        if (png) out.png = png;
        if (imgURL) out.imgURL = imgURL;
        window.__hcCode = out;
      });
    } catch (e) {}
  }
  setInterval(tick, 1200);
  tick();
})();
