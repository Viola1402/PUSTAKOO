import 'konversi_json.dart';

/// MODEL: profil anak beserta saldo poin yang sedang aktif.
///
/// Poin melekat pada profil anak (`anak.poin`), bukan pada akun orang tua.
class PoinAnak {
  final int _id;
  final String _namaPanggilan;
  final String? _namaOrangTua;
  final int _poin;

  PoinAnak({
    required int id,
    required String namaPanggilan,
    String? namaOrangTua,
    required int poin,
  })  : _id = id,
        _namaPanggilan = namaPanggilan,
        _namaOrangTua = namaOrangTua,
        _poin = poin;

  factory PoinAnak.dariJson(Map<String, dynamic> json) {
    final namaOrangTua = keTeks(json['nama_orang_tua']);

    return PoinAnak(
      id: keInt(json['id']),
      namaPanggilan: keTeks(json['nama_panggilan'], bawaan: 'Anak'),
      namaOrangTua: namaOrangTua.isEmpty ? null : namaOrangTua,
      poin: keInt(json['poin']),
    );
  }

  int get id => _id;
  String get namaPanggilan => _namaPanggilan;
  String? get namaOrangTua => _namaOrangTua;
  int get poin => _poin;

  String get hurufAwal => _namaPanggilan.isEmpty
      ? '?'
      : _namaPanggilan.substring(0, 1).toUpperCase();
}

/// MODEL: satu baris tabel `transaksi_poin`.
///
/// `jumlah_poin` positif berarti poin masuk, negatif berarti poin terpakai.
class TransaksiPoin {
  final int _id;
  final int _jumlahPoin;
  final String _jenis;
  final String _keterangan;
  final DateTime? _waktu;

  TransaksiPoin({
    required int id,
    required int jumlahPoin,
    required String jenis,
    required String keterangan,
    DateTime? waktu,
  })  : _id = id,
        _jumlahPoin = jumlahPoin,
        _jenis = jenis,
        _keterangan = keterangan,
        _waktu = waktu;

  factory TransaksiPoin.dariJson(Map<String, dynamic> json) {
    return TransaksiPoin(
      id: keInt(json['id']),
      jumlahPoin: keInt(json['jumlah_poin']),
      jenis: keTeks(json['jenis'], bawaan: 'lainnya'),
      keterangan: keTeks(json['keterangan']),
      waktu: keTanggal(json['tanggal_transaksi']),
    );
  }

  int get id => _id;
  int get jumlahPoin => _jumlahPoin;
  String get jenis => _jenis;
  String get keterangan => _keterangan;
  DateTime? get waktu => _waktu;

  bool get masuk => _jumlahPoin >= 0;

  /// Judul aktivitas yang ramah dibaca, mengikuti istilah pada desain.
  String get judulAktivitas {
    final j = _jenis.toLowerCase();

    if (j.contains('misi')) return 'Misi tercapai';
    if (j.contains('kuis')) return 'Kuis selesai';
    if (j.contains('baca') || j.contains('membaca')) {
      return 'Selesai membaca cerita';
    }
    if (j.contains('tukar') || j.contains('penukaran') || j.contains('buka')) {
      return 'Membuka cerita';
    }

    return masuk ? 'Poin masuk' : 'Poin terpakai';
  }

  /// True bila transaksi ini adalah pembukaan cerita (penukaran poin).
  bool get penukaranBuku {
    final j = _jenis.toLowerCase();
    return j.contains('tukar') ||
        j.contains('penukaran') ||
        j.contains('buka');
  }
}

/// MODEL: satu cerita pada tab Tukar Cerita.
///
/// Menggabungkan data `buku` (judul, kategori, tingkat baca, harga poin)
/// dengan status terbuka dari `buku_terbuka`.
class BukuTukar {
  final int _id;
  final String _judul;
  final String? _kategori;
  final String? _tingkatMembaca;
  final String? _gambarSampul;
  final int _hargaPoin;
  final bool _sudahTerbuka;

  BukuTukar({
    required int id,
    required String judul,
    String? kategori,
    String? tingkatMembaca,
    String? gambarSampul,
    required int hargaPoin,
    required bool sudahTerbuka,
  })  : _id = id,
        _judul = judul,
        _kategori = kategori,
        _tingkatMembaca = tingkatMembaca,
        _gambarSampul = gambarSampul,
        _hargaPoin = hargaPoin,
        _sudahTerbuka = sudahTerbuka;

  factory BukuTukar.dariJson(
    Map<String, dynamic> json, {
    required bool sudahTerbuka,
  }) {
    final dataKategori = json['kategori'];
    final kategori = dataKategori is Map
        ? keTeks(dataKategori['nama'])
        : keTeks(dataKategori);

    final tingkat = keTeks(json['tingkat_membaca']);
    final sampul = keTeks(json['gambar_sampul']);

    return BukuTukar(
      id: keInt(json['id']),
      judul: keTeks(json['judul'], bawaan: 'Tanpa judul'),
      kategori: kategori.isEmpty ? null : kategori,
      tingkatMembaca: tingkat.isEmpty ? null : tingkat,
      gambarSampul: sampul.isEmpty ? null : sampul,
      hargaPoin: keInt(json['harga_poin']),
      sudahTerbuka: sudahTerbuka,
    );
  }

  int get id => _id;
  String get judul => _judul;
  String? get kategori => _kategori;
  String? get tingkatMembaca => _tingkatMembaca;
  String? get gambarSampul => _gambarSampul;
  int get hargaPoin => _hargaPoin;
  bool get sudahTerbuka => _sudahTerbuka;

  /// Teks pendek "Kategori • Tingkat" untuk kartu cerita.
  String get keteranganSingkat {
    final bagian = <String>[
      if (_kategori != null) _kategori,
      if (_tingkatMembaca != null) _tingkatMembaca,
    ];
    return bagian.join(' • ');
  }

  int selisihKurang(int saldo) {
    final kurang = _hargaPoin - saldo;
    return kurang < 0 ? 0 : kurang;
  }
}
