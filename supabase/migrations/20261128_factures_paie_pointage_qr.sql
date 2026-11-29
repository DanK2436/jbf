-- Factures (désignation / lignes), fiches de paie mensuelles, jetons QR de pointage.
-- À APPLIQUER MANUELLEMENT. Non exécuté sur le projet live par cet agent.
-- Dépend de public.jbf_is_staff() (migration 20261128_jwt_rls_own_rows.sql).

-- ---------------------------------------------------------------------------
-- 1. Factures : champs de justification + lignes
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.factures') IS NULL THEN
    RAISE NOTICE 'Table factures absente.';
  ELSE
    ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS designation TEXT;
    ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS client_entreprise TEXT;
    ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS client_adresse TEXT;
    ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS client_nif TEXT;
    ALTER TABLE public.factures ADD COLUMN IF NOT EXISTS client_email TEXT;
  END IF;
END
$$;

CREATE TABLE IF NOT EXISTS public.facture_lignes (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  facture_id UUID NOT NULL REFERENCES public.factures(id) ON DELETE CASCADE,
  designation TEXT NOT NULL,
  quantite NUMERIC(14, 3) NOT NULL DEFAULT 1,
  prix_unitaire NUMERIC(14, 2) NOT NULL DEFAULT 0,
  montant_ht NUMERIC(14, 2) NOT NULL DEFAULT 0,
  ordre INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_facture_lignes_facture ON public.facture_lignes(facture_id);

ALTER TABLE public.facture_lignes ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.facture_lignes TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.facture_lignes TO authenticated;

DROP POLICY IF EXISTS "Lecture lignes facture" ON public.facture_lignes;
CREATE POLICY "Lecture lignes facture"
  ON public.facture_lignes FOR SELECT TO authenticated
  USING (
    public.jbf_is_staff()
    OR EXISTS (
      SELECT 1 FROM public.factures f
      WHERE f.id = facture_lignes.facture_id
        AND (
          f.client_id = auth.uid()::text
          OR f.client_id IN (
            SELECT p.id::text FROM public.profiles p
            WHERE p.id = auth.uid() OR p.user_id = auth.uid()
          )
        )
    )
  );

DROP POLICY IF EXISTS "Staff gere lignes facture" ON public.facture_lignes;
CREATE POLICY "Staff gere lignes facture"
  ON public.facture_lignes FOR ALL TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- ---------------------------------------------------------------------------
-- 2. Fiches de paie (émises à partir des salaires déjà enregistrés)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.fiches_paie (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  membre_id UUID,
  matricule TEXT,
  agent_nom TEXT NOT NULL,
  poste TEXT,
  periode_annee INTEGER NOT NULL,
  periode_mois INTEGER NOT NULL CHECK (periode_mois BETWEEN 1 AND 12),
  salaire_brut NUMERIC(14, 2) NOT NULL DEFAULT 0,
  retenue_inss NUMERIC(14, 2),
  retenue_iprf NUMERIC(14, 2),
  autres_retenues NUMERIC(14, 2),
  net_a_payer NUMERIC(14, 2) NOT NULL DEFAULT 0,
  devise TEXT NOT NULL DEFAULT 'USD',
  emitted_at TIMESTAMPTZ DEFAULT NOW(),
  emitted_by UUID,
  UNIQUE (membre_id, periode_annee, periode_mois)
);

CREATE INDEX IF NOT EXISTS idx_fiches_paie_membre ON public.fiches_paie(membre_id, periode_annee, periode_mois);

ALTER TABLE public.fiches_paie ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.fiches_paie TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.fiches_paie TO authenticated;

DROP POLICY IF EXISTS "Lecture fiches paie propres ou staff" ON public.fiches_paie;
CREATE POLICY "Lecture fiches paie propres ou staff"
  ON public.fiches_paie FOR SELECT TO authenticated
  USING (
    public.jbf_is_staff()
    OR membre_id = auth.uid()
    OR membre_id IN (SELECT p.id FROM public.profiles p WHERE p.user_id = auth.uid())
  );

DROP POLICY IF EXISTS "Staff emet fiches paie" ON public.fiches_paie;
CREATE POLICY "Staff emet fiches paie"
  ON public.fiches_paie FOR ALL TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- ---------------------------------------------------------------------------
-- 3. Jetons QR de pointage (courte durée, usage unique)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.pointage_qr_tokens (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  token TEXT UNIQUE NOT NULL,
  issued_by UUID,
  expires_at TIMESTAMPTZ NOT NULL,
  used_at TIMESTAMPTZ,
  used_by UUID,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_pointage_qr_token ON public.pointage_qr_tokens(token);
CREATE INDEX IF NOT EXISTS idx_pointage_qr_expires ON public.pointage_qr_tokens(expires_at);

ALTER TABLE public.pointage_qr_tokens ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ON public.pointage_qr_tokens TO authenticated;

DROP POLICY IF EXISTS "Staff gere jetons pointage" ON public.pointage_qr_tokens;
CREATE POLICY "Staff gere jetons pointage"
  ON public.pointage_qr_tokens FOR ALL TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- Colonnes d'audit sur pointages (sans inventer GPS / heures)
DO $$
BEGIN
  IF to_regclass('public.pointages') IS NOT NULL THEN
    ALTER TABLE public.pointages ADD COLUMN IF NOT EXISTS source TEXT;
    ALTER TABLE public.pointages ADD COLUMN IF NOT EXISTS qr_token_id UUID;
    ALTER TABLE public.pointages ALTER COLUMN heures_normales DROP DEFAULT;
    ALTER TABLE public.pointages ALTER COLUMN heures_supplementaires DROP DEFAULT;
  END IF;
END
$$;

CREATE OR REPLACE FUNCTION public.valider_pointage_qr(p_token text, p_type text DEFAULT 'entree')
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_tok public.pointage_qr_tokens%ROWTYPE;
  v_nom text;
  v_mat text;
  v_pid uuid;
  v_type text;
  v_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_signed_in');
  END IF;

  v_type := lower(coalesce(nullif(trim(p_type), ''), 'entree'));
  IF v_type NOT IN ('entree', 'sortie') THEN
    v_type := 'entree';
  END IF;

  IF p_token IS NULL OR length(trim(p_token)) < 16 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid');
  END IF;

  SELECT * INTO v_tok
  FROM public.pointage_qr_tokens
  WHERE token = trim(p_token)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid');
  END IF;

  IF v_tok.used_at IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'already_used');
  END IF;

  IF v_tok.expires_at <= NOW() THEN
    RETURN jsonb_build_object('ok', false, 'error', 'expired');
  END IF;

  SELECT coalesce(p.full_name, p.nom_complet, p.nom, p.email, 'Collaborateur'),
         p.matricule,
         p.id
    INTO v_nom, v_mat, v_pid
  FROM public.profiles p
  WHERE p.id = v_uid OR p.user_id = v_uid
  LIMIT 1;

  IF v_pid IS NULL THEN
    v_pid := v_uid;
    v_nom := 'Collaborateur';
  END IF;

  INSERT INTO public.pointages (
    agent_id, agent_nom, matricule, type_pointage, date_heure, source, qr_token_id, statut_validation
  ) VALUES (
    v_uid::text, v_nom, v_mat, v_type, NOW(), 'qr', v_tok.id, 'valide'
  ) RETURNING id INTO v_id;

  UPDATE public.pointage_qr_tokens
  SET used_at = NOW(), used_by = v_uid
  WHERE id = v_tok.id;

  RETURN jsonb_build_object('ok', true, 'pointage_id', v_id, 'type', v_type);
END
$$;

REVOKE ALL ON FUNCTION public.valider_pointage_qr(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.valider_pointage_qr(text, text) TO authenticated;
