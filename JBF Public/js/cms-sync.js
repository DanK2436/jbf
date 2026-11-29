/**
 * ============================================================================
 * JBF SERVICE — CMS SYNCHRONISATION DYNAMIQUE TEMPS RÉEL (cms-sync.js)
 * Permet au site public de refléter instantanément toutes les modifications,
 * désactivations de sections et ajouts d'éléments effectués par l'Admin.
 * ============================================================================
 */

(function () {
  const SUPABASE_URL = 'https://dvzwqxcaiagczyonrhsg.supabase.co';
  const SUPABASE_ANON_KEY =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2endxeGNhaWFnY3p5b25yaHNnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1ODEzNzIsImV4cCI6MjEwNTE1NzM3Mn0.uam5Z-d6SWS9-4Ly9f0ircJPryFJwOXbNp9_alHHl-o';

  const DEFAULT_HOME_SERVICES = [
    { code: '01', title: 'Alimentaire & Catering', summary: 'Restauration collective, buffets chantiers, HACCP' },
    { code: '02', title: 'Sous-Traitance Minière', summary: 'Extraction, convoyage, personnel qualifié HSE' },
    { code: '03', title: 'BTP & Génie Civil', summary: 'Infrastructures, maçonnerie, terrassement' },
    { code: '04', title: 'Maintenance Industrielle', summary: 'Soudure haute précision, usinage, dépannage' },
    { code: '05', title: 'Gardiennage & Sécurité', summary: 'Surveillance physique, contrôle d\'accès, rondes' },
    { code: '06', title: 'Nettoyage Industriel', summary: 'Housekeeping, décontamination, bases de vie' },
    { code: '07', title: 'Logistique & Transport', summary: 'Acheminement fret, flotte dédiée, tracking' },
    { code: '08', title: 'Gestion de Bases de Vie', summary: 'Facilities management complet pour camps miniers' },
    { code: '09', title: 'Main-d\'œuvre & Régie', summary: 'Personnel technique et ouvriers qualifiés en régie' },
    { code: '10', title: 'Fourniture d\'EPI', summary: 'Équipements de protection certifiés pour sites à risques' },
    { code: '11', title: 'Location d\'Engins', summary: 'Grues, compacteurs, pelles, générateurs et outillage' },
    { code: '12', title: 'Informatique & Télécoms', summary: 'Câblage réseau, vidéosurveillance IP et télécoms' },
    { code: '13', title: 'Ressources Humaines', summary: 'Recrutement, paie et conformité du droit du travail' },
    { code: '14', title: 'Espaces Verts', summary: 'Aménagement paysager et réhabilitation écologique' },
    { code: '15', title: 'Électricité & Énergies', summary: 'Électricité industrielle, groupes et solaires' }
  ];

  function escapeHtml(str) {
    return String(str || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function restHeaders() {
    return {
      apikey: SUPABASE_ANON_KEY,
      Authorization: 'Bearer ' + SUPABASE_ANON_KEY,
    };
  }

  async function fetchCmsConfig() {
    try {
      const res = await fetch(SUPABASE_URL + '/rest/v1/config_cles_api?select=*', {
        headers: restHeaders(),
      });
      if (!res.ok) return null;
      return await res.json();
    } catch (err) {
      console.warn('[CMS Sync] Impossible de contacter Supabase:', err);
      return null;
    }
  }

  function rowsToMap(rows) {
    const configMap = {};
    (rows || []).forEach((r) => {
      if (r && r.cle_nom) configMap[r.cle_nom] = r.cle_valeur;
    });
    return configMap;
  }


  function labelOrEmpty(v) {
    const t = (v || '').toString().trim();
    return t;
  }

  function applyLegalIdentity(configMap) {
    const root = document.getElementById('jbfIdentiteLegale');
    const hasMarks = document.querySelector('[data-legal]');
    if (!root && !hasMarks) return;

    const nom = labelOrEmpty(configMap['entreprise_nom']) || 'JBF Service SARL';
    const fields = {
      nom: nom,
      nif: labelOrEmpty(configMap['entreprise_nif']),
      rccm: labelOrEmpty(configMap['entreprise_rccm']),
      idnat: labelOrEmpty(configMap['entreprise_idnat']),
      adresse: labelOrEmpty(configMap['entreprise_adresse'] || configMap['contact_adresse']),
      email: labelOrEmpty(configMap['entreprise_email'] || configMap['contact_email']),
      telephone: labelOrEmpty(configMap['entreprise_telephone'] || configMap['contact_appels'] || configMap['contact_whatsapp']),
    };

    Object.keys(fields).forEach((key) => {
      const value = fields[key];
      document.querySelectorAll('[data-legal="' + key + '"]').forEach((el) => {
        if (value) {
          el.textContent = value;
          return;
        }
        if (el.getAttribute('data-keep-if-empty') === 'true') return;
        if (key === 'nom') {
          el.textContent = 'JBF Service SARL';
          return;
        }
        el.textContent = 'Non renseigné';
      });
    });

    const docsUl = document.querySelector('[data-legal="documents"]');
    const docsEmpty = document.querySelector('[data-legal="docs-empty"]');
    if (!docsUl) return;

    let docs = [];
    try {
      const raw = configMap['entreprise_documents_json'];
      if (raw) {
        const parsed = typeof raw === 'string' ? JSON.parse(raw) : raw;
        if (Array.isArray(parsed)) docs = parsed;
      }
    } catch (e) {
      console.warn('[CMS Sync] Documents d\'entreprise illisibles:', e);
    }

    const published = docs.filter((d) => {
      if (!d) return false;
      if (d.published === false || d.publie === false) return false;
      return !!(d.url || d.public_url || d.lien);
    });

    docsUl.innerHTML = '';
    published.forEach((d) => {
      const url = d.url || d.public_url || d.lien;
      const titre = labelOrEmpty(d.titre || d.nom || d.name) || 'Document officiel';
      const li = document.createElement('li');
      const a = document.createElement('a');
      a.href = url;
      a.target = '_blank';
      a.rel = 'noopener noreferrer';
      a.textContent = titre;
      li.appendChild(a);
      docsUl.appendChild(li);
    });
    if (docsEmpty) {
      docsEmpty.style.display = published.length ? 'none' : '';
    }
  }

  function isFlagOff(configMap, key) {
    return configMap[key] === 'false' || configMap[key] === false;
  }

  function hideNodes(selector) {
    document.querySelectorAll(selector).forEach((el) => {
      el.style.display = 'none';
    });
  }

  function hideNavAndFooterLinks(hrefPart) {
    document.querySelectorAll('a[href*="' + hrefPart + '"]').forEach((link) => {
      link.setAttribute('data-cms-disabled', 'true');
      link.setAttribute('aria-disabled', 'true');
      link.tabIndex = -1;
      link.addEventListener('click', function (e) {
        e.preventDefault();
      });
      const item = link.closest('li') || link;
      item.style.display = 'none';
    });
    if (typeof window.jbfApplyCmsNavVisibility === 'function') {
      window.jbfApplyCmsNavVisibility();
    }
  }

  function hideSection(key) {
    hideNodes('[data-cms-section="' + key + '"]');
  }

  async function syncHomeServicesFromCatalogue() {
    const grid = document.getElementById('homeServicesGrid');
    if (!grid) return;

    let rows = [];
    try {
      const res = await fetch(
        SUPABASE_URL + '/rest/v1/services_catalogue?select=*&order=ordre_affichage.asc',
        { headers: restHeaders() }
      );
      if (res.ok) {
        rows = await res.json();
      }
    } catch (err) {
      console.warn('[CMS Sync] Catalogue services inaccessible:', err);
    }

    const byCode = {};
    (Array.isArray(rows) ? rows : []).forEach((dbS) => {
      const code = String(dbS.code_service || dbS.code || '').replace(/[^0-9]/g, '').padStart(2, '0');
      if (code) byCode[code] = dbS;
    });

    const tiles = [];
    DEFAULT_HOME_SERVICES.forEach((fallback) => {
      const dbS = byCode[fallback.code];
      const active = dbS ? dbS.est_actif !== false : true;
      if (!active) return;
      tiles.push({
        code: fallback.code,
        title: (dbS && dbS.titre) || fallback.title,
        summary: (dbS && (dbS.description_courte || dbS.summary)) || fallback.summary,
      });
    });

    // Services ajoutés en base et absents du jeu par défaut
    (Array.isArray(rows) ? rows : []).forEach((dbS) => {
      if (dbS.est_actif === false) return;
      const code = String(dbS.code_service || dbS.code || '').replace(/[^0-9]/g, '').padStart(2, '0');
      if (code && DEFAULT_HOME_SERVICES.some((s) => s.code === code)) return;
      if (!dbS.titre) return;
      tiles.push({
        code: code || '00',
        title: dbS.titre,
        summary: dbS.description_courte || '',
      });
    });

    if (!tiles.length) {
      // Tout a été désactivé : laisser la grille vide (la section peut aussi être masquée).
      grid.innerHTML = '<p class="home-feed-empty" style="grid-column:1/-1;">Le catalogue des prestations est temporairement masqué.</p>';
      return;
    }

    grid.innerHTML = tiles
      .map((s, i) => {
        const delay = (i % 4) + 1;
        const num = s.code;
        const href = 'services.html?service=' + String(parseInt(num, 10) || num);
        return (
          '<div class="sector-tile reveal delay-' + delay + ' visible" data-service-code="' + escapeHtml(num) + '" onclick="window.location.href=\'' + href + '\'">' +
          '<div class="st-num">' + escapeHtml(num) + '</div>' +
          '<div class="st-name">' + escapeHtml(s.title) + '</div>' +
          '<div class="st-count">' + escapeHtml(s.summary) + '</div>' +
          '</div>'
        );
      })
      .join('');
  }

  function applyCmsConfig(rows) {
    if (!Array.isArray(rows) || rows.length === 0) {
      // Même sans lignes de config, honorer le catalogue des services sur l'accueil.
      syncHomeServicesFromCatalogue();
      return;
    }

    const configMap = rowsToMap(rows);
    window.JBF_CMS_CONFIG = configMap;
    if (window.JBF3D && typeof window.JBF3D.mergeConfig === 'function') {
      window.JBF3D.mergeConfig(configMap);
    }

    // 1. GESTION DES SECTIONS & COMPOSANTS DÉSACTIVÉS PAR L'ADMIN
    // Interrupteur site : animations_3d_site (défaut activé si la clé est absente).
    if (isFlagOff(configMap, 'animations_3d_site')) {
      if (window.JBF3D && typeof window.JBF3D.disableVisuals === 'function') {
        window.JBF3D.disableVisuals();
      } else {
        hideSection('hero_3d_experience');
        hideNodes('#hero3DCanvas, .hero-3d-canvas, #auth3DCanvas, #clientBanner3DCanvas');
        if (window._hero3DAnimationId) cancelAnimationFrame(window._hero3DAnimationId);
        if (window._jbfAuth3DAnimationId) cancelAnimationFrame(window._jbfAuth3DAnimationId);
        if (window._jbfBanner3DAnimationId) cancelAnimationFrame(window._jbfBanner3DAnimationId);
        document.documentElement.classList.add('jbf-3d-disabled');
      }
    } else if (isFlagOff(configMap, 'hero_3d_experience')) {
      hideSection('hero_3d_experience');
      const heroCanvas = document.getElementById('hero3DCanvas') || document.querySelector('.hero-3d-canvas');
      if (heroCanvas) heroCanvas.style.display = 'none';
      if (window._hero3DAnimationId) cancelAnimationFrame(window._hero3DAnimationId);
    }

    if (isFlagOff(configMap, 'banniere_recrutement')) {
      hideSection('banniere_recrutement');
      hideNodes('.hero-recrutement-badge, .recrutement-banner');
    }

    if (isFlagOff(configMap, 'section_15_services')) {
      hideSection('section_15_services');
      hideNodes('.sectors-section');
      hideNavAndFooterLinks('services.html');
    }

    if (isFlagOff(configMap, 'section_temoignages_avis')) {
      hideSection('section_temoignages_avis');
      document.querySelectorAll('#homeAvisGrid').forEach((el) => {
        const parentCol = el.closest('.home-live-col') || el;
        parentCol.style.display = 'none';
      });
      hideNavAndFooterLinks('avis.html');
    }

    if (isFlagOff(configMap, 'section_actualites_blog')) {
      hideSection('section_actualites_blog');
      document.querySelectorAll('#homeNewsGrid').forEach((el) => {
        const parentCol = el.closest('.home-live-col') || el;
        parentCol.style.display = 'none';
      });
      hideNavAndFooterLinks('blog.html');
    }

    if (isFlagOff(configMap, 'section_galerie_photos')) {
      hideSection('section_galerie_photos');
      hideNodes('#galerie, #gallery');
      hideNavAndFooterLinks('gallery.html');
    }

    if (isFlagOff(configMap, 'formulaire_devis_public')) {
      hideSection('formulaire_devis_public');
      hideNodes('.cta-final');
      const contactForm = document.getElementById('contactForm');
      if (contactForm) {
        contactForm.style.display = 'none';
        const panel = contactForm.closest('.contact-form-panel');
        if (panel) panel.style.display = 'none';
      }
    }

    const isRecrutementOff =
      isFlagOff(configMap, 'recrutement_actif') || isFlagOff(configMap, 'page_carrieres_active');
    if (isRecrutementOff) {
      hideSection('page_carrieres_active');
      const jobForm = document.getElementById('jobForm');
      const modalJobForm = document.getElementById('modalJobForm');
      const noticeBox = document.getElementById('jobNoticeBox');
      const closedBanner = document.getElementById('closedBanner');
      if (jobForm) jobForm.style.display = 'none';
      if (modalJobForm) {
        modalJobForm.style.display = 'none';
        const modal = modalJobForm.closest('.modal, dialog, [role="dialog"]') || modalJobForm.parentElement;
        if (modal && modal !== document.body) {
          // Ne pas masquer closedBanner si c'est un frère, seulement le dialogue de candidature.
          if (!modal.contains(closedBanner)) modal.style.display = 'none';
        }
      }
      if (noticeBox) noticeBox.style.display = 'none';
      if (closedBanner) closedBanner.style.display = 'block';
      document.querySelectorAll('main.recrutement-container > :not(#closedBanner)').forEach((el) => {
        el.style.display = 'none';
      });
      const applyModal = document.getElementById('applyJobModal');
      if (applyModal) applyModal.style.display = 'none';

      hideNavAndFooterLinks('recrutement.html');
    }

    if (typeof window.jbfApplyCmsNavVisibility === 'function') {
      window.jbfApplyCmsNavVisibility(configMap);
    }

    // 2. CONTACTS OFFICIELS MIS À JOUR PAR L'ADMIN
    if (configMap['contact_whatsapp']) {
      const rawWa = String(configMap['contact_whatsapp']).trim();
      const cleanWa = rawWa.replace(/[^0-9]/g, '');
      if (cleanWa) {
        const waHref = 'https://wa.me/' + cleanWa + '?text=' + encodeURIComponent('Bonjour JBF Service SARL');
        const waLabel = 'WhatsApp : ' + rawWa;
        document.querySelectorAll('a[href*="wa.me"]').forEach((a) => {
          a.href = waHref;
          a.title = 'Contacter JBF Service sur WhatsApp (' + rawWa + ')';
          const floatingLabel = a.querySelector('.whatsapp-floating-number');
          if (floatingLabel) {
            floatingLabel.textContent = waLabel;
            a.setAttribute('aria-label', waLabel);
            return;
          }
          if (a.querySelector('svg, i, img')) return;
          if (a.classList.contains('cms-contact-whatsapp') || a.textContent.includes('WhatsApp')) {
            a.textContent = waLabel;
          }
        });
        document.querySelectorAll('.cms-contact-whatsapp').forEach((el) => {
          if (el.classList.contains('whatsapp-floating-number')) return;
          if (el.matches('a[href*="wa.me"]')) return;
          el.textContent = rawWa;
        });
      }
    }

    if (configMap['contact_appels']) {
      const cleanTel = configMap['contact_appels'].replace(/[^0-9+]/g, '');
      document.querySelectorAll('a[href^="tel:"]').forEach((a) => {
        a.href = 'tel:' + cleanTel;
        if (a.textContent.includes('Appels') || a.textContent.includes('+243')) {
          a.textContent = 'Appels : ' + configMap['contact_appels'];
        }
      });
      document.querySelectorAll('.cms-contact-appels').forEach((el) => {
        el.textContent = configMap['contact_appels'];
      });
    }

    if (configMap['contact_email']) {
      document.querySelectorAll('a[href^="mailto:"]').forEach((a) => {
        a.href = 'mailto:' + configMap['contact_email'];
        if (!a.querySelector('svg') && !a.querySelector('i')) {
          a.textContent = configMap['contact_email'];
        }
      });
      document.querySelectorAll('.cms-contact-email').forEach((el) => {
        el.textContent = configMap['contact_email'];
      });
    }

    if (configMap['contact_adresse']) {
      document.querySelectorAll('.cms-contact-adresse').forEach((el) => {
        el.textContent = configMap['contact_adresse'];
      });
    }

    // 3. TITRES & SLOGANS HERO MODIFIABLES
    if (configMap['titre_hero_principal']) {
      const h1 = document.querySelector('.hero-h1');
      if (h1) {
        h1.innerHTML = configMap['titre_hero_principal'].replace(/\n/g, '<br>');
      }
    }
    if (configMap['soustitre_hero_principal']) {
      const lead = document.querySelector('.hero-lead');
      if (lead) {
        lead.textContent = configMap['soustitre_hero_principal'];
      }
    }

    // 4. SYNCHRONISATION FAQ & SERVICES VIA CMS CONFIG
    if (configMap['cms_faq_items_json'] && typeof window.syncFaqFromSupabase === 'function') {
      try {
        const parsedFaq = JSON.parse(configMap['cms_faq_items_json']);
        if (Array.isArray(parsedFaq) && parsedFaq.length > 0 && typeof window.renderFAQ === 'function') {
          window.JBF_FAQ_DATA = parsedFaq.map((item) => ({
            id: item.id || 'faq_' + (item.ordre_affichage || 1),
            category: item.categorie || 'general',
            order: item.ordre_affichage || 1,
            question: item.question || '',
            answer: item.reponse || '',
            est_actif: item.est_actif !== false,
          }));
          window.renderFAQ();
        }
      } catch (_) {}
    }

    if (configMap['cms_services_catalogue_json'] && typeof window.renderServices === 'function' && Array.isArray(window.JBF_SERVICES_DATA)) {
      try {
        const parsedServices = JSON.parse(configMap['cms_services_catalogue_json']);
        if (Array.isArray(parsedServices) && parsedServices.length > 0) {
          parsedServices.forEach((dbS) => {
            const cleanDbCode = (dbS.code_service || '').replace(/[^0-9]/g, '');
            const dbTitleNorm = (dbS.titre || '').toLowerCase().trim();

            const target = window.JBF_SERVICES_DATA.find((s) => {
              const cleanCode = (s.code || '').replace(/[^0-9]/g, '');
              return (
                (cleanDbCode && cleanCode && cleanDbCode === cleanCode) ||
                s.code === dbS.code_service ||
                (s.title && s.title.toLowerCase().trim() === dbTitleNorm)
              );
            });

            if (target) {
              if (dbS.titre) target.title = dbS.titre;
              if (dbS.categorie) target.category = dbS.categorie;
              if (dbS.description_courte) target.summary = dbS.description_courte;
              if (dbS.description_complete) target.description = dbS.description_complete;
              if (dbS.certifications) target.cert = dbS.certifications;
              if (dbS.delai_mobilisation) target.delay = dbS.delai_mobilisation;
              if (dbS.image_url) target.image = dbS.image_url;
              if (dbS.points_forts) {
                if (typeof dbS.points_forts === 'string') {
                  target.features = dbS.points_forts.split('\n').map((l) => l.trim()).filter(Boolean);
                } else if (Array.isArray(dbS.points_forts)) {
                  target.features = dbS.points_forts;
                }
              }
              target._disabled = dbS.est_actif === false;
            }
          });
          window.renderServices();
        }
      } catch (_) {}
    }

    // 5. ÉLÉMENTS CMS PERSONNALISÉS (désactivation comprise)
    if (configMap['cms_custom_elements_json']) {
      try {
        const customElements = JSON.parse(configMap['cms_custom_elements_json']);
        if (Array.isArray(customElements)) {
          customElements.forEach((item) => {
            const selector = '[data-cms-key="' + item.key + '"], #cms-' + item.key + ', .cms-' + item.key;
            const existingNodes = document.querySelectorAll(selector);

            if (item.isActive === false) {
              existingNodes.forEach((node) => {
                node.style.display = 'none';
              });
              return;
            }

            if (existingNodes.length > 0) {
              existingNodes.forEach((node) => {
                node.style.display = '';
                if (item.type === 'texte') {
                  node.textContent = item.value;
                } else if (item.type === 'image') {
                  if (node.tagName === 'IMG') node.src = item.value;
                  else node.style.backgroundImage = 'url("' + item.value + '")';
                } else if (item.type === 'background') {
                  node.style.background = item.value;
                } else if (item.type === 'section' || item.type === 'formulaire') {
                  node.innerHTML = item.value;
                }
              });
            } else if (item.isActive && (item.type === 'section' || item.type === 'texte')) {
              const dynamicContainer = document.getElementById('cmsDynamicContainer');
              if (dynamicContainer) {
                const div = document.createElement('div');
                div.id = 'cms-' + item.key;
                div.setAttribute('data-cms-key', item.key);
                div.className = 'cms-dynamic-injected-block';
                div.innerHTML = item.value;
                dynamicContainer.appendChild(div);
              }
            }
          });
        }
      } catch (e) {
        console.warn('[CMS Sync] Erreur parsing custom elements:', e);
      }
    }

    applyLegalIdentity(configMap);

    syncHomeServicesFromCatalogue();
  }

  document.addEventListener('DOMContentLoaded', async () => {
    const configRows = await fetchCmsConfig();
    if (configRows) {
      applyCmsConfig(configRows);
    } else {
      syncHomeServicesFromCatalogue();
    }
  });

  window.jbfCmsSync = {
    fetchCmsConfig,
    applyCmsConfig,
    applyLegalIdentity,
    syncHomeServicesFromCatalogue,
  };
})();
