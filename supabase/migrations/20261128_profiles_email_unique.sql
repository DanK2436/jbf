-- Unicité insensible à la casse de profiles.email.
-- À APPLIQUER MANUELLEMENT. Non exécuté sur le projet live par cet agent.
--
-- Précondition : il ne doit pas y avoir deux lignes avec le même lower(email).
-- Si des doublons existent déjà, l'index n'est PAS créé (NOTICE uniquement).
-- Aucune ligne n'est supprimée ni réécrite. Dédupliquer manuellement, puis relancer.

DO $$
BEGIN
  IF to_regclass('public.profiles') IS NULL THEN
    RAISE NOTICE 'Table public.profiles absente : index unique non créé.';
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'profiles_email_lower_uidx'
  ) THEN
    RAISE NOTICE 'Index profiles_email_lower_uidx déjà présent.';
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE email IS NOT NULL
    GROUP BY lower(email)
    HAVING COUNT(*) > 1
  ) THEN
    RAISE NOTICE 'Doublons d''e-mail dans public.profiles : index unique non créé. Dédupliquer manuellement puis relancer cette migration.';
    RETURN;
  END IF;

  EXECUTE 'CREATE UNIQUE INDEX profiles_email_lower_uidx ON public.profiles (lower(email))';
END
$$;
