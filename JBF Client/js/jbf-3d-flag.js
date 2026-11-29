/**
 * JBF — Interrupteur site des animations 3D
 * Clé CMS : animations_3d_site (activée par défaut si absente ou si le chargement échoue)
 * Override accueil uniquement : hero_3d_experience
 * Coupure visiteur supplémentaire : prefers-reduced-motion
 */
(function (window, document) {
  'use strict';

  var SITE_KEY = 'animations_3d_site';
  var HERO_KEY = 'hero_3d_experience';
  var SUPABASE_URL =
    window.ENV_SUPABASE_URL ||
    (window.JBF_CLIENT_CONFIG && window.JBF_CLIENT_CONFIG.SUPABASE_URL) ||
    'https://dvzwqxcaiagczyonrhsg.supabase.co';
  var SUPABASE_ANON_KEY =
    window.ENV_SUPABASE_ANON_KEY ||
    (window.JBF_CLIENT_CONFIG && window.JBF_CLIENT_CONFIG.SUPABASE_ANON_KEY) ||
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2endxeGNhaWFnY3p5b25yaHNnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1ODEzNzIsImV4cCI6MjEwNTE1NzM3Mn0.uam5Z-d6SWS9-4Ly9f0ircJPryFJwOXbNp9_alHHl-o';

  var configMap = Object.assign({}, window.JBF_CMS_CONFIG || {});
  var resolved = false;

  function prefersReducedMotion() {
    try {
      return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    } catch (_) {
      return false;
    }
  }

  function isFlagOff(value) {
    if (value === undefined || value === null || value === '') return false;
    var v = String(value).trim().toLowerCase();
    return v === 'false' || v === '0' || v === 'off' || v === 'no' || v === '__desactive__';
  }

  function isSiteEnabled() {
    if (prefersReducedMotion()) return false;
    return !isFlagOff(configMap[SITE_KEY]);
  }

  function isHeroEnabled() {
    if (!isSiteEnabled()) return false;
    return !isFlagOff(configMap[HERO_KEY]);
  }

  function hideEl(el) {
    if (!el) return;
    el.style.display = 'none';
    el.setAttribute('aria-hidden', 'true');
  }

  function cancelKnownAnimations() {
    if (window._hero3DAnimationId) {
      cancelAnimationFrame(window._hero3DAnimationId);
      window._hero3DAnimationId = null;
    }
    if (window._jbfAuth3DAnimationId) {
      cancelAnimationFrame(window._jbfAuth3DAnimationId);
      window._jbfAuth3DAnimationId = null;
    }
    if (window._jbfBanner3DAnimationId) {
      cancelAnimationFrame(window._jbfBanner3DAnimationId);
      window._jbfBanner3DAnimationId = null;
    }
  }

  function disableVisuals(options) {
    var heroOnly = options && options.heroOnly;
    cancelKnownAnimations();
    var selectors = heroOnly
      ? ['#hero3DCanvas', '.hero-3d-canvas', '[data-cms-section="hero_3d_experience"]']
      : ['#hero3DCanvas', '.hero-3d-canvas', '#auth3DCanvas', '#clientBanner3DCanvas', '[data-cms-section="hero_3d_experience"]'];
    selectors.forEach(function (sel) {
      document.querySelectorAll(sel).forEach(hideEl);
    });
    if (!heroOnly) {
      document.documentElement.classList.add('jbf-3d-disabled');
      document.documentElement.setAttribute('data-jbf-3d', 'off');
    }
  }

  function applyResolved() {
    resolved = true;
    window.JBF_CMS_CONFIG = Object.assign({}, window.JBF_CMS_CONFIG || {}, configMap);
    if (!isSiteEnabled()) {
      disableVisuals();
    } else if (!isHeroEnabled()) {
      disableVisuals({ heroOnly: true });
    }
  }

  function mergeConfig(map) {
    if (!map || typeof map !== 'object') return;
    configMap = Object.assign({}, configMap, map);
    applyResolved();
  }

  async function fetchConfig() {
    var controller = typeof AbortController === 'function' ? new AbortController() : null;
    var timer = null;
    try {
      if (controller) timer = setTimeout(function () { controller.abort(); }, 2000);
      var res = await fetch(SUPABASE_URL + '/rest/v1/config_cles_api?select=cle_nom,cle_valeur', {
        headers: {
          apikey: SUPABASE_ANON_KEY,
          Authorization: 'Bearer ' + SUPABASE_ANON_KEY
        },
        signal: controller ? controller.signal : undefined
      });
      if (!res.ok) return;
      var rows = await res.json();
      if (!Array.isArray(rows)) return;
      var map = {};
      rows.forEach(function (r) {
        if (r && r.cle_nom) map[r.cle_nom] = r.cle_valeur;
      });
      configMap = Object.assign({}, configMap, map);
    } catch (_) {
      // Chargement impossible ou trop lent : on laisse la 3D activée (hors reduced-motion).
    } finally {
      if (timer) clearTimeout(timer);
    }
  }

  var ready = (async function () {
    if (window.JBF_CMS_CONFIG && typeof window.JBF_CMS_CONFIG === 'object') {
      configMap = Object.assign({}, configMap, window.JBF_CMS_CONFIG);
    }
    await fetchConfig();
    applyResolved();
    return api;
  })();

  var api = {
    SITE_KEY: SITE_KEY,
    HERO_KEY: HERO_KEY,
    ready: ready,
    prefersReducedMotion: prefersReducedMotion,
    isEnabled: isSiteEnabled,
    isHeroEnabled: isHeroEnabled,
    isResolved: function () { return resolved; },
    disableVisuals: disableVisuals,
    mergeConfig: mergeConfig,
    whenReady: function (cb) {
      return ready.then(function () {
        try { cb(api); } catch (e) { console.warn('[JBF 3D]', e); }
      });
    }
  };

  window.JBF3D = api;
})(window, document);
