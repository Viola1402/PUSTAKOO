-- Pustakoo: penambahan aktivitas membaca harian.
-- Jalankan sebagai pemilik database (SQL Editor), setelah review tim.
-- Tidak mengubah trigger misi, policy lama, atau data progres lama.
-- Tidak melakukan backfill: histori sebelum pemasangan tidak diketahui.
-- Jika salah satu DDL gagal, transaksi ini tidak boleh di-commit.
BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE TABLE public.aktivitas_membaca_harian (
    anak_id bigint NOT NULL REFERENCES public.anak(id) ON DELETE CASCADE,
    tanggal_membaca date NOT NULL,
    dibuat_pada timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (anak_id, tanggal_membaca)
);

ALTER TABLE public.aktivitas_membaca_harian ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.aktivitas_membaca_harian FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.aktivitas_membaca_harian TO authenticated;

CREATE POLICY baca_aktivitas_membaca_anak_sendiri
ON public.aktivitas_membaca_harian
FOR SELECT TO authenticated
USING (EXISTS (
    SELECT 1 FROM public.anak a
    WHERE a.id = aktivitas_membaca_harian.anak_id
      AND a.pengguna_id = (SELECT auth.uid())
));

-- Fungsi ini hanya dipanggil oleh trigger, bukan RPC publik.
-- SECURITY DEFINER diperlukan karena klien tidak diberi hak INSERT.
-- search_path dikunci dan setiap objek memakai nama schema eksplisit.
CREATE FUNCTION public.catat_aktivitas_streak_membaca()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF NEW.halaman_terakhir IS NULL OR NEW.halaman_terakhir < 1
       OR NEW.status IS NULL
       OR NEW.status NOT IN ('sedang_dibaca', 'selesai') THEN
        RETURN NEW;
    END IF;

    -- Catat hanya penyimpanan progres dari pemilik profil yang login.
    -- Perubahan administratif tanpa sesi pengguna tidak dihitung.
    IF auth.uid() IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.anak a
        WHERE a.id = NEW.anak_id AND a.pengguna_id = auth.uid()
    ) THEN
        RETURN NEW;
    END IF;

    -- Waktu server WITA, tidak mempercayai timestamp dari klien.
    INSERT INTO public.aktivitas_membaca_harian (anak_id, tanggal_membaca)
    VALUES (NEW.anak_id, (statement_timestamp() AT TIME ZONE 'Asia/Makassar')::date)
    ON CONFLICT (anak_id, tanggal_membaca) DO NOTHING;

    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.catat_aktivitas_streak_membaca() FROM PUBLIC, anon, authenticated;

-- Nama berbeda dari trigger_misi_buku_selesai; trigger lama dipertahankan.
CREATE TRIGGER trigger_streak_membaca_harian
AFTER INSERT OR UPDATE OF halaman_terakhir, status, terakhir_diperbarui
ON public.progres_membaca
FOR EACH ROW EXECUTE FUNCTION public.catat_aktivitas_streak_membaca();

-- RPC baca saja, berjalan dengan izin pemanggil dan tetap tunduk pada RLS.
-- JSON memuat tanggal acuan server dan semua tanggal aktivitas hingga hari ini.
-- Satu hasil JSON menghindari pemotongan daftar oleh batas baris API.
CREATE FUNCTION public.ambil_aktivitas_streak_membaca(p_anak_id bigint)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_hari_ini date := (statement_timestamp() AT TIME ZONE 'Asia/Makassar')::date;
    v_tanggal jsonb;
BEGIN
    IF auth.uid() IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.anak a
        WHERE a.id = p_anak_id AND a.pengguna_id = auth.uid()
    ) THEN
        RAISE EXCEPTION 'Profil anak tidak dapat diakses' USING ERRCODE = '42501';
    END IF;

    SELECT COALESCE(jsonb_agg(h.tanggal_membaca ORDER BY h.tanggal_membaca DESC), '[]'::jsonb)
    INTO v_tanggal
    FROM public.aktivitas_membaca_harian h
    WHERE h.anak_id = p_anak_id AND h.tanggal_membaca <= v_hari_ini;

    RETURN jsonb_build_object(
        'hari_ini', v_hari_ini,
        'tanggal_aktivitas', v_tanggal
    );
END;
$$;
REVOKE ALL ON FUNCTION public.ambil_aktivitas_streak_membaca(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ambil_aktivitas_streak_membaca(bigint) TO authenticated;

COMMIT;
