-- =============================================================================
-- Fitur Poin & Penukaran Poin — skema pendukung (MySQL 8+)
-- =============================================================================
-- File ini HANYA menambah objek baru. Tabel utama pada `database/pustakoo.sql`
-- (anak, buku, transaksi_poin, progres_misi, riwayat_kuis, ...) tidak diubah.
--
-- Jalankan sekali pada database Pustakoo:
--   mysql -u root -p pustakoo < database/poin_penukaran.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Kolom harga poin pada buku.
--    Lewati perintah ini bila `buku.harga_poin` sudah ada.
-- -----------------------------------------------------------------------------
-- ALTER TABLE buku
--   ADD COLUMN harga_poin INT NOT NULL DEFAULT 0 AFTER status;

-- -----------------------------------------------------------------------------
-- 2. Catatan cerita yang sudah dibuka per profil anak.
--    Satu anak hanya boleh membuka satu cerita satu kali (UNIQUE).
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS buku_terbuka (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT,
  anak_id INT UNSIGNED NOT NULL,
  buku_id INT UNSIGNED NOT NULL,
  tanggal_dibuka DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY unik_anak_buku (anak_id, buku_id),
  KEY idx_buku_terbuka_buku (buku_id),
  CONSTRAINT fk_buku_terbuka_anak
    FOREIGN KEY (anak_id) REFERENCES anak (id) ON DELETE CASCADE,
  CONSTRAINT fk_buku_terbuka_buku
    FOREIGN KEY (buku_id) REFERENCES buku (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 3. Indeks untuk riwayat poin per anak (mempercepat tab Riwayat Poin).
--    Hanya dibuat bila belum ada; aman dijalankan ulang.
-- -----------------------------------------------------------------------------
SET @ada_indeks := (
  SELECT COUNT(*)
  FROM information_schema.statistics
  WHERE table_schema = DATABASE()
    AND table_name = 'transaksi_poin'
    AND index_name = 'idx_transaksi_poin_anak_waktu'
);

SET @sql_indeks := IF(
  @ada_indeks = 0,
  'CREATE INDEX idx_transaksi_poin_anak_waktu
     ON transaksi_poin (anak_id, tanggal_transaksi)',
  'SELECT 1'
);

PREPARE perintah FROM @sql_indeks;
EXECUTE perintah;
DEALLOCATE PREPARE perintah;

-- =============================================================================
-- Catatan integrasi poin masuk
-- =============================================================================
-- Sumber poin masuk tetap ditangani alur yang sudah ada:
--   * menyelesaikan cerita  -> progres_membaca.status = 'selesai'
--   * menyelesaikan kuis    -> riwayat_kuis (nilai 100 mendapat poin)
--   * menyelesaikan misi    -> progres_misi.status = 'selesai'
-- Saat salah satu peristiwa terjadi, backend menambahkan:
--   UPDATE anak SET poin = poin + :hadiah WHERE id = :anak_id;
--   INSERT INTO transaksi_poin
--     (anak_id, jumlah_poin, jenis, keterangan, tanggal_transaksi)
--   VALUES
--     (:anak_id, :hadiah, :jenis, :keterangan, NOW());
-- Jenis yang dikenali aplikasi: 'misi', 'kuis', 'membaca', 'penukaran_buku'.
