-- Immunisation schedule — Kemenkes "imunisasi rutin lengkap", ages 0-18 months.
--
-- Source: Kementerian Kesehatan RI, Ayo Sehat — "Seputar Imunisasi" (1000 Hari
-- Pertama Kehidupan), table "Imunisasi Dasar (Bayi dan Baduta)":
--   https://ayosehat.kemkes.go.id/1000-hari-pertama-kehidupan/seputar-imunisasi
-- Cross-checked against kemkes.go.id "Berikan Anak Imunisasi Rutin Lengkap, Ini
-- Rinciannya", which gives the same ages for the antigens it lists.
--
-- Scope and two deliberate omissions, both forced by the schema:
--
-- 1. School-age (BIAS) doses are NOT here. Kemenkes specifies them by school
--    grade -- Campak-Rubela + DT at kelas 1, Td at kelas 2 and 5, HPV at kelas
--    5-6 for girls -- not by age in months. `recommended_age_months` cannot hold
--    "kelas 1" without inventing a month number, so they are left out rather
--    than guessed at. Add them only alongside a schema that can express a grade.
--
-- 2. Japanese Encephalitis IS here (month 10) but is given only in JE-endemic
--    regions. There is no region on `patients` and no conditional flag on
--    `vaccines`, so the qualifier lives in the name and every child currently
--    sees it. Families outside an endemic area will see it marked "Terlambat",
--    which is wrong for them -- fixing that properly needs a `conditional`
--    column, not a seed change.
--
-- PENDING UPDATE -- hexavalent. Kepmenkes HK.01.07/MENKES/1450/2026 (set 30 Nov
-- 2026) replaces the separate DPT-HB-Hib + IPV injections at months 2/3/4 with a
-- single hexavalent shot, rolling out nationally through 2026. The Ayo Sehat
-- table above still publishes the pentavalent schedule encoded below, and no
-- primary source yet states the hexavalent dose numbering per month. Re-derive
-- from the Kepmenkes text once published -- do NOT reconstruct it from news
-- coverage.
--
-- The growth percentile curves that used to live in this file are now in
-- growth_reference.sql, generated from the published WHO Child Growth Standards.

BEGIN;

-- The schedule as published. Everything below is driven off this list, so a
-- correction here is the only edit needed.
CREATE TEMP TABLE schedule (
  name text,
  dose_number int,
  recommended_age_months int
) ON COMMIT DROP;

INSERT INTO schedule (name, dose_number, recommended_age_months) VALUES
  ('Hepatitis B (HB-0)',                 1,  0),
  ('BCG',                                1,  1),
  ('Polio Tetes (bOPV)',                 1,  1),
  ('DPT-HB-Hib',                         1,  2),
  ('Polio Tetes (bOPV)',                 2,  2),
  ('PCV',                                1,  2),
  ('Rotavirus (RV)',                     1,  2),
  ('DPT-HB-Hib',                         2,  3),
  ('Polio Tetes (bOPV)',                 3,  3),
  ('PCV',                                2,  3),
  ('Rotavirus (RV)',                     2,  3),
  ('DPT-HB-Hib',                         3,  4),
  ('Polio Tetes (bOPV)',                 4,  4),
  ('Polio Suntik (IPV)',                 1,  4),
  ('Rotavirus (RV)',                     3,  4),
  ('Campak-Rubela (MR)',                 1,  9),
  ('Polio Suntik (IPV)',                 2,  9),
  ('Japanese Encephalitis (JE, wilayah endemis)', 1, 10),
  ('PCV',                                3, 12),
  ('DPT-HB-Hib',                         4, 18),
  ('Campak-Rubela (MR)',                 2, 18);

-- Clear out anything no longer on the schedule -- notably the placeholder
-- antigens this file used to carry (DTaP, Hib, MMR, Varicella, Hepatitis A).
-- Completions against those rows go too: `patient_vaccines.vaccine_id` has no
-- ON DELETE CASCADE, so they must be removed first, and a "completed" mark
-- against a vaccine that was never really on the schedule is not worth keeping.
DELETE FROM patient_vaccines pv
USING vaccines v
WHERE pv.vaccine_id = v.id
  AND NOT EXISTS (
    SELECT 1 FROM schedule s
    WHERE s.name = v.name AND s.dose_number = v.dose_number
  );

DELETE FROM vaccines v
WHERE NOT EXISTS (
  SELECT 1 FROM schedule s
  WHERE s.name = v.name AND s.dose_number = v.dose_number
);

-- Upsert rather than DO NOTHING, so re-running corrects a changed age in place
-- instead of silently skipping it (same convention as growth_reference.sql).
INSERT INTO vaccines (name, dose_number, recommended_age_months)
SELECT name, dose_number, recommended_age_months FROM schedule
ON CONFLICT (name, dose_number)
  DO UPDATE SET recommended_age_months = EXCLUDED.recommended_age_months;

COMMIT;
