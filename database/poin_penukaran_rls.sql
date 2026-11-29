-- =============================================================================
-- Fitur Penukaran Poin — fungsi database (Supabase / PostgreSQL)
-- =============================================================================
-- Jalankan sekali di Supabase → SQL Editor.
--
-- Skema yang diverifikasi pada proyek ini (PostgREST, 29 Nov 2026):
--   anak            : id bigint, poin integer, pengguna_id uuid
--   buku            : id bigint, harga_poin integer, status text
--   transaksi_poin  : id bigint, anak_id bigint, jumlah_poin integer,
--                     jenis text, keterangan text,
--                     tanggal_transaksi timestamptz
--   buku_terbuka    : id bigint, anak_id bigint, buku_id bigint,
--                     tanggal_dibuka timestamptz  (tabel ini SUDAH ada)
--
-- Kenapa perlu fungsi ini?
-- Aplikasi tidak lagi memotong saldo dengan `UPDATE anak SET poin = ...` dari
-- sisi klien. Bila policy RLS pada `anak` hanya mengizinkan SELECT (pola yang
-- dipakai `tambah_profil_anak` / `ubah_profil_anak`), PostgREST tidak
-- mengembalikan error — ia hanya melaporkan 0 baris berubah, sehingga saldo
-- bisa terlihat gagal padahal permintaan tidak pernah dijalankan.
--
-- Fungsi SECURITY DEFINER ini menjalankan seluruh penukaran dalam SATU
-- transaksi: potong saldo, catat riwayat, tandai cerita terbuka. Bila salah
-- satu langkah gagal, PostgreSQL membatalkan semuanya sehingga saldo poin
-- tidak mungkin setengah berubah. Klien tidak perlu izin UPDATE pada `anak`.
-- =============================================================================

create or replace function public.tukar_buku_poin(
  p_anak_id bigint,
  p_buku_id bigint
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_poin      integer;
  v_pemilik   uuid;
  v_harga     integer;
  v_judul     text;
  v_sudah     boolean;
  v_ada_tabel boolean;
begin
  -- 1. Wajib login: tanpa auth.uid() tidak ada pemilik yang bisa diverifikasi.
  if auth.uid() is null then
    raise exception 'AKSES_DITOLAK';
  end if;

  -- 2. Kunci baris anak supaya dua penukaran bersamaan tidak saling menimpa.
  select a.poin, a.pengguna_id
    into v_poin, v_pemilik
    from public.anak a
   where a.id = p_anak_id
     for update;

  if not found then
    raise exception 'PROFIL_TIDAK_DITEMUKAN';
  end if;

  -- 3. Hanya orang tua pemilik profil yang boleh menukar.
  if v_pemilik is distinct from auth.uid() then
    raise exception 'AKSES_DITOLAK';
  end if;

  -- 4. Harga cerita. Harga negatif diperlakukan sebagai 0.
  select b.harga_poin, b.judul
    into v_harga, v_judul
    from public.buku b
   where b.id = p_buku_id
     and b.status = 'diterbitkan';

  if not found then
    raise exception 'BUKU_TIDAK_DITEMUKAN';
  end if;

  v_harga := greatest(coalesce(v_harga, 0), 0);

  -- 5. Tolak penukaran ganda. `buku_terbuka` sudah ada di proyek ini; cabang
  --    riwayat transaksi hanya jaring pengaman bila tabelnya dihapus nanti.
  v_ada_tabel := to_regclass('public.buku_terbuka') is not null;

  if v_ada_tabel then
    execute
      'select exists (select 1 from public.buku_terbuka
                       where anak_id = $1 and buku_id = $2)'
      into v_sudah
      using p_anak_id, p_buku_id;
  else
    select exists (
      select 1
        from public.transaksi_poin t
       where t.anak_id = p_anak_id
         and t.jumlah_poin < 0
         and t.keterangan ~
             ('buku[[:space:]]*[:#][[:space:]]*' || p_buku_id || '([^0-9]|$)')
    )
      into v_sudah;
  end if;

  if v_sudah then
    return v_poin;
  end if;

  -- 6. Cek saldo dengan pesan yang bisa dibaca aplikasi ("POIN_KURANG:selisih").
  if v_poin < v_harga then
    raise exception 'POIN_KURANG:%', (v_harga - v_poin);
  end if;

  -- 7. Satu transaksi: potong saldo + catat riwayat.
  if v_harga > 0 then
    update public.anak
       set poin = poin - v_harga
     where id = p_anak_id
    returning poin into v_poin;

    insert into public.transaksi_poin
      (anak_id, jumlah_poin, jenis, keterangan, tanggal_transaksi)
    values
      (p_anak_id,
       -v_harga,
       'penukaran_buku',
       'Membuka cerita ' || coalesce(v_judul, '') || ' · buku:' || p_buku_id,
       now());
  end if;

  -- 8. Tandai cerita terbuka (kolom tanggal diisi eksplisit).
  if v_ada_tabel then
    insert into public.buku_terbuka (anak_id, buku_id, tanggal_dibuka)
    values (p_anak_id, p_buku_id, now())
    on conflict do nothing;
  end if;

  return v_poin;
end;
$$;

-- Hanya pengguna login yang boleh menukar; anon ditolak (auth.uid() null).
revoke all on function public.tukar_buku_poin(bigint, bigint) from public;
revoke all on function public.tukar_buku_poin(bigint, bigint) from anon;
grant execute on function public.tukar_buku_poin(bigint, bigint) to authenticated;

-- =============================================================================
-- Catatan
-- =============================================================================
-- * Aplikasi hanya memakai RPC ini. Tidak ada lagi penulisan bertahap dari
--   klien, jadi kegagalan di tengah jalan tidak bisa meninggalkan saldo
--   terpotong tanpa riwayat, atau cerita terbuka tanpa poin terpotong.
-- * Jika muncul error "Could not find the function ... tukar_buku_poin",
--   berarti fungsi belum terpasang / schema cache belum diperbarui. Jalankan
--   file ini, lalu `notify pgrst, 'reload schema';` bila perlu.
-- * Bila suatu saat `buku_terbuka` dihapus, fungsi tetap berjalan dan status
--   "Sudah Terbuka" diturunkan dari `transaksi_poin` (penanda `buku:<id>`).
