// Aviso de cookies e idioma. Esta página no usa cookies: solo guarda en este navegador
// tu respuesta al aviso y, si lo cambias, el idioma que elegiste.
// Si algún día se agrega un contador de visitas, cárgalo solo cuando hfCookies.aceptadas() sea true.
(function () {
  var CLAVE = 'hfmirror-cookies';
  var IDIOMA = 'hfmirror-idioma';
  var ingles = (document.documentElement.lang || '').slice(0, 2) === 'en';
  var TEXTO = ingles ? {
    titulo: 'Cookies',
    cuerpo: 'This website uses no cookies and no tracking: it only remembers your answer in this browser. If we ever measure visits, we will only do it if you accept.',
    mas: 'Learn more', enlace: 'privacy.html#cookies',
    rechazar: 'Reject', aceptar: 'Accept', aviso: 'Cookie notice'
  } : {
    titulo: 'Cookies',
    cuerpo: 'Esta página no usa cookies ni rastreo: solo recuerda tu respuesta en este navegador. Si algún día medimos visitas, solo lo haremos si aceptas.',
    mas: 'Más información', enlace: 'privacidad.html#cookies',
    rechazar: 'Rechazar', aceptar: 'Aceptar', aviso: 'Aviso de cookies'
  };

  function leer(k) {
    try { return localStorage.getItem(k); } catch (e) { return null; }
  }
  function guardar(k, v) {
    try { localStorage.setItem(k, v); } catch (e) { /* navegador sin almacenamiento */ }
  }

  window.hfCookies = { aceptadas: function () { return leer(CLAVE) === 'aceptadas'; } };

  var aviso;
  function cerrar(v) {
    guardar(CLAVE, v);
    if (aviso) { aviso.classList.remove('visible'); }
    document.dispatchEvent(new CustomEvent('hfcookies', { detail: v }));
  }

  function mostrar() {
    if (!aviso) {
      aviso = document.createElement('div');
      aviso.className = 'cookies';
      aviso.setAttribute('role', 'dialog');
      aviso.setAttribute('aria-live', 'polite');
      aviso.setAttribute('aria-label', TEXTO.aviso);
      aviso.innerHTML =
        '<div class="cookies-icono"><svg class="ico" viewBox="0 0 24 24"><path d="M21 12.5A9 9 0 1 1 11.5 3a3 3 0 0 0 4 3.5 3 3 0 0 0 4 4 3 3 0 0 0 1.5 2z"/><path d="M8.5 9.5h.01M15.5 15h.01M10 15.5h.01M12 12h.01"/></svg></div>' +
        '<div class="cookies-texto"><b>' + TEXTO.titulo + '</b><p>' + TEXTO.cuerpo + ' <a href="' + TEXTO.enlace + '">' + TEXTO.mas + '</a></p></div>' +
        '<div class="cookies-botones"><button type="button" class="boton" data-v="rechazadas">' + TEXTO.rechazar + '</button><button type="button" class="boton boton-principal" data-v="aceptadas">' + TEXTO.aceptar + '</button></div>';
      aviso.addEventListener('click', function (e) {
        var b = e.target.closest('button[data-v]');
        if (b) { cerrar(b.getAttribute('data-v')); }
      });
      document.body.appendChild(aviso);
    }
    requestAnimationFrame(function () { aviso.classList.add('visible'); });
  }

  document.addEventListener('click', function (e) {
    if (e.target.closest('[data-cookies]')) { mostrar(); }
    // Botón de idioma: recuerda la elección para no volver a cambiar solo.
    var idioma = e.target.closest('[data-idioma]');
    if (idioma) { guardar(IDIOMA, idioma.getAttribute('data-idioma')); }
  });
  if (!leer(CLAVE)) { mostrar(); }
})();
