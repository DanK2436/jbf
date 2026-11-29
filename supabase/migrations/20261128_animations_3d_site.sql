-- Clé CMS site-wide pour les animations 3D.
-- À APPLIQUER MANUELLEMENT. Non exécuté sur le projet live par cet agent.
-- Valeur par défaut : true (activé). Le code honore déjà l'absence de clé comme « activé ».

DO $$
BEGIN
  IF to_regclass('public.config_cles_api') IS NULL THEN
    RAISE NOTICE 'Table public.config_cles_api absente : clé animations_3d_site non insérée.';
    RETURN;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.config_cles_api WHERE cle_nom = 'animations_3d_site'
  ) THEN
    INSERT INTO public.config_cles_api (cle_nom, cle_valeur, description, is_active, updated_at)
    VALUES (
      'animations_3d_site',
      'true',
      'Animations 3D du site (public + espace client). false pour tout désactiver.',
      true,
      NOW()
    );
  END IF;
END
$$;
