;(function () {
  'use strict';
  if (window.__hcExtractJd) return;
  if (location.origin !== 'https://convenient-h5.jd.com' || location.pathname !== '/identityCode') return;
  window.__hcExtractJd = true;
  var lastSig = '';
  function rasterize(svg, done) {
    try {
      var clone = svg.cloneNode(true);
      var vb = svg.viewBox && svg.viewBox.baseVal;
      var w = vb && vb.width ? vb.width : 300;
      var h = vb && vb.height ? vb.height : 100;
      clone.setAttribute('width', String(w));
      clone.setAttribute('height', String(h));
      clone.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
      var xml = new XMLSerializer().serializeToString(clone);
      var img = new Image();
      img.onload = function () {
        try {
          var targetW = 900;
          var scale = targetW / (img.width || w);
          var c = document.createElement('canvas');
          c.width = targetW;
          c.height = Math.max(1, Math.round((img.height || h) * scale));
          var ctx = c.getContext('2d');
          ctx.fillStyle = '#ffffff';
          ctx.fillRect(0, 0, c.width, c.height);
          ctx.drawImage(img, 0, 0, c.width, c.height);
          done(c.toDataURL('image/png').replace(/^data:image\/png;base64,/, ''));
        } catch (e) { done(null); }
      };
      img.onerror = function () { done(null); };
      img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(xml);
    } catch (e) { done(null); }
  }
  function tick() {
    try {
      var svg = document.querySelector('.qr svg');
      var phoneEl = document.querySelector('.font-18');
      if (!svg || !phoneEl || svg.querySelectorAll('rect').length <= 10) { window.__hcCode = null; return; }
      var sig = svg.outerHTML.length + '|' + phoneEl.textContent.trim();
      if (sig === lastSig) return;
      lastSig = sig;
      var phone = phoneEl.textContent.trim().replace(/(1\d{2})\d{4}(\d{4})/g, '$1****$2');
      var noteEl = document.querySelector('.content-right > div');
      var note = noteEl && /分钟.*更新/.test(noteEl.textContent) ? noteEl.textContent.trim() : '每20分钟自动更新';
      var codeText = '';
      var node = svg;
      for (var i = 0; i < 6 && node; i++) {
        node = node.parentElement;
        if (!node) break;
        var m = (node.textContent || '').match(/[A-Z0-9]{12,}/);
        if (m) { codeText = m[0]; break; }
      }
      rasterize(svg, function (png) {
        if (!png) { window.__hcCode = null; return; }
        window.__hcCode = { kind: 'jd', png: png, phone: phone, code: codeText, note: note, sig: sig };
      });
    } catch (e) {}
  }
  setInterval(tick, 1200);
  tick();
})();
