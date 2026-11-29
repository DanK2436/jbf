-- Politiques RLS complémentaires (avis, candidatures, missions, chat, pointages, congés, FAQ).
-- À APPLIQUER MANUELLEMENT. Non exécuté sur le projet live par cet agent.
-- Hypothèse : les apps envoient le JWT Auth. jbf_is_staff() est créé dans
-- 20261128_cms_config_and_devis_select.sql (réaffirmé ici si besoin).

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

-- Avis clients : insertion ouverte (formulaire public) ; lecture publique des avis approuvés ;
-- l'auteur authentifié et le staff voient / gèrent le reste.
ALTER TABLE public.avis_clients ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.avis_clients TO anon, authenticated;
GRANT UPDATE, DELETE ON public.avis_clients TO authenticated;

DROP POLICY IF EXISTS "Allow public on avis_clients" ON public.avis_clients;
DROP POLICY IF EXISTS "Lecture avis approuves ou propres" ON public.avis_clients;
CREATE POLICY "Lecture avis approuves ou propres"
  ON public.avis_clients
  FOR SELECT
  USING (
    approuve = true
    OR public.jbf_is_staff()
  );

DROP POLICY IF EXISTS "Insertion publique des avis" ON public.avis_clients;
CREATE POLICY "Insertion publique des avis"
  ON public.avis_clients
  FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Gestion staff des avis" ON public.avis_clients;
CREATE POLICY "Gestion staff des avis"
  ON public.avis_clients
  FOR ALL
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- Candidatures : dépôt public ; lecture staff uniquement.
ALTER TABLE public.candidatures ENABLE ROW LEVEL SECURITY;
GRANT INSERT ON public.candidatures TO anon, authenticated;
GRANT SELECT, UPDATE, DELETE ON public.candidatures TO authenticated;

DROP POLICY IF EXISTS "Allow public on candidatures" ON public.candidatures;
DROP POLICY IF EXISTS "Insertion publique des candidatures" ON public.candidatures;
CREATE POLICY "Insertion publique des candidatures"
  ON public.candidatures
  FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Staff lit les candidatures" ON public.candidatures;
CREATE POLICY "Staff lit les candidatures"
  ON public.candidatures
  FOR SELECT
  TO authenticated
  USING (public.jbf_is_staff());

DROP POLICY IF EXISTS "Staff gere les candidatures" ON public.candidatures;
CREATE POLICY "Staff gere les candidatures"
  ON public.candidatures
  FOR ALL
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- Missions : staff tout ; client ses missions ; membre celles qui lui sont assignées.
ALTER TABLE public.missions ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.missions TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.missions TO authenticated;

DROP POLICY IF EXISTS "Allow public on missions" ON public.missions;
DROP POLICY IF EXISTS "Lecture missions propres ou staff" ON public.missions;
CREATE POLICY "Lecture missions propres ou staff"
  ON public.missions
  FOR SELECT
  TO authenticated
  USING (
    public.jbf_is_staff()
    OR auth.uid()::text = client_id::text
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
        AND (
          coalesce(p.full_name, p.nom_complet, '') = coalesce(missions.responsable_jbf, '')
          OR (p.full_name IS NOT NULL AND p.full_name = ANY(coalesce(missions.agents_assignes, ARRAY[]::text[])))
          OR (p.nom_complet IS NOT NULL AND p.nom_complet = ANY(coalesce(missions.agents_assignes, ARRAY[]::text[])))
          OR (p.matricule IS NOT NULL AND p.matricule = ANY(coalesce(missions.agents_assignes, ARRAY[]::text[])))
          OR auth.uid()::text = ANY(coalesce(missions.agents_assignes, ARRAY[]::text[]))
        )
    )
  );

DROP POLICY IF EXISTS "Staff gere les missions" ON public.missions;
CREATE POLICY "Staff gere les missions"
  ON public.missions
  FOR ALL
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- Messages chat : staff ; auteur ; canal client_<uid> ; canaux internes membres.
ALTER TABLE public.messages_chat ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.messages_chat TO authenticated;
GRANT UPDATE, DELETE ON public.messages_chat TO authenticated;

DROP POLICY IF EXISTS "Allow public on messages_chat" ON public.messages_chat;
DROP POLICY IF EXISTS "Lecture messages concernes" ON public.messages_chat;
CREATE POLICY "Lecture messages concernes"
  ON public.messages_chat
  FOR SELECT
  TO authenticated
  USING (
    public.jbf_is_staff()
    OR expediteur_id = auth.uid()::text
    OR canal_type ILIKE '%' || auth.uid()::text || '%'
    OR (
      canal_type IN ('general', 'section', 'urgence')
      AND EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
          AND lower(coalesce(p.role, '')) ~ '(membre|collaborateur)'
      )
    )
  );

DROP POLICY IF EXISTS "Insertion messages authentifies" ON public.messages_chat;
CREATE POLICY "Insertion messages authentifies"
  ON public.messages_chat
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.jbf_is_staff()
    OR expediteur_id = auth.uid()::text
  );

DROP POLICY IF EXISTS "Maj messages auteur ou staff" ON public.messages_chat;
CREATE POLICY "Maj messages auteur ou staff"
  ON public.messages_chat
  FOR UPDATE
  TO authenticated
  USING (public.jbf_is_staff() OR expediteur_id = auth.uid()::text)
  WITH CHECK (public.jbf_is_staff() OR expediteur_id = auth.uid()::text);

DROP POLICY IF EXISTS "Suppression messages auteur ou staff" ON public.messages_chat;
CREATE POLICY "Suppression messages auteur ou staff"
  ON public.messages_chat
  FOR DELETE
  TO authenticated
  USING (public.jbf_is_staff() OR expediteur_id = auth.uid()::text);

-- Pointages : le membre ne voit / n'écrit que les siens ; le staff voit tout.
ALTER TABLE public.pointages ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.pointages TO authenticated;
GRANT UPDATE, DELETE ON public.pointages TO authenticated;

DROP POLICY IF EXISTS "Allow public on pointages" ON public.pointages;
DROP POLICY IF EXISTS "Lecture pointages propres ou staff" ON public.pointages;
CREATE POLICY "Lecture pointages propres ou staff"
  ON public.pointages
  FOR SELECT
  TO authenticated
  USING (
    public.jbf_is_staff()
    OR agent_id = auth.uid()::text
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
        AND (
          (p.matricule IS NOT NULL AND p.matricule = pointages.matricule)
          OR (p.full_name IS NOT NULL AND p.full_name = pointages.agent_nom)
          OR (p.nom_complet IS NOT NULL AND p.nom_complet = pointages.agent_nom)
        )
    )
  );

DROP POLICY IF EXISTS "Insertion pointages propres ou staff" ON public.pointages;
CREATE POLICY "Insertion pointages propres ou staff"
  ON public.pointages
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.jbf_is_staff()
    OR agent_id = auth.uid()::text
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
        AND (
          (p.matricule IS NOT NULL AND p.matricule = pointages.matricule)
          OR (p.full_name IS NOT NULL AND p.full_name = pointages.agent_nom)
        )
    )
  );

DROP POLICY IF EXISTS "Staff gere les pointages" ON public.pointages;
CREATE POLICY "Staff gere les pointages"
  ON public.pointages
  FOR ALL
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- Congés : même principe (colonnes membre_id / agent_nom).
ALTER TABLE public.demandes_conges ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.demandes_conges TO authenticated;
GRANT UPDATE, DELETE ON public.demandes_conges TO authenticated;

DROP POLICY IF EXISTS "Allow public on demandes_conges" ON public.demandes_conges;
DROP POLICY IF EXISTS "Lecture conges propres ou staff" ON public.demandes_conges;
CREATE POLICY "Lecture conges propres ou staff"
  ON public.demandes_conges
  FOR SELECT
  TO authenticated
  USING (
    public.jbf_is_staff()
    OR membre_id = auth.uid()::text
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
        AND (
          (p.full_name IS NOT NULL AND p.full_name = coalesce(demandes_conges.agent_nom, demandes_conges.membre_nom))
          OR (p.nom_complet IS NOT NULL AND p.nom_complet = coalesce(demandes_conges.agent_nom, demandes_conges.membre_nom))
        )
    )
  );

DROP POLICY IF EXISTS "Insertion conges propres ou staff" ON public.demandes_conges;
CREATE POLICY "Insertion conges propres ou staff"
  ON public.demandes_conges
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.jbf_is_staff()
    OR membre_id = auth.uid()::text
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE (p.id = auth.uid() OR p.user_id = auth.uid())
        AND (
          (p.full_name IS NOT NULL AND p.full_name = coalesce(demandes_conges.agent_nom, demandes_conges.membre_nom))
        )
    )
  );

DROP POLICY IF EXISTS "Staff gere les conges" ON public.demandes_conges;
CREATE POLICY "Staff gere les conges"
  ON public.demandes_conges
  FOR ALL
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());

-- FAQ publiée lisible par tous ; écriture staff.
ALTER TABLE public.faq_items ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.faq_items TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.faq_items TO authenticated;

DROP POLICY IF EXISTS "Allow public on faq_items" ON public.faq_items;
DROP POLICY IF EXISTS "Lecture faq" ON public.faq_items;
CREATE POLICY "Lecture faq"
  ON public.faq_items
  FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Staff gere la faq" ON public.faq_items;
CREATE POLICY "Staff gere la faq"
  ON public.faq_items
  FOR ALL
  TO authenticated
  USING (public.jbf_is_staff())
  WITH CHECK (public.jbf_is_staff());
