// Aviso de cookies. Esta página no usa cookies: solo guarda tu respuesta en este navegador.
// Si algún día se agrega un contador de visitas, cárgalo solo cuando hfCookies.aceptadas() sea true.
(function () {
  var CLAVE = 'hfmirror-cookies';

  function leer() {
    try { return localStorage.getItem(CLAVE); } catch (e) { return null; }
  }
  function guardar(v) {
    try { localStorage.setItem(CLAVE, v); } catch (e) { /* navegador sin almacenamiento */ }
  }

  window.hfCookies = { aceptadas: function () { return leer() === 'aceptadas'; } };

  var aviso;
  function cerrar(v) {
    guardar(v);
    if (aviso) { aviso.classList.remove('visible'); }
    document.dispatchEvent(new CustomEvent('hfcookies', { detail: v }));
  }

  function mostrar() {
    if (!aviso) {
      aviso = document.createElement('div');
      aviso.className = 'cookies';
      aviso.setAttribute('role', 'dialog');
      aviso.setAttribute('aria-live', 'polite');
      aviso.setAttribute('aria-label', 'Aviso de cookies');
      aviso.innerHTML =
        '<div class="cookies-icono"><svg class="ico" viewBox="0 0 24 24"><path d="M21 12.5A9 9 0 1 1 11.5 3a3 3 0 0 0 4 3.5 3 3 0 0 0 4 4 3 3 0 0 0 1.5 2z"/><path d="M8.5 9.5h.01M15.5 15h.01M10 15.5h.01M12 12h.01"/></svg></div>' +
        '<div class="cookies-texto"><b>Cookies</b><p>Esta página no usa cookies de publicidad ni de rastreo. Si algún día medimos visitas, solo lo haremos si aceptas. <a href="privacidad.html#cookies">Más información</a></p></div>' +
        '<div class="cookies-botones"><button type="button" class="boton" data-v="rechazadas">Rechazar</button><button type="button" class="boton boton-principal" data-v="aceptadas">Aceptar</button></div>';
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
  });
  if (!leer()) { mostrar(); }
})();
