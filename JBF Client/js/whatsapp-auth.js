/**
 * Authentification WhatsApp — indisponible.
 * Aucun fournisseur Auth WhatsApp n'est branché sur ce projet.
 * On n'invente pas de code OTP en sessionStorage ni de jeton jbf-token-…
 */
(function (window) {
  'use strict';

  const UNAVAILABLE = {
    success: false,
    unavailable: true,
    message: "L'authentification par WhatsApp n'est pas disponible. Utilisez l'e-mail et le mot de passe, ou l'OTP e-mail Auth Supabase."
  };

  class WhatsAppAuthService {
    normalizePhone(phone) {
      if (!phone) return '';
      return String(phone).replace(/[^\d+]/g, '');
    }

    generateOTP() {
      return '';
    }

    async sendOTP() {
      return { ...UNAVAILABLE };
    }

    async verifyOTP() {
      return { ...UNAVAILABLE };
    }

    getSession() {
      return null;
    }

    clearSession() {}

    logout() {}
  }

  window.WhatsAppAuthService = WhatsAppAuthService;
  window.whatsAppAuth = new WhatsAppAuthService();
})(window);
