-- Chat client : lecture du canal e-mail en plus du canal client_<uid>.
-- Stockage des pièces de candidature : bucket privé, dépôt public, lecture staff.
-- À APPLIQUER MANUELLEMENT. Non exécuté sur le projet live par cet agent.
-- Dépend de public.jbf_is_staff() (migration 20261128_jwt_rls_own_rows.sql).

-- 1) Lecture messages : le client voit aussi client_<son e-mail> (anciens fils).
DO $$
BEGIN
  IF to_regclass('public.messages_chat') IS NULL THEN
    RAISE NOTICE 'Table messages_chat absente.';
    RETURN;
  END IF;

  EXECUTE $p$
    DROP POLICY IF EXISTS "Lecture messages concernes" ON public.messages_chat;
    CREATE POLICY "Lecture messages concernes"
      ON public.messages_chat
      FOR SELECT
      TO authenticated
      USING (
        public.jbf_is_staff()
        OR expediteur_id = auth.uid()::text
        OR canal_type ILIKE '%' || auth.uid()::text || '%'
        OR canal_type = 'client_' || lower(coalesce((
          SELECT p.email FROM public.profiles p
          WHERE p.id = auth.uid() OR p.user_id = auth.uid()
          LIMIT 1
        ), ''))
        OR (
          canal_type IN ('general', 'section', 'urgence')
          AND EXISTS (
            SELECT 1 FROM public.profiles p
            WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
              AND lower(coalesce(p.role, '')) ~ '(membre|collaborateur)'
          )
        )
      );
  $p$;
END
$$;

-- 2) Bucket privé pour les CV et justificatifs de candidature.
INSERT INTO storage.buckets (id, name, public)
VALUES ('candidatures', 'candidatures', false)
ON CONFLICT (id) DO UPDATE SET public = false;

DROP POLICY IF EXISTS "candidatures_insert_public" ON storage.objects;
CREATE POLICY "candidatures_insert_public"
  ON storage.objects
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (bucket_id = 'candidatures');

DROP POLICY IF EXISTS "candidatures_select_staff" ON storage.objects;
CREATE POLICY "candidatures_select_staff"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'candidatures'
    AND public.jbf_is_staff()
  );

DROP POLICY IF EXISTS "candidatures_update_staff" ON storage.objects;
CREATE POLICY "candidatures_update_staff"
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (bucket_id = 'candidatures' AND public.jbf_is_staff())
  WITH CHECK (bucket_id = 'candidatures' AND public.jbf_is_staff());

DROP POLICY IF EXISTS "candidatures_delete_staff" ON storage.objects;
CREATE POLICY "candidatures_delete_staff"
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (bucket_id = 'candidatures' AND public.jbf_is_staff());
