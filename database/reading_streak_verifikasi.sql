-- Hanya membaca metadata dan jumlah baris, tidak mengubah data.
-- Jalankan setelah migration reading_streak.sql berhasil.
SELECT t.tgname AS nama_trigger, t.tgenabled AS status,
       pg_get_triggerdef(t.oid) AS definisi
FROM pg_trigger t
WHERE t.tgrelid = 'public.progres_membaca'::regclass AND NOT t.tgisinternal
ORDER BY t.tgname;

SELECT c.relrowsecurity AS rls_aktif
FROM pg_class c
WHERE c.oid = 'public.aktivitas_membaca_harian'::regclass;

SELECT policyname, roles, cmd, qual
FROM pg_policies
WHERE schemaname = 'public' AND tablename = 'aktivitas_membaca_harian';

SELECT has_table_privilege('authenticated', 'public.aktivitas_membaca_harian', 'SELECT') AS boleh_baca,
       has_table_privilege('authenticated', 'public.aktivitas_membaca_harian', 'INSERT') AS boleh_insert,
       has_table_privilege('authenticated', 'public.aktivitas_membaca_harian', 'UPDATE') AS boleh_update,
       has_table_privilege('authenticated', 'public.aktivitas_membaca_harian', 'DELETE') AS boleh_delete,
       has_function_privilege('authenticated', 'public.ambil_aktivitas_streak_membaca(bigint)', 'EXECUTE') AS boleh_rpc,
       has_function_privilege('anon', 'public.ambil_aktivitas_streak_membaca(bigint)', 'EXECUTE') AS anon_boleh_rpc;

SELECT count(*) AS jumlah_aktivitas_tercatat FROM public.aktivitas_membaca_harian;
