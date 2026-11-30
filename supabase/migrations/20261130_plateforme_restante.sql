-- JBF Service — complément à exécuter une fois dans le SQL Editor Supabase.
-- Le script est répétable : il ne recrée pas les tables déjà présentes
-- et n'écrase pas le nom, le logo ni les documents déjà enregistrés.
-- https://supabase.com/dashboard/project/dvzwqxcaiagczyonrhsg/sql

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Comptes : connexion, désactivation, mot de passe lu par les applications
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS password TEXT;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS is_disabled BOOLEAN DEFAULT FALSE;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS statut_compte TEXT DEFAULT 'actif';
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS permissions_detaillees JSONB DEFAULT '{"all": true}'::JSONB;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS derniere_connexion TIMESTAMPTZ;
ALTER TABLE public.admin_accounts ADD COLUMN IF NOT EXISTS password TEXT;

-- Missions : colonnes envoyées à la création
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS service_nom TEXT;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS service_id TEXT;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS assigned_to TEXT;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS est_desactivee BOOLEAN DEFAULT FALSE;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS projet_complexe BOOLEAN DEFAULT FALSE;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS budget_alloue NUMERIC(14, 2) DEFAULT 0;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS budget_depense NUMERIC(14, 2) DEFAULT 0;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS devise TEXT DEFAULT 'USD';
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS statut_paiement_client TEXT DEFAULT 'en_attente';
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS progression_debloquee_client BOOLEAN DEFAULT FALSE;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS validation_admin_date TIMESTAMPTZ;
ALTER TABLE public.missions ADD COLUMN IF NOT EXISTS fichiers_attaches JSONB DEFAULT '[]'::JSONB;

-- Congés : noms utilisés par les applications membre et admin
ALTER TABLE public.demandes_conges ADD COLUMN IF NOT EXISTS nombre_jours INTEGER;
ALTER TABLE public.demandes_conges ADD COLUMN IF NOT EXISTS commentaire_admin TEXT;

-- Factures normalisées
ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS client_email TEXT;
ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS objet TEXT;
ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS montant_total NUMERIC;

-- Devis transmis par les membres
CREATE TABLE IF NOT EXISTS public.devis_membres (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  numero_devis TEXT UNIQUE NOT NULL,
  membre_id UUID REFERENCES public.profiles(id),
  nom_collaborateur TEXT NOT NULL,
  nom_client TEXT NOT NULL,
  projet_prestation TEXT NOT NULL,
  site_intervention TEXT,
  lignes_elements JSONB NOT NULL DEFAULT '[]'::JSONB,
  total_ht NUMERIC(14, 2) NOT NULL DEFAULT 0,
  devise TEXT DEFAULT 'USD',
  pdf_url TEXT,
  sceau_numerique_hash TEXT,
  statut TEXT DEFAULT 'transmis_admin',
  marge_appliquee_pct NUMERIC(5, 2) DEFAULT 0,
  prix_final_client NUMERIC(14, 2),
  notes_direction TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.devis_membres ADD COLUMN IF NOT EXISTS membre_id UUID;
ALTER TABLE public.devis_membres ALTER COLUMN membre_id DROP NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'devis_membres_statut_check'
      AND conrelid = 'public.devis_membres'::regclass
  ) THEN
    ALTER TABLE public.devis_membres
      ADD CONSTRAINT devis_membres_statut_check
      CHECK (statut IN ('brouillon', 'transmis_admin', 'valide_admin', 'transmis_client', 'rejete'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_devis_membres_collaborateur
  ON public.devis_membres (nom_collaborateur, created_at DESC);

-- Écritures : la page Finance envoie ces noms de colonnes
CREATE TABLE IF NOT EXISTS public.comptabilite_ecritures (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  numero_ecriture TEXT UNIQUE NOT NULL,
  type_operation TEXT NOT NULL,
  categorie TEXT NOT NULL,
  montant NUMERIC(14, 2) NOT NULL,
  devise TEXT DEFAULT 'USD',
  tiers_nom TEXT NOT NULL DEFAULT '',
  reference_piece TEXT,
  mode_paiement TEXT DEFAULT 'virement',
  facture_associee_id UUID,
  mission_associee_id UUID,
  date_ecriture DATE NOT NULL DEFAULT CURRENT_DATE,
  justificatif_url TEXT,
  recu_genere_url TEXT,
  statut_validation TEXT DEFAULT 'valide',
  cree_par UUID,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS numero_ecriture TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS numero_piece TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS date_operation DATE;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS date_ecriture DATE;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS libelle TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS tiers_nom TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS tiers_concerne TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS mode_paiement TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS mode_reglement TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS reference_piece TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS reference_bancaire TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS est_valide BOOLEAN DEFAULT TRUE;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS type_operation TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS categorie TEXT;
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS montant NUMERIC(14, 2);
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS devise TEXT DEFAULT 'USD';
ALTER TABLE public.comptabilite_ecritures ADD COLUMN IF NOT EXISTS statut_validation TEXT DEFAULT 'valide';

UPDATE public.comptabilite_ecritures
SET numero_ecriture = COALESCE(NULLIF(numero_piece, ''), 'ECR-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))
WHERE numero_ecriture IS NULL OR numero_ecriture = '';

UPDATE public.comptabilite_ecritures
SET tiers_nom = COALESCE(NULLIF(tiers_concerne, ''), '')
WHERE tiers_nom IS NULL;

UPDATE public.comptabilite_ecritures
SET date_ecriture = COALESCE(date_operation, CURRENT_DATE)
WHERE date_ecriture IS NULL;

ALTER TABLE public.comptabilite_ecritures
  ALTER COLUMN numero_ecriture SET DEFAULT ('ECR-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
ALTER TABLE public.comptabilite_ecritures
  ALTER COLUMN tiers_nom SET DEFAULT '';

CREATE UNIQUE INDEX IF NOT EXISTS idx_compta_numero_ecriture
  ON public.comptabilite_ecritures (numero_ecriture);

CREATE OR REPLACE FUNCTION public.jbf_compta_noms_application()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.numero_piece IS NOT NULL AND (NEW.numero_ecriture IS NULL OR NEW.numero_ecriture = '') THEN
    NEW.numero_ecriture := NEW.numero_piece;
  END IF;
  IF NEW.numero_ecriture IS NULL OR NEW.numero_ecriture = '' THEN
    NEW.numero_ecriture := 'ECR-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12);
  END IF;
  IF NEW.numero_piece IS NULL THEN
    NEW.numero_piece := NEW.numero_ecriture;
  END IF;
  IF NEW.tiers_concerne IS NOT NULL AND (NEW.tiers_nom IS NULL OR NEW.tiers_nom = '') THEN
    NEW.tiers_nom := NEW.tiers_concerne;
  END IF;
  IF NEW.tiers_nom IS NOT NULL AND (NEW.tiers_concerne IS NULL OR NEW.tiers_concerne = '') THEN
    NEW.tiers_concerne := NEW.tiers_nom;
  END IF;
  IF NEW.date_operation IS NOT NULL AND NEW.date_ecriture IS NULL THEN
    NEW.date_ecriture := NEW.date_operation;
  END IF;
  IF NEW.date_ecriture IS NOT NULL AND NEW.date_operation IS NULL THEN
    NEW.date_operation := NEW.date_ecriture;
  END IF;
  IF NEW.mode_reglement IS NOT NULL AND (NEW.mode_paiement IS NULL OR NEW.mode_paiement = '') THEN
    NEW.mode_paiement := NEW.mode_reglement;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_jbf_compta_noms ON public.comptabilite_ecritures;
CREATE TRIGGER trg_jbf_compta_noms
  BEFORE INSERT OR UPDATE ON public.comptabilite_ecritures
  FOR EACH ROW EXECUTE FUNCTION public.jbf_compta_noms_application();

-- Ressources membres
CREATE TABLE IF NOT EXISTS public.ressources_hse (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  titre TEXT NOT NULL,
  categorie TEXT NOT NULL DEFAULT 'HSE & Sécurité',
  section_id INTEGER DEFAULT 0,
  section_nom TEXT DEFAULT 'Tous Services',
  description TEXT,
  fichier_url TEXT,
  type_fichier TEXT DEFAULT 'PDF',
  taille TEXT DEFAULT '2.5 MB',
  publie BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Candidatures publiques
CREATE TABLE IF NOT EXISTS public.candidatures (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  nom_complet TEXT NOT NULL,
  email TEXT NOT NULL,
  telephone TEXT NOT NULL,
  province_residence TEXT,
  province TEXT,
  domaine_expertise TEXT,
  annees_experience INTEGER DEFAULT 0,
  cv_url TEXT,
  diplomes_attestations_urls JSONB DEFAULT '[]'::JSONB,
  commentaires_recruteur TEXT,
  statut TEXT DEFAULT 'en_attente',
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.candidatures ADD COLUMN IF NOT EXISTS province_residence TEXT;
ALTER TABLE public.candidatures ADD COLUMN IF NOT EXISTS province TEXT;
ALTER TABLE public.candidatures ADD COLUMN IF NOT EXISTS domaine_expertise TEXT;
ALTER TABLE public.candidatures ADD COLUMN IF NOT EXISTS cv_url TEXT;
ALTER TABLE public.candidatures ADD COLUMN IF NOT EXISTS diplomes_attestations_urls JSONB DEFAULT '[]'::JSONB;
ALTER TABLE public.candidatures ADD COLUMN IF NOT EXISTS commentaires_recruteur TEXT;

-- Articles CMS
CREATE TABLE IF NOT EXISTS public.articles_blog (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  titre TEXT NOT NULL,
  categorie TEXT,
  contenu TEXT NOT NULL,
  image_url TEXT,
  video_url TEXT,
  statut TEXT DEFAULT 'publie',
  date_publication TIMESTAMPTZ DEFAULT NOW(),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Notifications envoyées depuis l'admin
CREATE TABLE IF NOT EXISTS public.notifications_diffusees (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  titre TEXT NOT NULL,
  message TEXT NOT NULL,
  cible_type TEXT NOT NULL DEFAULT 'tous',
  province_cible TEXT,
  canal TEXT NOT NULL DEFAULT 'in_app',
  est_envoyee BOOLEAN DEFAULT FALSE,
  total_destinataires INTEGER DEFAULT 0,
  cree_par UUID,
  date_envoi TIMESTAMPTZ DEFAULT NOW()
);

-- Clés déjà lues par le site, les devis, les factures et le QR de présence
INSERT INTO public.config_cles_api (cle_nom, cle_valeur, description)
VALUES
  ('entreprise_nom', 'JBF Service', 'Nom affiché en tête des devis et des factures'),
  ('entreprise_logo', '', 'Adresse du logo de l''établissement'),
  ('entreprise_documents_json', '[]', 'Documents de l''entreprise, liste JSON'),
  ('pointage_qr_token', '', 'Jeton du QR de présence en cours'),
  ('pointage_qr_until', '0', 'Expiration du QR, millisecondes epoch')
ON CONFLICT (cle_nom) DO NOTHING;

CREATE INDEX IF NOT EXISTS idx_audit_action_date
  ON public.audit_logs (action, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_pointages_qr
  ON public.pointages (ip_address);

-- Accès utilisé par le site statique et les applications (clé anon)
ALTER TABLE public.devis_membres ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comptabilite_ecritures ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ressources_hse ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.candidatures ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.articles_blog ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications_diffusees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.config_cles_api ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  cible text;
BEGIN
  FOREACH cible IN ARRAY ARRAY[
    'profiles',
    'config_cles_api',
    'devis_membres',
    'comptabilite_ecritures',
    'ressources_hse',
    'candidatures',
    'articles_blog',
    'notifications_diffusees',
    'audit_logs',
    'factures',
    'pointages',
    'demandes_devis',
    'demandes_conges',
    'missions',
    'messages_chat'
  ]
  LOOP
    IF to_regclass('public.' || cible) IS NULL THEN
      CONTINUE;
    END IF;
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', 'Allow public on ' || cible, cible);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR ALL USING (true) WITH CHECK (true)',
      'Allow public on ' || cible,
      cible
    );
  END LOOP;
END $$;

GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

DO $$
DECLARE
  cible text;
BEGIN
  FOREACH cible IN ARRAY ARRAY[
    'profiles', 'admin_accounts', 'config_cles_api', 'devis_membres',
    'comptabilite_ecritures', 'ressources_hse', 'candidatures', 'articles_blog',
    'notifications_diffusees', 'audit_logs', 'factures', 'pointages',
    'demandes_devis', 'demandes_conges', 'missions', 'messages_chat',
    'tickets_support', 'avis_clients', 'blog_posts', 'actualites',
    'gallery_images', 'galerie_items', 'documents_registry'
  ]
  LOOP
    IF to_regclass('public.' || cible) IS NOT NULL THEN
      EXECUTE format(
        'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.%I TO anon, authenticated, service_role',
        cible
      );
    END IF;
  END LOOP;
END $$;

NOTIFY pgrst, 'reload schema';
