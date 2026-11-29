-- Alignement support + factures.
-- À APPLIQUER MANUELLEMENT. Non exécuté sur le projet live par cet agent.
-- Hypothèse : les apps envoient le JWT Auth pour PostgREST.
-- jbf_is_staff() est défini dans 20261128_cms_config_and_devis_select.sql.

ALTER TABLE public.tickets_support ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.factures ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT ON public.tickets_support TO anon, authenticated;
GRANT UPDATE ON public.tickets_support TO authenticated;
GRANT SELECT ON public.factures TO authenticated;
REVOKE SELECT ON public.factures FROM anon;

DROP POLICY IF EXISTS "Clients lisent leurs tickets" ON public.tickets_support;
CREATE POLICY "Clients lisent leurs tickets"
  ON public.tickets_support
  FOR SELECT
  TO authenticated
  USING (
    public.jbf_is_staff()
    OR auth.uid()::text = client_id::text
    OR auth.uid() IN (
      SELECT id FROM public.profiles
      WHERE lower(email) = lower(tickets_support.client_email)
    )
  );

DROP POLICY IF EXISTS "Insertion publique des tickets" ON public.tickets_support;
CREATE POLICY "Insertion publique des tickets"
  ON public.tickets_support
  FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Admins lisent et gerent les tickets" ON public.tickets_support;
CREATE POLICY "Admins lisent et gerent les tickets"
  ON public.tickets_support
  FOR UPDATE
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- Factures : le client lit les siennes ; le staff lit tout.
DROP POLICY IF EXISTS "Clients lisent leurs factures" ON public.factures;
CREATE POLICY "Clients lisent leurs factures"
  ON public.factures
  FOR SELECT
  TO authenticated
  USING (
    public.jbf_is_staff()
    OR auth.uid()::text = client_id::text
  );

DROP POLICY IF EXISTS "Admins lisent les factures" ON public.factures;
CREATE POLICY "Admins lisent les factures"
  ON public.factures
  FOR SELECT
  TO authenticated
  USING (public.jbf_is_staff());

-- On supprime d'éventuelles politiques publiques trop larges si elles existent encore.
DROP POLICY IF EXISTS "Allow public on tickets_support" ON public.tickets_support;
DROP POLICY IF EXISTS "Allow public on factures" ON public.factures;
