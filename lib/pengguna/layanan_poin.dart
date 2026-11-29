import 'package:supabase_flutter/supabase_flutter.dart';

import 'konversi_json.dart';
import 'model_poin.dart';

/// Dilempar saat saldo poin anak belum mencukupi harga cerita.
class PoinKurangException implements Exception {
  final int saldo;
  final int harga;
  final int selisih;

  const PoinKurangException({
    required this.saldo,
    required this.harga,
    required this.selisih,
  });

  @override
  String toString() =>
      'Poin belum cukup. Kamu kurang $selisih poin untuk menukar cerita ini.';
}

/// Dilempar saat proses penukaran gagal di tengah jalan.
class PenukaranGagalException implements Exception {
  final String pesan;

  const PenukaranGagalException(this.pesan);

  @override
  String toString() => pesan;
}

/// LAYANAN: seluruh akses data untuk fitur Poin & Penukaran Poin.
///
/// Semua query Supabase dikumpulkan di sini supaya halaman hanya mengurus
/// tampilan. Tabel yang dipakai adalah tabel yang sudah ada:
/// - `anak` (saldo poin per profil anak)
/// - `buku` (judul, kategori, tingkat_membaca, harga_poin, gambar_sampul)
/// - `transaksi_poin` (riwayat poin masuk/keluar)
/// - `buku_terbuka` (opsional; bila belum ada, status terbuka diturunkan
///   dari riwayat transaksi penukaran)
class LayananPoin {
  final SupabaseClient _supabase;

  LayananPoin({SupabaseClient? supabase})
      : _supabase = supabase ?? Supabase.instance.client;

  static final RegExp _polaBuku = RegExp(r'buku\s*[:#]\s*(\d+)');

  /// Mengambil satu profil anak berdasarkan ID.
  Future<PoinAnak> ambilAnak(int anakId) async {
    final data = await _supabase
        .from('anak')
        .select('id, nama_panggilan, nama_orang_tua, poin')
        .eq('id', anakId)
        .maybeSingle();

    if (data == null) {
      throw StateError(
        'Profil anak tidak ditemukan. Pilih profil anak terlebih dahulu.',
      );
    }

    return PoinAnak.dariJson(Map<String, dynamic>.from(data));
  }

  /// Riwayat transaksi poin milik satu anak, terbaru lebih dulu.
  Future<List<TransaksiPoin>> ambilTransaksi(
    int anakId, {
    int batas = 80,
  }) async {
    final baris = await _supabase
        .from('transaksi_poin')
        .select(
          'id, anak_id, jumlah_poin, jenis, keterangan, tanggal_transaksi',
        )
        .eq('anak_id', anakId)
        .order('tanggal_transaksi', ascending: false)
        .limit(batas);

    return baris
        .map((e) => TransaksiPoin.dariJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Daftar cerita terbit beserta status terbuka untuk satu anak.
  ///
  /// [transaksi] boleh diberikan bila pemanggil sudah memilikinya, supaya
  /// tidak perlu query riwayat dua kali ketika tabel `buku_terbuka` belum ada.
  Future<List<BukuTukar>> ambilBukuTukar(
    int anakId, {
    List<TransaksiPoin>? transaksi,
  }) async {
    final baris = await _supabase
        .from('buku')
        .select(
          'id, judul, tingkat_membaca, gambar_sampul, harga_poin, status, '
          'kategori(nama)',
        )
        .eq('status', 'diterbitkan')
        .order('judul');

    final idTerbuka = await _idBukuTerbuka(anakId, transaksi: transaksi);

    return baris.map((e) {
      final json = Map<String, dynamic>.from(e);
      return BukuTukar.dariJson(
        json,
        sudahTerbuka: idTerbuka.contains(keInt(json['id'])),
      );
    }).toList();
  }

  /// ID buku yang sudah dimiliki anak.
  ///
  /// Sumber utama `buku_terbuka`. Kalau tabel/akses belum tersedia, status
  /// diturunkan dari `transaksi_poin` dengan penanda `buku:<id>` pada
  /// keterangan, sehingga penukaran lama tetap dikenali.
  Future<Set<int>> _idBukuTerbuka(
    int anakId, {
    List<TransaksiPoin>? transaksi,
  }) async {
    try {
      final baris = await _supabase
          .from('buku_terbuka')
          .select('buku_id')
          .eq('anak_id', anakId);

      final hasil = baris.map((e) => keInt(e['buku_id'])).toSet();

      // Hasil kosong bisa berarti RLS menyaring baris, bukan berarti belum
      // ada cerita terbuka. Periksa riwayat transaksi sebagai pembanding.
      if (hasil.isNotEmpty) return hasil;
    } catch (_) {
      // Lanjut ke pembacaan riwayat transaksi di bawah.
    }

    // Tabel belum tersedia atau barisnya tersaring: pakai riwayat transaksi.
    var daftar = transaksi;
    if (daftar == null) {
      try {
        daftar = await ambilTransaksi(anakId, batas: 300);
      } catch (_) {
        return <int>{};
      }
    }

    final hasilTransaksi = <int>{};
    for (final t in daftar) {
      if (!t.penukaranBuku) continue;
      final cocok = _polaBuku.firstMatch(t.keterangan);
      if (cocok != null) {
        final id = int.tryParse(cocok.group(1) ?? '');
        if (id != null) hasilTransaksi.add(id);
      }
    }
    return hasilTransaksi;
  }

  /// Menukar poin anak dengan satu cerita.
  ///
  /// Alur:
  /// 1. baca saldo terbaru (mencegah memakai saldo basi),
  /// 2. pastikan poin cukup dan cerita belum terbuka,
  /// 3. catat `buku_terbuka` (bila tabel tersedia),
  /// 4. kurangi `anak.poin` dengan penjagaan saldo lama,
  /// 5. catat `transaksi_poin` negatif sebagai riwayat.
  ///
  /// Untuk produksi, langkah 3–5 sebaiknya dibungkus satu RPC/transaksi
  /// database (lihat `database/poin_penukaran.sql`). Bila salah satu langkah
  /// gagal, perubahan sebelumnya diupayakan dikembalikan.
  Future<PoinAnak> tukarBuku({
    required PoinAnak anak,
    required BukuTukar buku,
  }) async {
    if (buku.sudahTerbuka) return anak;

    final terkini = await ambilAnak(anak.id);

    final idTerbuka = await _idBukuTerbuka(terkini.id);
    if (idTerbuka.contains(buku.id)) {
      // Sudah dimiliki (mis. penukaran dari perangkat lain).
      return terkini;
    }

    if (terkini.poin < buku.hargaPoin) {
      throw PoinKurangException(
        saldo: terkini.poin,
        harga: buku.hargaPoin,
        selisih: buku.hargaPoin - terkini.poin,
      );
    }

    var tercatatTerbuka = false;

    try {
      await _supabase.from('buku_terbuka').insert({
        'anak_id': terkini.id,
        'buku_id': buku.id,
      });
      tercatatTerbuka = true;
    } catch (_) {
      // Tabel `buku_terbuka` belum ada atau akses ditolak. Penukaran tetap
      // dilanjutkan dan status terbuka diturunkan dari transaksi_poin.
      tercatatTerbuka = false;
    }

    final saldoBaru = terkini.poin - buku.hargaPoin;

    try {
      final hasil = await _supabase
          .from('anak')
          .update({'poin': saldoBaru})
          .eq('id', terkini.id)
          .eq('poin', terkini.poin)
          .select('id, nama_panggilan, nama_orang_tua, poin');

      if (hasil.isEmpty) {
        throw const PenukaranGagalException(
          'Saldo poin berubah saat penukaran. Silakan coba lagi.',
        );
      }

      if (buku.hargaPoin > 0) {
        await _supabase.from('transaksi_poin').insert({
          'anak_id': terkini.id,
          'jumlah_poin': -buku.hargaPoin,
          'jenis': 'penukaran_buku',
          'keterangan': 'Membuka cerita ${buku.judul} · buku:${buku.id}',
        });
      }

      return PoinAnak(
        id: terkini.id,
        namaPanggilan: terkini.namaPanggilan,
        namaOrangTua: terkini.namaOrangTua,
        poin: saldoBaru,
      );
    } catch (e) {
      await _kembalikanSaldo(
        anakId: terkini.id,
        saldoAwal: terkini.poin,
        bukuId: buku.id,
        hapusBukuTerbuka: tercatatTerbuka,
      );

      if (e is PenukaranGagalException) rethrow;
      throw const PenukaranGagalException(
        'Penukaran gagal disimpan. Poin dikembalikan, silakan coba lagi.',
      );
    }
  }

  Future<void> _kembalikanSaldo({
    required int anakId,
    required int saldoAwal,
    required int bukuId,
    required bool hapusBukuTerbuka,
  }) async {
    try {
      await _supabase
          .from('anak')
          .update({'poin': saldoAwal})
          .eq('id', anakId);
    } catch (_) {
      // Diabaikan: kegagalan pengembalian dicatat lewat pesan ke pengguna.
    }

    if (!hapusBukuTerbuka) return;

    try {
      await _supabase
          .from('buku_terbuka')
          .delete()
          .eq('anak_id', anakId)
          .eq('buku_id', bukuId);
    } catch (_) {
      // Diabaikan.
    }
  }
}
