/**
 * Envoi transactionnel : Brevo d'abord, Resend en relais.
 * Aucune clé n'est lue depuis le client. Sans clé : échec honnête, pas d'envoi simulé.
 */

const DAILY_LIMITS = { brevo: 295, resend: 98, total: 393 };
let serverEmailStats = {
  date: new Date().toISOString().split('T')[0],
  brevo: 0,
  resend: 0,
  total: 0
};

function checkAndResetServerEmailStats() {
  const today = new Date().toISOString().split('T')[0];
  if (serverEmailStats.date !== today) {
    serverEmailStats = { date: today, brevo: 0, resend: 0, total: 0 };
  }
}

function mailProviderConfigured() {
  return Boolean(process.env.BREVO_API_KEY || process.env.RESEND_API_KEY);
}

function missingMailConfigError() {
  return "L'envoi d'e-mail n'est pas configuré sur le serveur (BREVO_API_KEY / RESEND_API_KEY).";
}

async function sendTransactionalEmail(to, subject, html) {
  checkAndResetServerEmailStats();
  const brevoKey = process.env.BREVO_API_KEY;
  const resendKey = process.env.RESEND_API_KEY;

  if (!brevoKey && !resendKey) {
    throw new Error(missingMailConfigError());
  }
  if (serverEmailStats.total >= DAILY_LIMITS.total) {
    throw new Error("Quota quotidien global d'envoi d'emails atteint.");
  }

  const canUseBrevo = brevoKey && serverEmailStats.brevo < DAILY_LIMITS.brevo;
  const canUseResend = resendKey && serverEmailStats.resend < DAILY_LIMITS.resend;

  const sendWithBrevo = async () => {
    if (!brevoKey) throw new Error('BREVO_API_KEY non configurée');
    const response = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: {
        accept: 'application/json',
        'api-key': brevoKey,
        'content-type': 'application/json',
        'User-Agent': 'JBF-Backend/1.0'
      },
      body: JSON.stringify({
        sender: { name: 'JBF SERVICES', email: process.env.MAIL_SENDER_EMAIL || 'dankande3@gmail.com' },
        to: [{ email: to }],
        subject,
        htmlContent: html
      })
    });
    if (!response.ok) {
      const err = await response.json().catch(() => ({}));
      throw new Error(err.message || `Erreur Brevo HTTP ${response.status}`);
    }
    serverEmailStats.brevo += 1;
    serverEmailStats.total += 1;
    return { success: true, provider: 'brevo' };
  };

  const sendWithResend = async () => {
    if (!resendKey) throw new Error('RESEND_API_KEY non configurée');
    const from = process.env.RESEND_FROM || 'JBF SERVICES <onboarding@resend.dev>';
    const response = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: 'Bearer ' + resendKey,
        'Content-Type': 'application/json',
        'User-Agent': 'JBF-Backend/1.0'
      },
      body: JSON.stringify({ from, to: [to], subject, html })
    });
    if (!response.ok) {
      const err = await response.json().catch(() => ({}));
      throw new Error(err.message || `Erreur Resend HTTP ${response.status}`);
    }
    serverEmailStats.resend += 1;
    serverEmailStats.total += 1;
    return { success: true, provider: 'resend' };
  };

  if (canUseBrevo) {
    try {
      return await sendWithBrevo();
    } catch (brevoErr) {
      console.warn('[Backend Mail] Brevo en échec, basculement vers Resend');
      if (canUseResend) return await sendWithResend();
      throw brevoErr;
    }
  }
  if (canUseResend) return await sendWithResend();
  throw new Error("Capacité d'envoi email temporairement indisponible.");
}

function buildOtpHtmlEmail(title, otpCode, messageDesc) {
  const safeTitle = String(title || '').replace(/[<>]/g, '');
  const safeDesc = String(messageDesc || '').replace(/[<>]/g, '');
  const safeCode = String(otpCode || '').replace(/[^0-9]/g, '');
  return `<!DOCTYPE html>
<html>
<body style="font-family:'Helvetica Neue',Arial,sans-serif;background:#F8FAFC;margin:0;padding:24px 16px;color:#0F172A;">
  <div style="max-width:480px;margin:0 auto;background:#fff;border-radius:16px;border:1px solid #E2E8F0;padding:32px 28px;text-align:center;">
    <h1 style="color:#E6007E;margin:0 0 6px;font-size:24px;">JBF SERVICES</h1>
    <p style="font-size:12px;color:#64748B;font-weight:700;text-transform:uppercase;letter-spacing:1px;margin:0 0 20px;">Espace Partenaires &amp; Opérations</p>
    <h2 style="font-size:18px;margin:0 0 10px;">${safeTitle}</h2>
    <p style="font-size:14px;color:#475569;margin:0 0 20px;">${safeDesc}</p>
    <div style="background:#FFF0F7;border:2px dashed #E6007E;border-radius:12px;padding:20px 10px;margin:20px 0;">
      <span style="font-size:36px;font-weight:800;letter-spacing:8px;color:#E6007E;font-family:monospace;">${safeCode}</span>
    </div>
    <p style="font-size:12px;color:#94A3B8;margin:16px 0 0;">Ce code expire dans 10 minutes. Ne le partagez avec personne.</p>
  </div>
</body>
</html>`;
}

module.exports = {
  mailProviderConfigured,
  missingMailConfigError,
  sendTransactionalEmail,
  buildOtpHtmlEmail
};
