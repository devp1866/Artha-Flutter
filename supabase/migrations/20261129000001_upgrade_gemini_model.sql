-- Upgrade default Gemini model away from deprecated gemini-2.5-flash
-- to the current Interactions API generation (gemini-4-hydrogen).

INSERT INTO public.app_config (id, monetization_enabled, gemini_model)
VALUES (TRUE, FALSE, 'gemini-4-hydrogen')
ON CONFLICT (id) DO UPDATE
SET gemini_model = 'gemini-4-hydrogen';
