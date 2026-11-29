/**
 * Tests du dispatch HTTP OTP (sans envoi réel).
 */
const assert = require('assert');
const { dispatch } = require('../backend/otp-http');

async function main() {
  const saved = { ...process.env };
  delete process.env.BREVO_API_KEY;
  delete process.env.RESEND_API_KEY;
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;
  delete process.env.OTP_HMAC_SECRET;

  const noKeys = await dispatch('/api/auth/otp/send', 'POST', { email: 'user@example.com' });
  assert.strictEqual(noKeys.status, 503);
  assert.strictEqual(noKeys.body.success, false);
  assert.match(noKeys.body.error, /n'est pas configuré/);
  assert.strictEqual(noKeys.body.code, undefined);

  process.env.BREVO_API_KEY = 'test-brevo';
  process.env.OTP_HMAC_SECRET = 'test-hmac-secret-value';

  const realFetch = global.fetch;
  let sentPayload = null;
  global.fetch = async (url, opts) => {
    sentPayload = { url: String(url), body: opts && opts.body };
    return { ok: true, status: 200, json: async () => ({ messageId: 'mock' }) };
  };

  const sent = await dispatch('/api/auth/otp/send', 'POST', { email: 'User@Example.com', purpose: 'login' });
  assert.strictEqual(sent.status, 200, JSON.stringify(sent.body));
  assert.strictEqual(sent.body.success, true);
  assert.strictEqual(sent.body.provider, 'brevo');
  assert.ok(sent.body.challenge);
  assert.strictEqual(sent.body.code, undefined);
  assert.ok(!JSON.stringify(sent.body).match(/\b\d{6}\b/));
  assert.ok(sentPayload && String(sentPayload.url).includes('api.brevo.com'));
  const mailBody = JSON.parse(sentPayload.body);
  assert.ok(mailBody.htmlContent);
  const codeMatch = mailBody.htmlContent.match(/font-family:monospace;">(\d{6})<\/span>/);
  assert.ok(codeMatch, 'le mail doit contenir le code');
  const code = codeMatch[1];

  const bad = await dispatch('/api/auth/otp/verify', 'POST', {
    email: 'user@example.com',
    token: '000000',
    challenge: sent.body.challenge,
    purpose: 'login'
  });
  assert.strictEqual(bad.body.success, false);

  const good = await dispatch('/api/auth/otp/verify', 'POST', {
    email: 'user@example.com',
    token: code,
    challenge: sent.body.challenge,
    purpose: 'login'
  });
  // Sans SUPABASE_SERVICE_ROLE_KEY, le code est valide mais la session ne peut pas être établie.
  assert.strictEqual(good.body.success, false);
  assert.match(good.body.error, /session Auth|configuration serveur/i);

  const resetSend = await dispatch('/api/auth/reset-otp/send', 'POST', { email: 'user@example.com' });
  assert.strictEqual(resetSend.status, 200, JSON.stringify(resetSend.body));
  const resetHtml = JSON.parse(sentPayload.body).htmlContent;
  const resetCode = resetHtml.match(/font-family:monospace;">(\d{6})<\/span>/)[1];
  const resetOk = await dispatch('/api/auth/otp/verify', 'POST', {
    email: 'user@example.com',
    token: resetCode,
    challenge: resetSend.body.challenge,
    purpose: 'reset'
  });
  assert.strictEqual(resetOk.status, 200);
  assert.strictEqual(resetOk.body.success, true);
  assert.strictEqual(resetOk.body.session, undefined);

  const admin2 = await dispatch('/api/auth/otp/send', 'POST', { email: 'admin@example.com', purpose: 'admin_2fa' });
  assert.strictEqual(admin2.status, 200);
  const adminCode = JSON.parse(sentPayload.body).htmlContent.match(/font-family:monospace;">(\d{6})<\/span>/)[1];
  const adminOk = await dispatch('/api/auth/otp/verify', 'POST', {
    email: 'admin@example.com',
    token: adminCode,
    challenge: admin2.body.challenge,
    purpose: 'admin_2fa'
  });
  assert.strictEqual(adminOk.body.success, true);
  assert.strictEqual(adminOk.body.session, undefined);

  global.fetch = realFetch;
  for (const k of Object.keys(process.env)) {
    if (!(k in saved)) delete process.env[k];
  }
  Object.assign(process.env, saved);
  console.log('OK OTP HTTP (mock, sans envoi réel)');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
