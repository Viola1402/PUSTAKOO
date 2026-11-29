<?php
/**
 * Pustakoo — REST API Poin & Penukaran Poin (PHP Native + MySQL).
 *
 * Endpoint (dipanggil dari aplikasi mobile, sesi login orang tua):
 *   GET  api_poin.php?aksi=katalog&anak_id=1
 *   GET  api_poin.php?aksi=riwayat&anak_id=1&filter=semua|masuk|terpakai
 *   POST api_poin.php?aksi=tukar           body: {"anak_id":1,"buku_id":3}
 *   POST api_poin.php?aksi=profil          body: {"anak_id":1}
 *
 * Autentikasi memakai sesi PHP yang sudah dibuat fitur login Pustakoo.
 * Semua query memakai prepared statement dan memeriksa bahwa profil anak
 * benar-benar milik orang tua yang sedang login.
 *
 * Catatan: aplikasi Flutter saat ini membaca Supabase. File ini adalah
 * referensi backend MySQL sesuai `database/pustakoo.sql` dan tidak diimpor
 * oleh kode Dart.
 */

declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff');

if (session_status() === PHP_SESSION_NONE) {
    session_start();
}

// ---------------------------------------------------------------------------
// Koneksi database. Sesuaikan lewat environment variable saat deploy.
// ---------------------------------------------------------------------------
function koneksi(): PDO
{
    static $pdo = null;

    if ($pdo instanceof PDO) {
        return $pdo;
    }

    $dsn = getenv('PUSTAKOO_DSN') ?: 'mysql:host=127.0.0.1;dbname=pustakoo;charset=utf8mb4';
    $pengguna = getenv('PUSTAKOO_DB_USER') ?: 'root';
    $sandi = getenv('PUSTAKOO_DB_PASS') ?: '';

    $pdo = new PDO($dsn, $pengguna, $sandi, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);

    return $pdo;
}

function kirim(int $kode, array $data): never
{
    http_response_code($kode);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function galat(int $kode, string $pesan): never
{
    kirim($kode, ['sukses' => false, 'pesan' => $pesan]);
}

function masukan(): array
{
    $mentah = file_get_contents('php://input') ?: '';
    $json = json_decode($mentah, true);

    if (is_array($json)) {
        return $json;
    }

    return $_POST;
}

function idPengguna(): int
{
    $id = $_SESSION['pengguna_id'] ?? null;

    if (!is_numeric($id)) {
        galat(401, 'Sesi login tidak ditemukan. Silakan login ulang.');
    }

    return (int) $id;
}

/**
 * Memastikan anak milik orang tua yang login, lalu mengembalikan barisnya.
 */
function anakMilik(PDO $pdo, int $anakId, int $penggunaId): array
{
    $stmt = $pdo->prepare(
        'SELECT id, nama_panggilan, nama_orang_tua, poin
           FROM anak
          WHERE id = :anak_id AND pengguna_id = :pengguna_id
          LIMIT 1'
    );
    $stmt->execute([':anak_id' => $anakId, ':pengguna_id' => $penggunaId]);

    $anak = $stmt->fetch();

    if (!$anak) {
        galat(404, 'Profil anak tidak ditemukan pada akun ini.');
    }

    return $anak;
}

function anakIdDari(array $masukan): int
{
    $id = $masukan['anak_id'] ?? $_GET['anak_id'] ?? null;

    if (!is_numeric($id) || (int) $id <= 0) {
        galat(422, 'Parameter anak_id wajib diisi.');
    }

    return (int) $id;
}

$pdo = koneksi();
$penggunaId = idPengguna();
$aksi = $_GET['aksi'] ?? '';

try {
    switch ($aksi) {
        case 'profil':
            $anak = anakMilik($pdo, anakIdDari(masukan()), $penggunaId);

            $total = $pdo->prepare(
                "SELECT
                    COALESCE(SUM(CASE WHEN jumlah_poin > 0 THEN jumlah_poin END), 0) AS masuk,
                    COALESCE(SUM(CASE WHEN jumlah_poin < 0 THEN -jumlah_poin END), 0) AS terpakai
                   FROM transaksi_poin
                  WHERE anak_id = :anak_id"
            );
            $total->execute([':anak_id' => $anak['id']]);
            $ringkasan = $total->fetch();

            kirim(200, [
                'sukses' => true,
                'data' => [
                    'anak' => [
                        'id' => (int) $anak['id'],
                        'nama_panggilan' => $anak['nama_panggilan'],
                        'nama_orang_tua' => $anak['nama_orang_tua'],
                        'poin' => (int) $anak['poin'],
                    ],
                    'poin_masuk' => (int) $ringkasan['masuk'],
                    'poin_terpakai' => (int) $ringkasan['terpakai'],
                ],
            ]);

        case 'riwayat':
            $anak = anakMilik($pdo, anakIdDari(masukan()), $penggunaId);
            $filter = $_GET['filter'] ?? 'semua';

            $sql = 'SELECT id, jumlah_poin, jenis, keterangan, tanggal_transaksi
                      FROM transaksi_poin
                     WHERE anak_id = :anak_id';

            if ($filter === 'masuk') {
                $sql .= ' AND jumlah_poin >= 0';
            } elseif ($filter === 'terpakai') {
                $sql .= ' AND jumlah_poin < 0';
            }

            $sql .= ' ORDER BY tanggal_transaksi DESC, id DESC LIMIT 200';

            $stmt = $pdo->prepare($sql);
            $stmt->execute([':anak_id' => $anak['id']]);

            $riwayat = array_map(static function (array $baris): array {
                return [
                    'id' => (int) $baris['id'],
                    'jumlah_poin' => (int) $baris['jumlah_poin'],
                    'jenis' => $baris['jenis'],
                    'keterangan' => $baris['keterangan'],
                    'tanggal_transaksi' => $baris['tanggal_transaksi'],
                ];
            }, $stmt->fetchAll());

            kirim(200, ['sukses' => true, 'data' => $riwayat]);

        case 'katalog':
            $anak = anakMilik($pdo, anakIdDari(masukan()), $penggunaId);

            $stmt = $pdo->prepare(
                "SELECT b.id, b.judul, b.tingkat_membaca, b.gambar_sampul,
                        b.harga_poin, k.nama AS kategori,
                        (bt.id IS NOT NULL) AS sudah_terbuka
                   FROM buku b
              LEFT JOIN kategori k ON k.id = b.kategori_id
              LEFT JOIN buku_terbuka bt
                     ON bt.buku_id = b.id AND bt.anak_id = :anak_id
                  WHERE b.status = 'diterbitkan'
               ORDER BY b.judul"
            );
            $stmt->execute([':anak_id' => $anak['id']]);

            $katalog = array_map(static function (array $baris): array {
                return [
                    'id' => (int) $baris['id'],
                    'judul' => $baris['judul'],
                    'tingkat_membaca' => $baris['tingkat_membaca'],
                    'gambar_sampul' => $baris['gambar_sampul'],
                    'harga_poin' => (int) $baris['harga_poin'],
                    'kategori' => $baris['kategori'],
                    'sudah_terbuka' => (bool) $baris['sudah_terbuka'],
                ];
            }, $stmt->fetchAll());

            kirim(200, ['sukses' => true, 'data' => $katalog]);

        case 'tukar':
            if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
                galat(405, 'Gunakan metode POST untuk menukar poin.');
            }

            $masukan = masukan();
            $anakId = anakIdDari($masukan);
            $bukuId = $masukan['buku_id'] ?? null;

            if (!is_numeric($bukuId) || (int) $bukuId <= 0) {
                galat(422, 'Parameter buku_id wajib diisi.');
            }

            $bukuId = (int) $bukuId;

            $pdo->beginTransaction();

            // Kunci baris anak agar dua permintaan tidak memakai saldo yang sama.
            $stmt = $pdo->prepare(
                'SELECT id, nama_panggilan, nama_orang_tua, poin
                   FROM anak
                  WHERE id = :anak_id AND pengguna_id = :pengguna_id
                  FOR UPDATE'
            );
            $stmt->execute([':anak_id' => $anakId, ':pengguna_id' => $penggunaId]);
            $anak = $stmt->fetch();

            if (!$anak) {
                $pdo->rollBack();
                galat(404, 'Profil anak tidak ditemukan pada akun ini.');
            }

            $stmt = $pdo->prepare(
                "SELECT id, judul, harga_poin
                   FROM buku
                  WHERE id = :buku_id AND status = 'diterbitkan'
                  LIMIT 1"
            );
            $stmt->execute([':buku_id' => $bukuId]);
            $buku = $stmt->fetch();

            if (!$buku) {
                $pdo->rollBack();
                galat(404, 'Cerita tidak ditemukan atau belum diterbitkan.');
            }

            $stmt = $pdo->prepare(
                'SELECT id FROM buku_terbuka
                  WHERE anak_id = :anak_id AND buku_id = :buku_id LIMIT 1'
            );
            $stmt->execute([':anak_id' => $anakId, ':buku_id' => $bukuId]);

            if ($stmt->fetch()) {
                $pdo->commit();
                kirim(200, [
                    'sukses' => true,
                    'pesan' => 'Cerita ini sudah terbuka.',
                    'data' => [
                        'poin' => (int) $anak['poin'],
                        'sudah_terbuka' => true,
                    ],
                ]);
            }

            $harga = (int) $buku['harga_poin'];

            if ((int) $anak['poin'] < $harga) {
                $pdo->rollBack();
                kirim(409, [
                    'sukses' => false,
                    'pesan' => 'Poin belum cukup.',
                    'data' => [
                        'poin' => (int) $anak['poin'],
                        'harga' => $harga,
                        'kurang' => $harga - (int) $anak['poin'],
                    ],
                ]);
            }

            $stmt = $pdo->prepare(
                'INSERT INTO buku_terbuka (anak_id, buku_id) VALUES (:anak_id, :buku_id)'
            );
            $stmt->execute([':anak_id' => $anakId, ':buku_id' => $bukuId]);

            $stmt = $pdo->prepare(
                'UPDATE anak SET poin = poin - :harga WHERE id = :anak_id'
            );
            $stmt->execute([':harga' => $harga, ':anak_id' => $anakId]);

            $keterangan = 'Membuka cerita ' . $buku['judul'] . ' · buku:' . $bukuId;

            $stmt = $pdo->prepare(
                "INSERT INTO transaksi_poin
                    (anak_id, jumlah_poin, jenis, keterangan, tanggal_transaksi)
                 VALUES
                    (:anak_id, :jumlah, 'penukaran_buku', :keterangan, NOW())"
            );
            $stmt->execute([
                ':anak_id' => $anakId,
                ':jumlah' => -$harga,
                ':keterangan' => $keterangan,
            ]);

            $pdo->commit();

            kirim(200, [
                'sukses' => true,
                'pesan' => 'Cerita berhasil dibuka.',
                'data' => [
                    'poin' => (int) $anak['poin'] - $harga,
                    'buku_id' => $bukuId,
                    'sudah_terbuka' => true,
                ],
            ]);

        default:
            galat(404, 'Aksi tidak dikenal. Gunakan profil, riwayat, katalog, atau tukar.');
    }
} catch (PDOException $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }

    error_log('[api_poin] ' . $e->getMessage());
    galat(500, 'Terjadi kesalahan pada server.');
}
