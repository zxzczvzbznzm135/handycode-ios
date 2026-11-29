;(function () {
  'use strict';
  if (window.__hcExtractPdd) return;
  if (!/pinduoduo\.(net|com)$/.test(location.hostname) || location.pathname !== '/mdkd/package') return;
  window.__hcExtractPdd = true;
  var lastSig = '';
  function tick() {
    try {
      var img = document.querySelector('.identification-code-img');
      if (!img || !(img.currentSrc || img.src)) { window.__hcCode = null; return; }
      var src = img.currentSrc || img.src;
      var text = document.body ? (document.body.innerText || '') : '';
      var codeM = text.match(/dd\d{10,}/);
      var phoneM = text.match(/1\d{2}\*{4}\d{4}/);
      var sig = src + '|' + (codeM ? codeM[0] : '');
      if (sig === lastSig) return;
      lastSig = sig;
      var out = { kind: 'pdd', code: codeM ? codeM[0] : '', phone: phoneM ? phoneM[0] : '', note: '身份码每10分钟自动更新', sig: sig };
      if (src.indexOf('data:image') === 0) {
        out.png = src.slice(src.indexOf(',') + 1);
        window.__hcCode = out;
        return;
      }
      out.imgURL = src;
      try {
        var w = img.naturalWidth, h = img.naturalHeight;
        if (w && h) {
          var c = document.createElement('canvas');
          c.width = w; c.height = h;
          c.getContext('2d').drawImage(img, 0, 0);
          out.png = c.toDataURL('image/png').replace(/^data:image\/png;base64,/, '');
        }
      } catch (e) {}
      window.__hcCode = out;
    } catch (e) {}
  }
  setInterval(tick, 1200);
  tick();
})();
