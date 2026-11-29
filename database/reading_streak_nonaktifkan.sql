-- Darurat saja bila pencatatan streak membuat penyimpanan progres bermasalah.
-- Koordinasikan dengan tim. Tidak menghapus data streak, tidak menyentuh trigger misi.
BEGIN;
SET LOCAL lock_timeout = '5s';
ALTER TABLE public.progres_membaca DISABLE TRIGGER trigger_streak_membaca_harian;
COMMIT;
