/* =============================================================
   JBF Service — connecteur public vers Supabase REST.
   Pas d'API localhost:3001 ni de succès simulé.
   ============================================================= */

const SUPABASE_URL = window.ENV_SUPABASE_URL || 'https://dvzwqxcaiagczyonrhsg.supabase.co';
const SUPABASE_ANON_KEY = window.ENV_SUPABASE_ANON_KEY || 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2endxeGNhaWFnY3p5b25yaHNnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1ODEzNzIsImV4cCI6MjEwNTE1NzM3Mn0.uam5Z-d6SWS9-4Ly9f0ircJPryFJwOXbNp9_alHHl-o';

function restHeaders(extra) {
  const headers = {
    apikey: SUPABASE_ANON_KEY,
    Authorization: 'Bearer ' + SUPABASE_ANON_KEY,
    'Content-Type': 'application/json',
    Prefer: 'return=representation'
  };
  return Object.assign(headers, extra || {});
}

let supabaseInstance = null;

async function getSupabase() {
  if (supabaseInstance) return supabaseInstance;
  if (window.supabase && typeof window.supabase.createClient === 'function' && SUPABASE_ANON_KEY) {
    supabaseInstance = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);
    return supabaseInstance;
  }
  return null;
}

async function soumettreDevis(devisData) {
  try {
    const res = await fetch(SUPABASE_URL + '/rest/v1/demandes_devis', {
      method: 'POST',
      headers: restHeaders(),
      body: JSON.stringify(devisData || {})
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      return { success: false, error: data.message || data.error || ('HTTP ' + res.status) };
    }
    return { success: true, data };
  } catch (err) {
    console.error('Erreur soumission devis:', err);
    return { success: false, error: 'Impossible d\'enregistrer la demande de devis dans Supabase.' };
  }
}

async function chargerAvis(service) {
  try {
    let url = SUPABASE_URL + '/rest/v1/avis_clients?select=*&approuve=eq.true&order=created_at.desc';
    if (service && service !== 'all') {
      url += '&service=eq.' + encodeURIComponent(service);
    }
    const res = await fetch(url, { headers: restHeaders() });
    if (!res.ok) return { success: false, avis: [] };
    const avis = await res.json();
    return { success: true, avis: Array.isArray(avis) ? avis : [] };
  } catch (err) {
    console.error('Erreur chargement avis:', err);
    return { success: false, avis: [] };
  }
}

async function soumettreAvis(avisData) {
  try {
    const res = await fetch(SUPABASE_URL + '/rest/v1/avis_clients', {
      method: 'POST',
      headers: restHeaders(),
      body: JSON.stringify(avisData || {})
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      return { success: false, error: data.message || data.error || ('HTTP ' + res.status) };
    }
    return { success: true, data };
  } catch (err) {
    console.error('Erreur soumission avis:', err);
    return { success: false, error: 'Impossible d\'enregistrer l\'avis dans Supabase.' };
  }
}

async function enregistrerPointage(pointageData) {
  try {
    const body = Object.assign({}, pointageData || {});
    const res = await fetch(SUPABASE_URL + '/rest/v1/pointages', {
      method: 'POST',
      headers: restHeaders(),
      body: JSON.stringify(body)
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      return { success: false, error: data.message || data.error || ('HTTP ' + res.status) };
    }
    return { success: true, data };
  } catch (err) {
    console.error('Erreur pointage:', err);
    return { success: false, error: 'Impossible d\'enregistrer le pointage dans Supabase.' };
  }
}

window.getSupabase = getSupabase;
window.soumettreDevis = soumettreDevis;
window.chargerAvis = chargerAvis;
window.soumettreAvis = soumettreAvis;
window.enregistrerPointage = enregistrerPointage;
