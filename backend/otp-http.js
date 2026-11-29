/**
 * Routes HTTP OTP : génération et vérification côté serveur.
 * Transport e-mail : Brevo puis Relais Resend. Pas d'OTP Auth Supabase.
 * Le code n'est jamais renvoyé au client HTTP ni écrit dans les logs.
 */
const crypto = require('crypto');
const { createOtpBroker } = require('./otp-service');
const {
  mailProviderConfigured,
  missingMailConfigError,
  sendTransactionalEmail,
  buildOtpHtmlEmail
} = require('./mail-send');

const loginOtps = createOtpBroker();
const resetOtps = createOtpBroker();

function brokerFor(purpose) {
  return purpose === 'reset' ? resetOtps : loginOtps;
}

function hmacSecret() {
  return process.env.OTP_HMAC_SECRET || process.env.SUPABASE_SERVICE_ROLE_KEY || '';
}

function issueChallenge(email, code, purpose, expiresAt) {
  const secret = hmacSecret();
  if (!secret) return null;
  const payload = {
    e: String(email).trim().toLowerCase(),
    p: purpose || 'login',
    x: expiresAt,
    m: crypto.createHmac('sha256', secret).update(`${email}|${purpose}|${expiresAt}|${code}`).digest('hex')
  };
  return Buffer.from(JSON.stringify(payload)).toString('base64url');
}

function verifyChallenge(challenge, email, code, purpose) {
  const secret = hmacSecret();
  if (!secret || !challenge) return false;
  try {
    const payload = JSON.parse(Buffer.from(String(challenge), 'base64url').toString('utf8'));
    if (!payload || payload.e !== String(email).trim().toLowerCase()) return false;
    if ((payload.p || 'login') !== (purpose || 'login')) return false;
    if (Date.now() > Number(payload.x)) return false;
    const expected = crypto.createHmac('sha256', secret).update(`${payload.e}|${payload.p}|${payload.x}|${code}`).digest('hex');
    const a = Buffer.from(String(payload.m), 'utf8');
    const b = Buffer.from(expected, 'utf8');
    return a.length === b.length && crypto.timingSafeEqual(a, b);
  } catch (_) {
    return false;
  }
}

async function mintSupabaseSession(email) {
  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const service = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !service) {
    return { ok: false, error: "Le code est valide mais la session Auth n'a pas pu être établie : configuration serveur incomplète." };
  }
  const genRes = await fetch(url + '/auth/v1/admin/generate_link', {
    method: 'POST',
    headers: {
      apikey: service,
      Authorization: 'Bearer ' + service,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({ type: 'magiclink', email })
  });
  const genData = await genRes.json().catch(() => ({}));
  if (!genRes.ok) {
    const msg = genData.msg || genData.error_description || genData.error || 'Aucun compte Auth pour cet e-mail.';
    return { ok: false, error: msg };
  }
  const props = genData.properties || genData;
  const emailOtp = props.email_otp || genData.email_otp;
  if (!emailOtp) {
    return { ok: false, error: "Le code est valide mais la session Auth n'a pas pu être établie." };
  }
  const verifyType = props.verification_type === 'signup' ? 'signup' : 'magiclink';
  const verRes = await fetch(url + '/auth/v1/verify', {
    method: 'POST',
    headers: {
      apikey: service,
      Authorization: 'Bearer ' + service,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({ type: verifyType, email, token: emailOtp })
  });
  const verData = await verRes.json().catch(() => ({}));
  if (!verRes.ok || !verData.access_token) {
    return { ok: false, error: "Le code est valide mais la session Auth n'a pas pu être établie." };
  }
  return {
    ok: true,
    session: {
      access_token: verData.access_token,
      refresh_token: verData.refresh_token,
      expires_in: verData.expires_in,
      token_type: verData.token_type || 'bearer'
    },
    user: verData.user || { id: verData.user?.id, email }
  };
}

async function findAuthUserId(email) {
  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const service = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !service) return { configured: false, id: null };
  const headers = { apikey: service, Authorization: 'Bearer ' + service, 'Content-Type': 'application/json' };
  const genRes = await fetch(url + '/auth/v1/admin/generate_link', {
    method: 'POST',
    headers,
    body: JSON.stringify({ type: 'magiclink', email })
  });
  const genData = await genRes.json().catch(() => ({}));
  const id = (genData.user && genData.user.id) || genData.id || null;
  if (id && genRes.ok) return { configured: true, id, exists: true };
  const st = genRes.status;
  if (st === 400 || st === 404 || st === 422) {
    return { configured: true, id: null, exists: false };
  }
  // Erreur serveur / réseau : ne pas bloquer l'envoi en prétendant que le compte n'existe pas.
  return { configured: true, id: null, exists: true };
}

async function loadProfile(email, userId) {
  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const service = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !service) return null;
  const headers = { apikey: service, Authorization: 'Bearer ' + service };
  const tryQuery = async (filter) => {
    const res = await fetch(`${url}/rest/v1/profiles?${filter}&select=*&limit=1`, { headers });
    const rows = await res.json().catch(() => []);
    return Array.isArray(rows) && rows[0] ? rows[0] : null;
  };
  if (userId) {
    const byId = await tryQuery('id=eq.' + encodeURIComponent(userId));
    if (byId) return byId;
    const byUser = await tryQuery('user_id=eq.' + encodeURIComponent(userId));
    if (byUser) return byUser;
  }
  return tryQuery('email=eq.' + encodeURIComponent(email));
}

function sendMeta(purpose) {
  if (purpose === 'reset') {
    return {
      title: 'Réinitialisation de Mot de Passe',
      desc: 'Voici votre code sécurisé à 6 chiffres pour réinitialiser le mot de passe de votre compte JBF :',
      subject: 'Code de réinitialisation JBF'
    };
  }
  if (purpose === 'admin_2fa') {
    return {
      title: 'Code Administrateur',
      desc: 'Voici votre code de sécurité à 6 chiffres pour confirmer la connexion administrateur :',
      subject: 'Code de vérification administrateur JBF'
    };
  }
  return {
    title: 'Code de Connexion Sécurisé',
    desc: 'Voici votre code de sécurité à 6 chiffres pour accéder à votre espace :',
    subject: 'Code de vérification JBF'
  };
}

async function handleSend({ email, purpose }) {
  const p = purpose || 'login';
  const broker = brokerFor(p);
  if (!mailProviderConfigured()) {
    return { status: 503, body: { success: false, error: missingMailConfigError() } };
  }
  const needsExisting = p !== 'register';
  if (needsExisting) {
    const found = await findAuthUserId(String(email || '').trim().toLowerCase());
    if (found.configured && !found.exists) {
      return { status: 400, body: { success: false, error: 'Aucun compte Auth pour cet e-mail.' } };
    }
  }
  const prepared = broker.prepare(email, true);
  if (!prepared.ok) return { status: prepared.status, body: broker.toClient(prepared) };

  const meta = sendMeta(p);
  const html = buildOtpHtmlEmail(meta.title, prepared.code, meta.desc);
  let sendRes;
  try {
    sendRes = await sendTransactionalEmail(prepared.email, meta.subject, html);
  } catch (err) {
    broker.abort(prepared.email);
    const msg = String(err && err.message ? err.message : '');
    const isConfig = msg.includes('non configur') || msg.includes("n'est pas configuré");
    return {
      status: 503,
      body: {
        success: false,
        error: isConfig ? missingMailConfigError() : "Le fournisseur de messagerie a refusé l'envoi. Aucun code n'est actif."
      }
    };
  }
  const committed = broker.commit(prepared.email, prepared.code, sendRes.provider);
  const challenge = issueChallenge(prepared.email, prepared.code, p, Date.now() + 10 * 60 * 1000);
  console.log(`[Backend OTP] e-mail envoyé via ${sendRes.provider} (purpose=${p})`);
  return {
    status: 200,
    body: {
      success: true,
      provider: committed.provider,
      message: `Code de vérification envoyé à ${prepared.email}.`,
      challenge: challenge || undefined
    }
  };
}

function checkCode(email, token, purpose, challenge, consume = true) {
  const broker = brokerFor(purpose);
  const checked = broker.verify(email, token, consume);
  if (checked.ok) return checked;
  if (challenge && verifyChallenge(challenge, String(email || '').trim().toLowerCase(), String(token || '').trim(), purpose || 'login')) {
    return { ok: true, status: 200, email: String(email || '').trim().toLowerCase() };
  }
  return checked.ok ? checked : { ok: false, status: 400, error: 'Code OTP incorrect ou expiré.' };
}

async function handleVerify({ email, token, challenge, purpose }) {
  const p = purpose || 'login';
  // reset : ne pas consommer, le code sera consommé au changement de mot de passe.
  const checked = checkCode(email, token, p, challenge, p !== 'reset');
  if (!checked.ok) {
    return { status: checked.status || 400, body: { success: false, error: checked.error || 'Code OTP incorrect ou expiré.' } };
  }
  const cleanEmail = checked.email;

  if (p === 'reset' || p === 'register' || p === 'admin_2fa') {
    return { status: 200, body: { success: true, email: cleanEmail } };
  }

  const minted = await mintSupabaseSession(cleanEmail);
  if (!minted.ok) {
    return { status: 400, body: { success: false, error: minted.error } };
  }
  const profile = await loadProfile(cleanEmail, minted.user && minted.user.id);
  return {
    status: 200,
    body: {
      success: true,
      session: minted.session,
      user: {
        id: (minted.user && minted.user.id) || (profile && profile.id),
        email: cleanEmail,
        role: (profile && profile.role) || 'client'
      },
      profile: profile || undefined
    }
  };
}

async function handleRegister({ email, token, challenge, password, name, full_name, phone, company, secteur, address, city, province, purpose }) {
  if (!password || String(password).length < 8) {
    return { status: 400, body: { success: false, error: "Mot de passe d'au moins 8 caractères requis." } };
  }
  let checked = checkCode(email, token, purpose || 'register', challenge);
  if (!checked.ok) checked = checkCode(email, token, 'login', challenge);
  if (!checked.ok) {
    return { status: checked.status || 400, body: { success: false, error: checked.error || 'Code OTP incorrect ou expiré.' } };
  }
  const cleanEmail = checked.email;
  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const service = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !service) {
    return { status: 503, body: { success: false, error: 'Configuration serveur incomplète pour créer le compte.' } };
  }
  const displayName = full_name || name || cleanEmail.split('@')[0];
  const meta = {
    full_name: displayName,
    phone: phone || '',
    company: company || '',
    secteur: secteur || '',
    address: address || '',
    city: city || '',
    province: province || '',
    role: 'client'
  };
  const createRes = await fetch(url + '/auth/v1/admin/users', {
    method: 'POST',
    headers: {
      apikey: service,
      Authorization: 'Bearer ' + service,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({
      email: cleanEmail,
      password: String(password),
      email_confirm: true,
      user_metadata: meta
    })
  });
  const created = await createRes.json().catch(() => ({}));
  if (!createRes.ok) {
    return { status: 400, body: { success: false, error: created.msg || created.error || 'Création du compte impossible.' } };
  }
  const userId = created.id || (created.user && created.user.id);
  if (userId) {
    await fetch(url + '/rest/v1/profiles', {
      method: 'POST',
      headers: {
        apikey: service,
        Authorization: 'Bearer ' + service,
        'Content-Type': 'application/json',
        Prefer: 'resolution=merge-duplicates'
      },
      body: JSON.stringify({
        id: userId,
        email: cleanEmail,
        full_name: displayName,
        phone: phone || null,
        company: company || null,
        secteur: secteur || null,
        address: address || null,
        city: city || null,
        province: province || null,
        role: 'client',
        is_verified: true
      })
    }).catch(() => {});
  }
  const minted = await mintSupabaseSession(cleanEmail);
  return {
    status: 200,
    body: {
      success: true,
      user: { id: userId, email: cleanEmail, role: 'client' },
      session: minted.ok ? minted.session : undefined
    }
  };
}

async function handleResetPassword({ email, token, challenge, newPassword }) {
  if (!newPassword || String(newPassword).length < 8) {
    return { status: 400, body: { success: false, error: "Nouveau mot de passe d'au moins 8 caractères requis." } };
  }
  const checked = checkCode(email, token, 'reset', challenge);
  if (!checked.ok) {
    return { status: checked.status || 400, body: { success: false, error: checked.error || 'Code OTP incorrect ou expiré.' } };
  }
  const cleanEmail = checked.email;
  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const service = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !service) {
    return { status: 503, body: { success: false, error: 'Configuration serveur incomplète pour réinitialiser le mot de passe.' } };
  }
  const genRes = await fetch(url + '/auth/v1/admin/generate_link', {
    method: 'POST',
    headers: {
      apikey: service,
      Authorization: 'Bearer ' + service,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({ type: 'magiclink', email: cleanEmail })
  });
  const genData = await genRes.json().catch(() => ({}));
  const userId = (genData.user && genData.user.id) || genData.id;
  if (!genRes.ok || !userId) {
    return { status: 400, body: { success: false, error: 'Aucun compte Auth pour cet e-mail.' } };
  }
  const upd = await fetch(url + '/auth/v1/admin/users/' + userId, {
    method: 'PUT',
    headers: {
      apikey: service,
      Authorization: 'Bearer ' + service,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({ password: String(newPassword) })
  });
  if (!upd.ok) {
    const err = await upd.json().catch(() => ({}));
    return { status: 400, body: { success: false, error: err.msg || err.error || 'Erreur lors de la réinitialisation du mot de passe.' } };
  }
  return {
    status: 200,
    body: { success: true, message: 'Votre mot de passe a été réinitialisé avec succès ! Vous pouvez maintenant vous connecter.' }
  };
}

async function dispatch(path, method, body) {
  const p = String(path || '').replace(/\/+$/, '');
  const m = String(method || 'GET').toUpperCase();
  if (m === 'GET' && (p.endsWith('/otp/health') || p.endsWith('/auth/health'))) {
    return {
      status: 200,
      body: { success: true, mailConfigured: mailProviderConfigured() }
    };
  }
  if (m !== 'POST') return { status: 405, body: { success: false, error: 'Méthode non autorisée.' } };
  if (p.endsWith('/otp/send') || p.endsWith('/auth/otp/send')) return handleSend(body || {});
  if (p.endsWith('/otp/verify') || p.endsWith('/auth/otp/verify')) return handleVerify(body || {});
  if (p.endsWith('/reset-otp/send') || p.endsWith('/auth/reset-otp/send')) {
    return handleSend(Object.assign({}, body || {}, { purpose: 'reset' }));
  }
  if (p.endsWith('/reset-password') || p.endsWith('/auth/reset-password')) return handleResetPassword(body || {});
  if (p.endsWith('/register') || p.endsWith('/auth/register')) return handleRegister(body || {});
  return { status: 404, body: { success: false, error: 'Route inconnue.' } };
}

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type,Authorization',
    'Content-Type': 'application/json'
  };
}

async function handleNetlifyEvent(event) {
  if ((event.httpMethod || '').toUpperCase() === 'OPTIONS') {
    return { statusCode: 204, headers: corsHeaders(), body: '' };
  }
  const path = event.path || event.rawPath || '';
  let body = {};
  if (event.body) {
    try {
      body = JSON.parse(event.isBase64Encoded ? Buffer.from(event.body, 'base64').toString('utf8') : event.body);
    } catch (_) {
      return { statusCode: 400, headers: corsHeaders(), body: JSON.stringify({ success: false, error: 'JSON invalide.' }) };
    }
  }
  const result = await dispatch(path, event.httpMethod, body);
  return {
    statusCode: result.status,
    headers: corsHeaders(),
    body: JSON.stringify(result.body)
  };
}

function mountExpress(app) {
  const wrap = (fn) => async (req, res) => {
    const result = await fn(req.body || {});
    res.status(result.status).json(result.body);
  };
  app.post('/api/auth/otp/send', wrap(handleSend));
  app.post('/api/auth/otp/verify', wrap(handleVerify));
  app.post('/api/auth/reset-otp/send', (req, res, next) => {
    req.body = Object.assign({}, req.body || {}, { purpose: 'reset' });
    return wrap(handleSend)(req, res, next);
  });
  app.post('/api/auth/reset-password', wrap(handleResetPassword));
  app.get('/api/auth/otp/health', async (_req, res) => {
    res.json({ success: true, mailConfigured: mailProviderConfigured() });
  });
}

module.exports = {
  dispatch,
  handleNetlifyEvent,
  mountExpress,
  mailProviderConfigured
};
