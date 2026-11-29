// =============================================================
// JBF Service — CONFIGURATION GLOBALE ESPACE CLIENT
// =============================================================

const JBF_CLIENT_CONFIG = {
  APP_NAME: 'JBF Client Enterprise',
  VERSION: '1.0.0',
  // Pas d'API locale inventée : les écritures passent par Supabase. Laisser vide en l'absence d'un backend réel.
  API_BASE_URL: window.ENV_API_BASE_URL || '',
  CLIENT_SESSION_KEY: 'jbf_client_session',
  SUPABASE_URL: window.ENV_SUPABASE_URL || 'https://dvzwqxcaiagczyonrhsg.supabase.co',
  SUPABASE_ANON_KEY: window.ENV_SUPABASE_ANON_KEY || 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2endxeGNhaWFnY3p5b25yaHNnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1ODEzNzIsImV4cCI6MjEwNTE1NzM3Mn0.uam5Z-d6SWS9-4Ly9f0ircJPryFJwOXbNp9_alHHl-o',
  WHATSAPP_SUPPORT_NUMBER: '+243970349724', // Numéro officiel WhatsApp JBF Service
  PHONE_SUPPORT_NUMBER: '+243822357053',    // Numéro officiel pour appels vocaux normaux
  OFFICIAL_EMAIL: 'bintijudith104@gmail.com', // Email officiel Direction JBF Service
  // Configuration pour les emails OTP réels via Brevo et Resend
  // Les clés sont stockées dans localStorage (initialisées par init-keys.js, non commité)
  BREVO_API_KEY: window.ENV_BREVO_API_KEY || localStorage.getItem('JBF_BREVO_API_KEY') || '',
  RESEND_API_KEY: window.ENV_RESEND_API_KEY || localStorage.getItem('JBF_RESEND_API_KEY') || '',
  MAIL_SENDER_NAME: 'JBF Service',
  MAIL_SENDER_EMAIL: 'bintijudith104@gmail.com',
  DEFAULT_CLIENT: null
};

// const n'est pas une propriété de window : les pages lisent window.JBF_CLIENT_CONFIG.
window.JBF_CLIENT_CONFIG = JBF_CLIENT_CONFIG;

(async function loadClientConfig() {
  if (JBF_CLIENT_CONFIG.SUPABASE_ANON_KEY) return;
  try {
    const endpoints = [];
    if (window.ENV_API_BASE_URL) endpoints.push(String(window.ENV_API_BASE_URL).replace(/\/+$/, '') + '/config');
    for (const ep of endpoints) {
      try {
        const res = await fetch(ep);
        if (res.ok) {
          const d = await res.json();
          if (d.supabaseUrl) JBF_CLIENT_CONFIG.SUPABASE_URL = d.supabaseUrl;
          if (d.supabaseAnonKey) JBF_CLIENT_CONFIG.SUPABASE_ANON_KEY = d.supabaseAnonKey;
          break;
        }
      } catch(e) {}
    }
  } catch(e) {}
})();
