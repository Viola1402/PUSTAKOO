import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/sampul_cerita.dart';
import 'baca_buku.dart';
import 'layanan_poin.dart';
import 'model_poin.dart';
import 'navigasi_bawah_pustakoo.dart';
import 'tema_pustakoo.dart';

/// Format angka dengan pemisah ribuan, mis. 1250 menjadi "1.250".
String _formatAngka(int nilai) {
  final teks = nilai.abs().toString();
  final buffer = StringBuffer();

  for (var i = 0; i < teks.length; i++) {
    if (i > 0 && (teks.length - i) % 3 == 0) buffer.write('.');
    buffer.write(teks[i]);
  }

  return '${nilai < 0 ? '-' : ''}$buffer';
}

/// Layar Poin & Penukaran Poin milik orang tua.
///
/// Fitur:
/// - ringkasan saldo poin profil anak aktif, total poin masuk & terpakai,
/// - tab Riwayat Poin (filter semua/masuk/terpakai),
/// - tab Tukar Cerita (filter semua/bisa ditukar/sudah terbuka),
/// - penukaran poin dengan konfirmasi dan umpan balik berhasil/gagal,
/// - status loading, kosong, dan gagal memuat.
///
/// Halaman ini hanya membaca/menulis tabel poin; file halaman lain tidak
/// diubah. Untuk membukanya dari Beranda:
///   Navigator.push(context, MaterialPageRoute(
///     builder: (_) => PoinPenukaranPage(anakId: anak.id),
///   ));
class PoinPenukaranPage extends StatefulWidget {
  final int anakId;
  final String? namaAnakAwal;
  final int? poinAwal;

  /// Titik sambung opsional ke navigasi milik pemanggil.
  ///
  /// Setiap callback melakukan sendiri perpindahannya (pop atau
  /// pushReplacement); halaman ini tidak melakukan pop sebelum memanggilnya.
  /// Bila null, tombol memakai Navigator.pop biasa.
  final VoidCallback? onBeranda;
  final VoidCallback? onPerpustakaan;
  final VoidCallback? onProgres;

  /// Sumber data alternatif, dipakai oleh entry uji dengan data palsu.
  /// Bila null, halaman memakai [LayananPoin] berbasis Supabase.
  final LayananPoin? layanan;

  const PoinPenukaranPage({
    super.key,
    required this.anakId,
    this.namaAnakAwal,
    this.poinAwal,
    this.onBeranda,
    this.onPerpustakaan,
    this.onProgres,
    this.layanan,
  });

  @override
  State<PoinPenukaranPage> createState() => _PoinPenukaranPageState();
}

enum _SaringRiwayat { semua, masuk, terpakai }

enum _SaringTukar { semua, bisa, terbuka }

class _PoinPenukaranPageState extends State<PoinPenukaranPage> {
  late final LayananPoin _layanan = widget.layanan ?? LayananPoin();

  PoinAnak? _anak;
  List<TransaksiPoin> _transaksi = [];
  List<BukuTukar> _buku = [];

  bool _memuat = true;
  String? _galat;
  int _tab = 0;

  _SaringRiwayat _saringRiwayat = _SaringRiwayat.semua;
  _SaringTukar _saringTukar = _SaringTukar.semua;

  bool _menukar = false;
  int? _idSedangDitukar;

  static const _warnaIlustrasi = <Color>[
    Color(0xFFDCD6F5),
    Color(0xFFFBD6DA),
    Color(0xFFFBE3B4),
    Color(0xFFCBEDD3),
  ];

  @override
  void initState() {
    super.initState();
    _muat();
  }

  // ---------------------------------------------------------------------------
  // DATA
  // ---------------------------------------------------------------------------

  Future<void> _muat() async {
    if (!mounted) return;

    setState(() {
      if (_anak == null) _memuat = true;
      _galat = null;
    });

    try {
      final anak = await _layanan.ambilAnak(widget.anakId);
      final transaksi = await _layanan.ambilTransaksi(widget.anakId, batas: 200);
      final buku = await _layanan.ambilBukuTukar(
        widget.anakId,
        transaksi: transaksi,
      );

      if (!mounted) return;

      setState(() {
        _anak = anak;
        _transaksi = transaksi;
        _buku = buku;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _memuat = false;
        if (_anak == null) _galat = _pesanGalat(e);
      });

      if (_anak != null) {
        _pesan('Gagal menyegarkan data: ${_pesanGalat(e)}', galat: true);
      }
    }
  }

  String _pesanGalat(Object e) {
    if (e is PostgrestException) {
      return 'Server tidak dapat diakses (${e.message}).';
    }
    if (e is AuthException) {
      return 'Sesi login bermasalah: ${e.message}';
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  int get _totalMasuk => _transaksi
      .where((t) => t.masuk)
      .fold(0, (total, t) => total + t.jumlahPoin);

  int get _totalTerpakai => _transaksi
      .where((t) => !t.masuk)
      .fold(0, (total, t) => total + t.jumlahPoin.abs());

  List<TransaksiPoin> get _transaksiTampil {
    return _transaksi.where((t) {
      return switch (_saringRiwayat) {
        _SaringRiwayat.semua => true,
        _SaringRiwayat.masuk => t.masuk,
        _SaringRiwayat.terpakai => !t.masuk,
      };
    }).toList();
  }

  List<BukuTukar> get _bukuTampil {
    final daftar = _buku.where((b) {
      return switch (_saringTukar) {
        _SaringTukar.semua => true,
        _SaringTukar.bisa => !b.sudahTerbuka,
        _SaringTukar.terbuka => b.sudahTerbuka,
      };
    }).toList();

    // Cerita yang belum terbuka tampil lebih dulu, lalu urut judul.
    daftar.sort((a, b) {
      if (a.sudahTerbuka != b.sudahTerbuka) return a.sudahTerbuka ? 1 : -1;
      return a.judul.toLowerCase().compareTo(b.judul.toLowerCase());
    });

    return daftar;
  }

  // ---------------------------------------------------------------------------
  // INTERAKSI
  // ---------------------------------------------------------------------------

  void _pesan(String teks, {bool galat = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(teks),
        behavior: SnackBarBehavior.floating,
        backgroundColor: galat ? const Color(0xFFD9534F) : Warna.hijau,
      ),
    );
  }

  Future<void> _konfirmasiTukar(BukuTukar buku) async {
    final anak = _anak;
    if (anak == null || _menukar) return;

    final kurang = buku.selisihKurang(anak.poin);

    if (kurang > 0) {
      _pesan('Poin belum cukup. Kurang $kurang poin untuk cerita ini.', galat: true);
      return;
    }

    final setuju = await showDialog<bool>(
      context: context,
      barrierColor: Warna.biruTua.withValues(alpha: 0.32),
      builder: (_) => _DialogKonfirmasiTukar(
        namaAnak: anak.namaPanggilan,
        buku: buku,
        saldo: anak.poin,
      ),
    );

    if (setuju != true || !mounted) return;

    setState(() {
      _menukar = true;
      _idSedangDitukar = buku.id;
    });

    try {
      await _layanan.tukarBuku(anak: anak, buku: buku);

      final transaksi = await _layanan.ambilTransaksi(
        anak.id,
        batas: 200,
      );
      final daftarBuku = await _layanan.ambilBukuTukar(
        anak.id,
        transaksi: transaksi,
      );
      final anakTerbaru = await _layanan.ambilAnak(anak.id);

      if (!mounted) return;

      setState(() {
        _anak = anakTerbaru;
        _transaksi = transaksi;
        _buku = daftarBuku;
      });

      _pesan('Berhasil membuka "${buku.judul}". Selamat membaca!');
    } on PoinKurangException catch (e) {
      _pesan(e.toString(), galat: true);
      await _muat();
    } catch (e) {
      _pesan('Penukaran gagal: ${_pesanGalat(e)}', galat: true);
    } finally {
      if (mounted) {
        setState(() {
          _menukar = false;
          _idSedangDitukar = null;
        });
      }
    }
  }

  Future<void> _baca(BukuTukar buku) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BacaBuku(
          anakId: widget.anakId,
          bukuId: buku.id,
          judul: buku.judul,
        ),
      ),
    );

    if (mounted) await _muat();
  }

  void _kembali() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  // ---------------------------------------------------------------------------
  // TAMPILAN UTAMA
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return KerangkaSeluler(
      child: Column(
        children: [
          _bilahAtas(),
          Expanded(child: _isi()),
          _navigasiBawah(),
        ],
      ),
    );
  }

  Widget _bilahAtas() {
    final poin = _anak?.poin ?? widget.poinAwal ?? 0;

    return Container(
      width: double.infinity,
      color: Warna.biruMuda,
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      child: Row(
        children: [
          Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _kembali,
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  Icons.arrow_back_rounded,
                  size: 22,
                  color: Warna.biruTua,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Poin & Penukaran Poin',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: gaya(17, warna: Warna.biruTua),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Warna.kuning,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 17,
                  color: Warna.biruTua,
                ),
                const SizedBox(width: 5),
                Text(
                  '${_formatAngka(poin)} Poin',
                  style: gaya(12.5, warna: Warna.biruTua),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _isi() {
    if (_memuat && _anak == null) {
      return const Center(
        child: CircularProgressIndicator(color: Warna.biruTua),
      );
    }

    if (_galat != null && _anak == null) {
      return KotakGalat(
        judul: 'Gagal memuat poin.',
        pesan: _galat!,
        onUlang: _muat,
      );
    }

    return RefreshIndicator(
      onRefresh: _muat,
      color: Warna.biruTua,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _kartuRingkasan(),
          const SizedBox(height: 16),
          _pemilihTab(),
          const SizedBox(height: 16),
          if (_tab == 0) _isiRiwayat() else _isiTukar(),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // KARTU RINGKASAN
  // ---------------------------------------------------------------------------

  Widget _kartuRingkasan() {
    final anak = _anak;
    final nama = anak?.namaPanggilan ?? widget.namaAnakAwal ?? 'Anak';
    final poin = anak?.poin ?? widget.poinAwal ?? 0;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF8ACBF3), Color(0xFF62B2E2)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -28,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 66,
                      height: 66,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.8),
                          width: 2,
                        ),
                      ),
                      child: const Panda(ukuran: 46),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Warna.kuning,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              'Profil $nama',
                              style: gaya(12, warna: Warna.biruTua),
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: _formatAngka(poin),
                                    style: gaya(
                                      32,
                                      warna: Colors.white,
                                      tinggi: 1.05,
                                    ),
                                  ),
                                  TextSpan(
                                    text: ' Poin',
                                    style: gaya(
                                      20,
                                      warna: Colors.white,
                                      tinggi: 1.05,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Kumpulkan poin dari baca cerita, kuis, dan misi!',
                  style: gaya(
                    13.5,
                    warna: Colors.white,
                    tinggi: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _kartuMutasi(
                        label: 'Poin Masuk',
                        nilai: '+${_formatAngka(_totalMasuk)} Poin',
                        ikon: Icons.arrow_downward_rounded,
                        warnaIkon: Warna.hijau,
                        warnaLatarIkon: const Color(0xFFD9F0DF),
                        warnaNilai: Warna.hijau,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _kartuMutasi(
                        label: 'Poin Terpakai',
                        nilai: '-${_formatAngka(_totalTerpakai)} Poin',
                        ikon: Icons.arrow_upward_rounded,
                        warnaIkon: const Color(0xFFD9534F),
                        warnaLatarIkon: const Color(0xFFFBDDE0),
                        warnaNilai: const Color(0xFFD9534F),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuMutasi({
    required String label,
    required String nilai,
    required IconData ikon,
    required Color warnaIkon,
    required Color warnaLatarIkon,
    required Color warnaNilai,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: warnaLatarIkon,
              shape: BoxShape.circle,
            ),
            child: Icon(ikon, size: 18, color: warnaIkon),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gaya(11.5, warna: Warna.biruGelap),
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    nilai,
                    maxLines: 1,
                    style: gaya(14.5, warna: warnaNilai),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB
  // ---------------------------------------------------------------------------

  Widget _pemilihTab() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Warna.biruTitik.withValues(alpha: 0.5),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          _tabItem('Riwayat Poin', 0),
          _tabItem('Tukar Cerita', 1),
        ],
      ),
    );
  }

  Widget _tabItem(String label, int index) {
    final aktif = _tab == index;

    return Expanded(
      child: Material(
        color: aktif ? const Color(0xFF6FB7E8) : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _tab = index),
          child: SizedBox(
            height: 42,
            child: Center(
              child: Text(
                label,
                style: gaya(
                  14,
                  warna: aktif ? Colors.white : Warna.biruTua,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chipSaring(String label, bool aktif, VoidCallback onTap) {
    return Material(
      color: aktif ? Warna.kuning : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: aktif ? Warna.kuning : Warna.biruMuda,
            ),
          ),
          child: Text(
            label,
            style: gaya(12.5, warna: Warna.biruTua),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB RIWAYAT POIN
  // ---------------------------------------------------------------------------

  Widget _isiRiwayat() {
    final daftar = _transaksiTampil;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chipSaring(
              'Semua',
              _saringRiwayat == _SaringRiwayat.semua,
              () => setState(() => _saringRiwayat = _SaringRiwayat.semua),
            ),
            _chipSaring(
              'Poin Masuk',
              _saringRiwayat == _SaringRiwayat.masuk,
              () => setState(() => _saringRiwayat = _SaringRiwayat.masuk),
            ),
            _chipSaring(
              'Poin Terpakai',
              _saringRiwayat == _SaringRiwayat.terpakai,
              () => setState(() => _saringRiwayat = _SaringRiwayat.terpakai),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                'Riwayat Transaksi Poin',
                style: gaya(16, warna: Warna.biruTua),
              ),
            ),
            Text(
              'Terbaru',
              style: gaya(12, warna: Warna.biruGelap),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (daftar.isEmpty)
          _kartuKosong(
            _saringRiwayat == _SaringRiwayat.semua
                ? 'Belum ada transaksi poin. Poin akan bertambah setelah '
                    'anak menyelesaikan cerita, kuis, atau misi.'
                : 'Tidak ada transaksi pada filter ini.',
          )
        else
          for (final transaksi in daftar) ...[
            _kartuRiwayat(transaksi),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _kartuRiwayat(TransaksiPoin transaksi) {
    final masuk = transaksi.masuk;
    final tampilan = _tampilanJenis(transaksi);
    final detail = <String>[
      if (transaksi.keterangan.isNotEmpty) transaksi.keterangan,
      if (transaksi.waktu != null) _waktuRelatif(transaksi.waktu),
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: tampilan.warnaLatar,
              shape: BoxShape.circle,
            ),
            child: Icon(
              tampilan.ikon,
              size: 21,
              color: tampilan.warnaIkon,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaksi.judulAktivitas,
                  style: gaya(14.5, warna: Warna.biruTua),
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: gaya(
                      12,
                      warna: Warna.biruGelap,
                      tinggi: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: masuk
                  ? const Color(0xFFD9F0DF)
                  : const Color(0xFFFBDDE0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${masuk ? '+' : '-'}${_formatAngka(transaksi.jumlahPoin.abs())} Poin',
              style: gaya(
                12.5,
                warna: masuk ? Warna.hijau : const Color(0xFFD9534F),
              ),
            ),
          ),
        ],
      ),
    );
  }

  _TampilanJenis _tampilanJenis(TransaksiPoin transaksi) {
    final j = transaksi.jenis.toLowerCase();

    if (j.contains('misi')) {
      return const _TampilanJenis(
        ikon: Icons.emoji_events_rounded,
        warnaIkon: Color(0xFFE0A32E),
        warnaLatar: Color(0xFFFFF0D2),
      );
    }
    if (j.contains('kuis')) {
      return const _TampilanJenis(
        ikon: Icons.quiz_rounded,
        warnaIkon: Warna.hijau,
        warnaLatar: Color(0xFFD9F0DF),
      );
    }
    if (transaksi.penukaranBuku) {
      return const _TampilanJenis(
        ikon: Icons.lock_rounded,
        warnaIkon: Color(0xFFD9534F),
        warnaLatar: Color(0xFFFBDDE0),
      );
    }

    return const _TampilanJenis(
      ikon: Icons.menu_book_rounded,
      warnaIkon: Warna.hijau,
      warnaLatar: Color(0xFFD9F0DF),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB TUKAR CERITA
  // ---------------------------------------------------------------------------

  Widget _isiTukar() {
    final daftar = _bukuTampil;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chipSaring(
              'Semua Cerita',
              _saringTukar == _SaringTukar.semua,
              () => setState(() => _saringTukar = _SaringTukar.semua),
            ),
            _chipSaring(
              'Bisa Ditukar',
              _saringTukar == _SaringTukar.bisa,
              () => setState(() => _saringTukar = _SaringTukar.bisa),
            ),
            _chipSaring(
              'Sudah Terbuka',
              _saringTukar == _SaringTukar.terbuka,
              () => setState(() => _saringTukar = _SaringTukar.terbuka),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (daftar.isEmpty)
          _kartuKosong(
            _saringTukar == _SaringTukar.semua
                ? 'Belum ada cerita yang dapat ditukar saat ini.'
                : 'Tidak ada cerita pada filter ini.',
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final kolom = constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 620
                      ? 3
                      : 2;
              final lebarKolom =
                  (constraints.maxWidth - (kolom - 1) * 12) / kolom;
              final tinggi = (lebarKolom * 1.62).clamp(250.0, 330.0);

              return GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: kolom,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: tinggi,
                ),
                itemCount: daftar.length,
                itemBuilder: (context, i) => _kartuCerita(daftar[i], i),
              );
            },
          ),
      ],
    );
  }

  Widget _kartuCerita(BukuTukar buku, int index) {
    final saldo = _anak?.poin ?? 0;
    final kurang = buku.selisihKurang(saldo);
    final warna = _warnaIlustrasi[index % _warnaIlustrasi.length];
    final sedangMenukar = _menukar && _idSedangDitukar == buku.id;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  Positioned.fill(child: _ilustrasi(buku, warna)),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: _lencanaStatus(buku),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            buku.judul,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: gaya(14.5, warna: Warna.biruTua, tinggi: 1.2),
          ),
          const SizedBox(height: 2),
          Text(
            buku.keteranganSingkat.isEmpty
                ? 'Cerita Pustakoo'
                : buku.keteranganSingkat,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: gaya(12, warna: Warna.biruGelap),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            width: double.infinity,
            child: _tombolCerita(buku, kurang, sedangMenukar),
          ),
        ],
      ),
    );
  }

  Widget _ilustrasi(BukuTukar buku, Color warna) {
    final sampul = buku.gambarSampul;

    if (sampul != null && sampul.isNotEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => SampulCerita(
          sumber: sampul,
          lebar: constraints.maxWidth,
          tinggi: constraints.maxHeight,
          radius: BorderRadius.zero,
          warnaIkon: Warna.biruTua,
          warnaLatar: warna,
        ),
      );
    }

    return Container(
      color: warna,
      alignment: Alignment.center,
      child: Icon(
        Icons.auto_stories_rounded,
        size: 38,
        color: Warna.biruTua.withValues(alpha: 0.35),
      ),
    );
  }

  Widget _lencanaStatus(BukuTukar buku) {
    if (buku.sudahTerbuka) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 13,
              color: Warna.hijau,
            ),
            const SizedBox(width: 3),
            Text(
              'Sudah Terbuka',
              style: gaya(10.5, warna: Warna.hijau),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF4E9FD1).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.lock_rounded,
            size: 13,
            color: Colors.white,
          ),
          const SizedBox(width: 4),
          Text(
            '${_formatAngka(buku.hargaPoin)} Poin',
            style: gaya(11, warna: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _tombolCerita(BukuTukar buku, int kurang, bool sedangMenukar) {
    if (buku.sudahTerbuka) {
      return _tombolAksi(
        label: 'Baca Cerita',
        ikon: Icons.auto_stories_rounded,
        warnaLatar: const Color(0xFFDCEBF7),
        warnaTeks: Warna.biruTua,
        onTap: () => _baca(buku),
      );
    }

    if (kurang > 0) {
      return _tombolAksi(
        label: 'Kurang ${_formatAngka(kurang)} Poin',
        ikon: Icons.lock_outline_rounded,
        warnaLatar: const Color(0xFFFDF1DC),
        warnaTeks: const Color(0xFFC58A2B),
        onTap: () => _pesan(
          'Poin belum cukup. Kurang $kurang poin untuk membuka cerita ini.',
          galat: true,
        ),
      );
    }

    return _tombolAksi(
      label: 'Tukar Poin',
      ikon: null,
      warnaLatar: Warna.kuning,
      warnaTeks: Warna.biruTua,
      onTap: sedangMenukar ? null : () => _konfirmasiTukar(buku),
      memuat: sedangMenukar,
    );
  }

  Widget _tombolAksi({
    required String label,
    required IconData? ikon,
    required Color warnaLatar,
    required Color warnaTeks,
    required VoidCallback? onTap,
    bool memuat = false,
  }) {
    return Material(
      color: warnaLatar,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Center(
          child: memuat
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: warnaTeks,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ikon != null) ...[
                      Icon(ikon, size: 15, color: warnaTeks),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: gaya(12.5, warna: warnaTeks),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // NAVIGASI BAWAH
  // ---------------------------------------------------------------------------

  Widget _navigasiBawah() {
    void kembali() {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    }

    // Pemanggil bertanggung jawab penuh atas tujuannya (pop atau
    // pushReplacement). Halaman ini tidak menutup dirinya sendiri supaya
    // tidak terjadi pop ganda saat callback juga bernavigasi.
    return NavigasiBawahPustakoo(
      onTap: [
        widget.onBeranda ?? kembali,
        widget.onPerpustakaan ?? kembali,
        widget.onProgres ?? kembali,
        () {},
      ],
      ikon: const [
        Icons.home_outlined,
        Icons.menu_book_outlined,
        Icons.pie_chart_outline,
        Icons.star_outlined,
      ],
      label: const ['Beranda', 'Perpustakaan', 'Progres', 'Poin'],
      indexAktif: 3,
    );
  }

  // ---------------------------------------------------------------------------
  // BANTUAN TAMPILAN
  // ---------------------------------------------------------------------------

  Widget _kartuKosong(String pesan) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Warna.biruTitik),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.stars_outlined,
            size: 34,
            color: Warna.biruMuda,
          ),
          const SizedBox(height: 8),
          Text(
            pesan,
            textAlign: TextAlign.center,
            style: gaya(
              12.5,
              warna: Warna.biruGelap,
              tinggi: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  static String _waktuRelatif(DateTime? waktu) {
    if (waktu == null) return '';

    final lokal = waktu.toLocal();
    final sekarang = DateTime.now();
    final hariIni = DateTime(sekarang.year, sekarang.month, sekarang.day);
    final hari = DateTime(lokal.year, lokal.month, lokal.day);
    final beda = hariIni.difference(hari).inDays;

    if (beda <= 0) return 'Hari ini';
    if (beda == 1) return 'Kemarin';
    if (beda < 7) return '$beda hari lalu';
    if (beda < 30) return '${(beda / 7).floor()} pekan lalu';
    return '${lokal.day}/${lokal.month}/${lokal.year}';
  }
}

/// Popup konfirmasi penukaran poin sesuai desain.
///
/// Menampilkan cerita yang akan dibuka beserta rincian poin saat ini,
/// poin yang ditukar, dan sisa poin setelah penukaran.
class _DialogKonfirmasiTukar extends StatelessWidget {
  final String namaAnak;
  final BukuTukar buku;
  final int saldo;

  const _DialogKonfirmasiTukar({
    required this.namaAnak,
    required this.buku,
    required this.saldo,
  });

  @override
  Widget build(BuildContext context) {
    final sisa = saldo - buku.hargaPoin;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: const BoxDecoration(
                    color: Warna.kuning,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.star_rounded,
                    size: 32,
                    color: Warna.biruTua,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tukar Poin $namaAnak?',
                  textAlign: TextAlign.center,
                  style: gaya(18, warna: Warna.biruTua),
                ),
                const SizedBox(height: 16),
                _kartuBuku(),
                const SizedBox(height: 14),
                _rincianPoin(sisa),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                              color: Warna.biruMuda,
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: Text(
                            'Batal',
                            style: gaya(14, warna: Warna.biruTua),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1F6FDB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: Text(
                            'Ya, Tukar Poin',
                            style: gaya(14, warna: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _kartuBuku() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFBD9E0),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 56,
              height: 66,
              child: _sampul(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  buku.judul,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: gaya(15, warna: Warna.biruTua, tinggi: 1.2),
                ),
                if (buku.keteranganSingkat.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    buku.keteranganSingkat,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gaya(12, warna: Warna.biruGelap),
                  ),
                ],
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Warna.kuning,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 13,
                        color: Warna.biruTua,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${_formatAngka(buku.hargaPoin)} Poin',
                        style: gaya(11.5, warna: Warna.biruTua),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sampul() {
    final sampul = buku.gambarSampul;

    if (sampul != null && sampul.isNotEmpty) {
      return SampulCerita(
        sumber: sampul,
        lebar: 56,
        tinggi: 66,
        radius: BorderRadius.zero,
        warnaIkon: Warna.biruTua,
        warnaLatar: Colors.white,
      );
    }

    return Container(
      color: Colors.white,
      alignment: Alignment.center,
      child: Icon(
        Icons.auto_stories_rounded,
        size: 24,
        color: Warna.biruTua.withValues(alpha: 0.4),
      ),
    );
  }

  Widget _rincianPoin(int sisa) {
    Widget baris(String label, String nilai, {Color? warnaNilai}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: gaya(12.5, warna: Warna.biruGelap),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              nilai,
              style: gaya(12.5, warna: warnaNilai ?? Warna.biruTua),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3FB),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          baris('Poin $namaAnak saat ini', '${_formatAngka(saldo)} Poin'),
          baris(
            'Poin yang ditukar',
            '-${_formatAngka(buku.hargaPoin)} Poin',
            warnaNilai: const Color(0xFFD9534F),
          ),
          const Divider(height: 12, color: Color(0xFFD3E4F2)),
          baris('Sisa poin setelah ditukar', '${_formatAngka(sisa)} Poin'),
        ],
      ),
    );
  }

}

/// Data kecil untuk ikon & warna kartu riwayat.
class _TampilanJenis {
  final IconData ikon;
  final Color warnaIkon;
  final Color warnaLatar;

  const _TampilanJenis({
    required this.ikon,
    required this.warnaIkon,
    required this.warnaLatar,
  });
}
