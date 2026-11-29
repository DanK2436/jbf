/**
 * Appels OTP vers le backend JBF (Brevo puis Resend).
 * Aucune clé fournisseur dans le navigateur. Pas d'appel /auth/v1/otp.
 */
(function (window) {
  'use strict';

  function normalizeBase(url) {
    if (!url || typeof url !== 'string') return '';
    return url.replace(/\/+$/, '');
  }

  function getOtpApiBase() {
    const cfg = window.JBF_CLIENT_CONFIG || {};
    if (cfg.API_BASE_URL && String(cfg.API_BASE_URL).trim()) {
      return normalizeBase(String(cfg.API_BASE_URL).replace(/\/api\/?$/, '')) + '/api';
    }
    const protocol = window.location && window.location.protocol;
    const host = (window.location && window.location.hostname) || '';
    if (protocol === 'http:' || protocol === 'https:') {
      if (host && host !== 'localhost' && host !== '127.0.0.1') {
        return normalizeBase(window.location.origin) + '/api';
      }
    }
    return 'https://jbf-service.com/api';
  }

  function challengeKey(email, purpose) {
    return 'jbf_otp_challenge:' + String(purpose || 'login') + ':' + String(email || '').trim().toLowerCase();
  }

  function saveChallenge(email, purpose, challenge) {
    if (!challenge || !window.sessionStorage) return;
    try { sessionStorage.setItem(challengeKey(email, purpose), challenge); } catch (_) {}
  }

  function readChallenge(email, purpose) {
    if (!window.sessionStorage) return '';
    try { return sessionStorage.getItem(challengeKey(email, purpose)) || ''; } catch (_) { return ''; }
  }

  function clearChallenge(email, purpose) {
    if (!window.sessionStorage) return;
    try { sessionStorage.removeItem(challengeKey(email, purpose)); } catch (_) {}
  }

  async function post(path, body) {
    const base = getOtpApiBase();
    const url = base + (path.startsWith('/') ? path : '/' + path);
    let res;
    try {
      res = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
        body: JSON.stringify(body || {})
      });
    } catch (err) {
      throw new Error("Impossible de joindre le serveur d'envoi d'e-mail.");
    }
    const data = await res.json().catch(() => ({}));
    if (data && Object.prototype.hasOwnProperty.call(data, 'code')) {
      delete data.code;
    }
    if (!res.ok || data.success === false) {
      throw new Error(data.error || "L'opération OTP a échoué.");
    }
    return data;
  }

  async function send({ email, purpose }) {
    const p = purpose || 'login';
    const data = await post('/auth/otp/send', { email, purpose: p });
    if (data.challenge) saveChallenge(email, p, data.challenge);
    return data;
  }

  async function verify({ email, token, purpose, challenge }) {
    const p = purpose || 'login';
    const ch = challenge || readChallenge(email, p);
    const data = await post('/auth/otp/verify', { email, token, purpose: p, challenge: ch || undefined });
    if (p !== 'reset') clearChallenge(email, p);
    return data;
  }

  async function register(payload) {
    const email = payload && payload.email;
    const p = (payload && payload.purpose) || 'register';
    const body = Object.assign({}, payload, {
      purpose: p,
      challenge: (payload && payload.challenge) || readChallenge(email, p) || readChallenge(email, 'login')
    });
    const data = await post('/auth/register', body);
    clearChallenge(email, p);
    clearChallenge(email, 'login');
    return data;
  }

  async function sendReset(email) {
    const data = await post('/auth/reset-otp/send', { email, purpose: 'reset' });
    if (data.challenge) saveChallenge(email, 'reset', data.challenge);
    return data;
  }

  async function resetPassword({ email, token, newPassword, challenge }) {
    const ch = challenge || readChallenge(email, 'reset');
    const data = await post('/auth/reset-password', {
      email, token, newPassword, challenge: ch || undefined
    });
    clearChallenge(email, 'reset');
    return data;
  }

  window.JBFOtpApi = {
    getOtpApiBase,
    send,
    verify,
    register,
    sendReset,
    resetPassword
  };
})(window);
