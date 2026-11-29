/**
 * JBF Services - Unified Supabase Auth Client
 * Gestion centralisée de l'authentification (OTP, Password, Session, Reset)
 * Compatible avec les espaces: Client, Membre, Admin
 */

(function (window) {
    'use strict';

    let SUPABASE_URL = window.ENV_SUPABASE_URL || 'https://dvzwqxcaiagczyonrhsg.supabase.co';
    let SUPABASE_ANON_KEY = window.ENV_SUPABASE_ANON_KEY || 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2endxeGNhaWFnY3p5b25yaHNnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1ODEzNzIsImV4cCI6MjEwNTE1NzM3Mn0.uam5Z-d6SWS9-4Ly9f0ircJPryFJwOXbNp9_alHHl-o';
    const ADMIN_STRICT_EMAIL = 'services@admin.jbf';

    let _supabase = null;

    async function initAuthSupabase() {
        if (_supabase) return _supabase;
        if (!SUPABASE_ANON_KEY) {
            try {
                const endpoints = [];
                if (window.ENV_API_BASE_URL) endpoints.push(String(window.ENV_API_BASE_URL).replace(/\/+$/, '') + '/config');
                for (const ep of endpoints) {
                    try {
                        const res = await fetch(ep);
                        if (res.ok) {
                            const d = await res.json();
                            if (d.supabaseUrl) SUPABASE_URL = d.supabaseUrl;
                            if (d.supabaseAnonKey) SUPABASE_ANON_KEY = d.supabaseAnonKey;
                            break;
                        }
                    } catch(e) {}
                }
            } catch(e) {}
        }
        if (window.supabase && typeof window.supabase.createClient === 'function' && SUPABASE_ANON_KEY) {
            _supabase = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
                auth: {
                    detectSessionInUrl: true,
                    persistSession: true,
                    autoRefreshToken: true
                }
            });
        }
        return _supabase;
    }

    function getSupabase() {
        if (!_supabase) {
            if (window.supabase && typeof window.supabase.createClient === 'function' && SUPABASE_ANON_KEY) {
                _supabase = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
                    auth: {
                        detectSessionInUrl: true,
                        persistSession: true,
                        autoRefreshToken: true
                    }
                });
            } else {
                initAuthSupabase();
            }
        }
        return _supabase;
    }

    const JBFAuth = {
        get client() {
            return getSupabase();
        },

        // OTP e-mail Auth Supabase uniquement (pas de code généré dans le navigateur).
        async sendOtp(email) {
            await initAuthSupabase();
            const client = getSupabase();
            if (!client) throw new Error('Supabase Auth est indisponible.');
            const cleanEmail = email.trim().toLowerCase();
            const { error } = await client.auth.signInWithOtp({
                email: cleanEmail,
                options: { shouldCreateUser: false }
            });
            if (error) {
                const raw = (error.message || '').toLowerCase();
                if (raw.includes('disabled') || raw.includes('not enabled') || raw.includes('otp is not')) {
                    throw new Error("L'OTP e-mail n'est pas activé dans l'authentification Supabase. Activez Email OTP dans le projet pour continuer.");
                }
                throw new Error(error.message || "Impossible d'envoyer le code OTP Auth.");
            }
            return { success: true, provider: 'supabase-auth' };
        },

        async verifyOtp(email, token, targetSpace) {
            await initAuthSupabase();
            const client = getSupabase();
            if (!client) throw new Error('Supabase Auth est indisponible.');
            const cleanEmail = email.trim().toLowerCase();
            const inputToken = token.trim();
            let data = null;
            let lastError = null;
            for (const typ of ['email', 'magiclink', 'recovery']) {
                const res = await client.auth.verifyOtp({ email: cleanEmail, token: inputToken, type: typ });
                if (!res.error && res.data && res.data.session && res.data.session.access_token) {
                    data = res.data;
                    break;
                }
                lastError = res.error;
            }
            if (!data || !data.session || !data.session.access_token || !data.user) {
                throw new Error((lastError && lastError.message) || 'Code OTP incorrect, expiré, ou OTP e-mail non activé dans Supabase Auth.');
            }
            return await this.handlePostLogin(data.user, data.session, targetSpace);
        },

        async loginWithPassword(email, password, targetSpace) {
            await initAuthSupabase();
            const client = getSupabase();
            if (!client) throw new Error('Supabase SDK indisponible');
            const cleanEmail = email.trim().toLowerCase();

            const { data, error } = await client.auth.signInWithPassword({
                email: cleanEmail,
                password: password
            });

            if (error) {
                const raw = error.message || '';
                if (/invalid login credentials/i.test(raw)) {
                    throw new Error('Email ou mot de passe incorrect.');
                }
                if (/email not confirmed/i.test(raw)) {
                    throw new Error('Compte non confirmé. Contactez l\'administration JBF pour activer votre accès.');
                }
                throw error;
            }
            if (!data.user) throw new Error('Identifiants incorrects.');

            return await this.handlePostLogin(data.user, data.session, targetSpace);
        },

        async handlePostLogin(user, session, targetSpace) {
            const client = getSupabase();
            let role = 'client';
            let profileData = null;

            try {
                const { data: profile } = await client
                    .from('profiles')
                    .select('*')
                    .eq('id', user.id)
                    .maybeSingle();

                if (profile) {
                    profileData = profile;
                    role = profile.role || 'client';
                }
            } catch (err) {
                console.warn('[JBF Auth] Impossible de charger le profil Supabase:', err);
            }

            if (targetSpace === 'admin') {
                const emailLower = (user.email || '').toLowerCase();
                let adminAccount = null;
                try {
                    const { data: accRow } = await client
                        .from('admin_accounts')
                        .select('*')
                        .eq('email', emailLower)
                        .maybeSingle();
                    adminAccount = accRow;
                } catch (_) {}

                const roleNorm = String(role || '').toLowerCase();
                const metaRole = String(user.user_metadata?.role || '').toLowerCase();
                const isSuper = roleNorm.includes('super') || roleNorm.includes('direction') || roleNorm === 'admin' || roleNorm.includes('général') || roleNorm.includes('general') || roleNorm.includes('administrateur');
                const isSubAdmin = adminAccount?.is_active !== false && (
                    roleNorm === 'admin' || roleNorm === 'sous_admin' || roleNorm === 'super_admin' ||
                    metaRole === 'sous_admin' || metaRole === 'super_admin' || adminAccount
                );

                if (!isSuper && !isSubAdmin) {
                    await client.auth.signOut();
                    throw new Error("Accès interdit : compte non autorisé dans l'espace admin.");
                }

                const displayName = profileData?.full_name
                    || adminAccount?.full_name
                    || (profileData?.nom ? `${profileData.nom} ${profileData.prenom || ''}`.trim() : '')
                    || 'Administrateur JBF';

                let permissions = ['*'];
                let roleLabel = 'Super Administrateur';
                if (isSuper) {
                    permissions = ['*'];
                } else if (adminAccount?.permissions) {
                    permissions = Array.isArray(adminAccount.permissions) ? adminAccount.permissions : ['dashboard'];
                    roleLabel = adminAccount.role === 'super_admin' ? 'Super Administrateur' : 'Sous-Administrateur';
                } else if (Array.isArray(profileData?.permissions)) {
                    permissions = profileData.permissions;
                    roleLabel = 'Sous-Administrateur';
                } else {
                    permissions = ['dashboard'];
                    roleLabel = 'Sous-Administrateur';
                }

                const adminSession = {
                    id: user.id,
                    email: user.email,
                    name: displayName,
                    nom: displayName,
                    role: roleLabel,
                    permissions: permissions,
                    avatar: isSuper ? 'DG' : 'SA',
                    token: session.access_token
                };
                localStorage.setItem('JBF_ADMIN_USER', JSON.stringify(adminSession));
                localStorage.setItem('jbf_admin_session', JSON.stringify(adminSession));
                localStorage.setItem('jbf_admin_token', session.access_token);
                return {
                    success: true,
                    user: adminSession,
                    redirect: '../dashboard.html'
                };
            }

            if (targetSpace === 'membre') {
                const roleNorm = String(profileData?.role || role || user.user_metadata?.role || '').toLowerCase();
                const metaRole = String(user.user_metadata?.role || '').toLowerCase();
                const hasMatricule = !!(profileData?.matricule || user.user_metadata?.matricule);
                const isMembreLike = ['membre', 'member', 'chef_equipe', 'chef', 'admin', 'sous_admin', ''].includes(roleNorm)
                    || ['membre', 'member', 'chef_equipe', 'chef'].includes(metaRole)
                    || hasMatricule;
                const isExplicitClient = roleNorm === 'client' && metaRole === 'client' && !hasMatricule;
                if (isExplicitClient) {
                    await client.auth.signOut();
                    throw new Error("Accès interdit : ce compte est réservé à l'espace client.");
                }
                if (!isMembreLike && roleNorm === 'client') {
                    await client.auth.signOut();
                    throw new Error("Accès interdit : ce compte n'est pas enregistré comme collaborateur.");
                }
                const displayName = profileData?.full_name || profileData?.nom_complet
                    || (profileData?.prenom && profileData?.nom ? `${profileData.prenom} ${profileData.nom}` : '')
                    || user.user_metadata?.full_name || user.user_metadata?.name
                    || user.email;
                const memberUser = {
                    id: user.id,
                    email: user.email,
                    nom: displayName,
                    role: profileData?.role || 'Membre',
                    statut_equipe: profileData?.statut_equipe || 'Actif',
                    token: session.access_token
                };
                localStorage.setItem('JBF_MEMBER_SESSION', JSON.stringify(memberUser));
                localStorage.setItem('jbf_member_session', JSON.stringify(memberUser));
                return {
                    success: true,
                    user: memberUser,
                    session,
                    redirect: '../dashboard.html'
                };
            }

            // Client par défaut
            const clientUser = {
                id: user.id,
                email: user.email,
                nom: profileData ? (profileData.prenom + ' ' + profileData.nom) : user.email,
                telephone: profileData?.telephone || '',
                role: 'client',
                token: session.access_token
            };
            localStorage.setItem('JBF_CLIENT_SESSION', JSON.stringify(clientUser));
            return { user: clientUser, redirect: '/JBF Client/dashboard.html' };
        },

        async sendPasswordReset(email, options = {}) {
            const client = getSupabase();
            if (!client) throw new Error('Supabase SDK indisponible');
            const cleanEmail = email.trim().toLowerCase();
            const redirectTo = options.redirectTo || (window.location.origin + '/JBF%20Client/auth/forgot-password.html');

            const { data, error } = await client.auth.resetPasswordForEmail(cleanEmail, { redirectTo });
            if (error) throw error;
            return data;
        },

        async updatePassword(newPassword) {
            const client = getSupabase();
            if (!client) throw new Error('Supabase SDK indisponible');

            const { data, error } = await client.auth.updateUser({
                password: newPassword
            });
            if (error) throw error;
            return data;
        },

        async logout(targetSpace) {
            const client = getSupabase();
            if (client) {
                try {
                    await client.auth.signOut();
                } catch (e) {
                    console.warn('[JBF Auth] Déconnexion Supabase échouée:', e);
                }
            }
            if (targetSpace === 'admin') {
                localStorage.removeItem('JBF_ADMIN_USER');
                localStorage.removeItem('jbf_admin_token');
                window.location.href = '/JBF Admin/auth/login.html';
            } else if (targetSpace === 'membre') {
                localStorage.removeItem('JBF_MEMBER_SESSION');
                window.location.href = '/JBF Membre/auth/login.html';
            } else {
                localStorage.removeItem('JBF_CLIENT_SESSION');
                window.location.href = '/JBF Client/auth/login.html';
            }
        }
    };

    window.JBFAuth = JBFAuth;
})(window);
