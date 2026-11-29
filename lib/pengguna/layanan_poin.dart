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
/// - `anak` (id bigint, poin integer, pengguna_id uuid)
/// - `buku` (judul, kategori, tingkat_membaca, harga_poin, gambar_sampul)
/// - `transaksi_poin` (riwayat poin masuk/keluar)
/// - `buku_terbuka` (status cerita yang sudah dimiliki)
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
  /// Seluruh penulisan dilakukan database lewat RPC `tukar_buku_poin`
  /// (`database/poin_penukaran_rls.sql`): potong saldo, catat riwayat, dan
  /// tandai cerita terbuka dalam satu transaksi. Aplikasi tidak lagi menulis
  /// `anak.poin` sendiri, sehingga kegagalan tidak bisa meninggalkan saldo
  /// yang tidak konsisten.
  ///
  /// Pemeriksaan di sini hanya untuk umpan balik cepat dan pesan yang ramah;
  /// keputusan akhir tetap di database.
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

    try {
      final hasil = await _supabase.rpc(
        'tukar_buku_poin',
        params: {
          'p_anak_id': terkini.id,
          'p_buku_id': buku.id,
        },
      );

      return PoinAnak(
        id: terkini.id,
        namaPanggilan: terkini.namaPanggilan,
        namaOrangTua: terkini.namaOrangTua,
        poin: keInt(hasil, bawaan: terkini.poin - buku.hargaPoin),
      );
    } on PostgrestException catch (e) {
      if (_rpcBelumAda(e)) {
        throw const PenukaranGagalException(
          'Penukaran belum aktif di database. Jalankan '
          'database/poin_penukaran_rls.sql di Supabase SQL Editor.',
        );
      }

      if (e.message.contains('POIN_KURANG')) {
        final saldo = (await ambilAnak(terkini.id)).poin;
        throw PoinKurangException(
          saldo: saldo,
          harga: buku.hargaPoin,
          selisih: buku.hargaPoin - saldo,
        );
      }

      throw PenukaranGagalException(_pesanGagalSimpan(e));
    }
  }

  /// True bila error berasal dari fungsi RPC yang belum dibuat di database.
  bool _rpcBelumAda(PostgrestException e) {
    final pesan = e.message.toLowerCase();
    return e.code == 'PGRST202' ||
        pesan.contains('could not find the function') ||
        pesan.contains('schema cache');
  }

  /// Pesan yang menyebut penyebab sebenarnya, bukan "saldo berubah".
  String _pesanGagalSimpan(PostgrestException e) {
    final pesan = e.message;

    if (pesan.contains('AKSES_DITOLAK')) {
      return 'Profil anak ini bukan milik akun yang sedang login.';
    }
    if (pesan.contains('PROFIL_TIDAK_DITEMUKAN')) {
      return 'Profil anak tidak ditemukan. Muat ulang halaman ini.';
    }
    if (pesan.contains('BUKU_TIDAK_DITEMUKAN')) {
      return 'Cerita ini sudah tidak tersedia untuk ditukar.';
    }
    if (e.code == '42501' || pesan.toLowerCase().contains('permission denied')) {
      return 'Server menolak menyimpan penukaran (izin). '
          'Periksa hak akses fungsi tukar_buku_poin.';
    }

    return 'Penukaran gagal disimpan (${e.message}). Silakan coba lagi.';
  }
}
