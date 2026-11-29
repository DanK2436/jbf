-- Connexion CMS public + lecture des demandes de devis.
-- À APPLIQUER MANUELLEMENT. Non exécuté sur le projet live par cet agent.
-- Hypothèse : les apps Flutter et l'espace client web envoient désormais le JWT Auth
-- (Authorization: Bearer <access_token>) pour les appels PostgREST, pas seulement la clé anon.

-- Rôles staff réellement stockés dans profiles.role (FR/EN, super, sous, direction, admin, général).
CREATE OR REPLACE FUNCTION public.jbf_is_staff()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
      AND lower(replace(coalesce(p.role, ''), 'é', 'e')) ~ '(admin|direction|super|general|sous)'
  );
$$;

REVOKE ALL ON FUNCTION public.jbf_is_staff() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.jbf_is_staff() TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 1. config_cles_api : lecture publique (interrupteurs CMS du site).
--    Écriture réservée aux comptes staff authentifiés (JWT).
--    On SUPPRIME la politique "Allow public … FOR ALL" qui recouvrait les
--    politiques plus strictes.
-- ---------------------------------------------------------------------------
ALTER TABLE public.config_cles_api ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON public.config_cles_api TO anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.config_cles_api FROM anon;
GRANT INSERT, UPDATE, DELETE ON public.config_cles_api TO authenticated;

DROP POLICY IF EXISTS "Allow public on config_cles_api" ON public.config_cles_api;
DROP POLICY IF EXISTS "Lecture publique de config_cles_api" ON public.config_cles_api;
CREATE POLICY "Lecture publique de config_cles_api"
  ON public.config_cles_api
  FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Ecriture admin/direction de config_cles_api" ON public.config_cles_api;
CREATE POLICY "Ecriture admin/direction de config_cles_api"
  ON public.config_cles_api
  FOR INSERT
  TO authenticated
  WITH CHECK (public.jbf_is_staff());

DROP POLICY IF EXISTS "Mise a jour admin/direction de config_cles_api" ON public.config_cles_api;
CREATE POLICY "Mise a jour admin/direction de config_cles_api"
  ON public.config_cles_api
  FOR UPDATE
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

DROP POLICY IF EXISTS "Suppression admin de config_cles_api" ON public.config_cles_api;
CREATE POLICY "Suppression admin de config_cles_api"
  ON public.config_cles_api
  FOR DELETE
  TO authenticated
  USING (public.jbf_is_staff());

-- ---------------------------------------------------------------------------
-- 2. demandes_devis : insertion publique (Contact / devis).
--    Lecture : l'auteur authentifié voit ses lignes ; le staff voit tout.
-- ---------------------------------------------------------------------------
ALTER TABLE public.demandes_devis ENABLE ROW LEVEL SECURITY;

GRANT INSERT ON public.demandes_devis TO anon, authenticated;
GRANT SELECT, UPDATE, DELETE ON public.demandes_devis TO authenticated;

DROP POLICY IF EXISTS "Insertion publique des devis" ON public.demandes_devis;
CREATE POLICY "Insertion publique des devis"
  ON public.demandes_devis
  FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Lecture des devis par auteur ou admin" ON public.demandes_devis;
CREATE POLICY "Lecture des devis par auteur ou admin"
  ON public.demandes_devis
  FOR SELECT
  TO authenticated
  USING (
    auth.uid() = client_id
    OR public.jbf_is_staff()
  );

DROP POLICY IF EXISTS "Mise a jour des devis par admin" ON public.demandes_devis;
CREATE POLICY "Mise a jour des devis par admin"
  ON public.demandes_devis
  FOR UPDATE
  TO authenticated
  USING (public.jbf_is_staff() OR auth.uid() = client_id)
  WITH CHECK (public.jbf_is_staff() OR auth.uid() = client_id);

DROP POLICY IF EXISTS "Suppression des devis par auteur ou admin" ON public.demandes_devis;
CREATE POLICY "Suppression des devis par auteur ou admin"
  ON public.demandes_devis
  FOR DELETE
  TO authenticated
  USING (public.jbf_is_staff() OR auth.uid() = client_id);
