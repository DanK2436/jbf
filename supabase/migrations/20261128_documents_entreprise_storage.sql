-- Documents officiels d'entreprise (registre, statuts, attestations)
-- destinés aux pages légales publiques. Lecture publique, écriture staff uniquement.
-- Dépend de public.jbf_is_staff() (migrations CMS / JWT précédentes).
-- Non appliqué automatiquement en production.

INSERT INTO storage.buckets (id, name, public)
VALUES ('documents_entreprise', 'documents_entreprise', true)
ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public;

DROP POLICY IF EXISTS "documents_entreprise_select_public" ON storage.objects;
CREATE POLICY "documents_entreprise_select_public"
  ON storage.objects
  FOR SELECT
  TO public
  USING (bucket_id = 'documents_entreprise');

DROP POLICY IF EXISTS "documents_entreprise_insert_staff" ON storage.objects;
CREATE POLICY "documents_entreprise_insert_staff"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (bucket_id = 'documents_entreprise' AND public.jbf_is_staff());

DROP POLICY IF EXISTS "documents_entreprise_update_staff" ON storage.objects;
CREATE POLICY "documents_entreprise_update_staff"
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (bucket_id = 'documents_entreprise' AND public.jbf_is_staff())
  WITH CHECK (bucket_id = 'documents_entreprise' AND public.jbf_is_staff());

DROP POLICY IF EXISTS "documents_entreprise_delete_staff" ON storage.objects;
CREATE POLICY "documents_entreprise_delete_staff"
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (bucket_id = 'documents_entreprise' AND public.jbf_is_staff());
