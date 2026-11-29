import 'dart:async';

import 'package:flutter/gestures.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../autentikasi/login.dart';
import 'baca_buku.dart';
import 'detail_buku.dart';
import 'filter_buku.dart';
import 'navigasi_poin_pengguna.dart';
import 'perpustakaan.dart';
import 'layanan_beranda.dart';
import 'model_anak.dart';
import 'model_buku.dart';
import 'model_kategori.dart';
import 'model_misi.dart';
import 'model_streak.dart';
import 'progres_belajar.dart';
import 'rekomendasi_buku.dart';
import 'tema_pustakoo.dart';
import 'navigasi_bawah_pustakoo.dart';
import 'pilih_profil_anak.dart';
import 'formulir_profil_anak.dart';

/// Layar Beranda Orang Tua (Figma: 02-beranda).
///
/// PEMISAHAN TANGGUNG JAWAB:
/// - model  : file model_*.dart (Anak, Buku, Kategori, Misi, ProgresMisi)
/// - layanan: LayananBeranda (semua query Supabase)
/// - strategi: RekomendasiBuku + turunannya
/// - UI     : class ini, hanya menampilkan objek dan menangani interaksi
///
/// COMPOSITION: state di bawah memiliki objek LayananBeranda dan memakai
/// objek-objek model, bukan Map mentah dari Supabase.
class BerandaOrangTua extends StatefulWidget {
  final int? anakIdAwal;

  const BerandaOrangTua({super.key, this.anakIdAwal});

  @override
  State<BerandaOrangTua> createState() => _BerandaOrangTuaState();
}

class _BerandaOrangTuaState extends State<BerandaOrangTua> {
  // COMPOSITION: layanan data dibuat sekali untuk layar ini.
  final LayananBeranda _layanan = LayananBeranda();

  // Data anak (bisa lebih dari satu profil).
  List<Anak> _daftarAnak = [];
  int? _anakAktifId;
  bool _membukaProfil = false;
  bool _membukaPoin = false;
  final _pencarian = TextEditingController();
  int? _kategoriFilter;

  bool get _sedangMenyaring =>
      _kategoriFilter != null || _pencarian.text.trim().isNotEmpty;

  // Data milik anak yang sedang dipilih.
  List<Buku> _buku = [];
  List<ProgresMembaca> _progres = [];
  List<Kategori> _kategori = [];
  List<int> _idMinat = [];
  List<MisiAnak> _misi = [];
  StreakMembaca? _streak;
  bool _galatStreak = false;

  // Status tampilan tiap bagian.
  bool _memuatAwal = true;
  bool _memuatDataAnak = false;
  String? _galatAwal;
  String? _galatBuku;
  String? _galatProgres;
  String? _galatKategori;
  String? _galatMinat;
  String? _galatMisi;

  // Penjaga urutan query agar hasil query lama tidak menimpa
  // data profil anak yang baru dipilih.
  int _versi = 0;

  /// Timer penunda penyegaran setelah kembali dari layar baca/kuis.
  Timer? _penundaSegarkan;

  @override
  void initState() {
    super.initState();
    _muatSemua(anakIdPilihan: widget.anakIdAwal);
  }

  @override
  void dispose() {
    _penundaSegarkan?.cancel();
    _pencarian.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // PENGAMBILAN DATA
  // ---------------------------------------------------------------------------

  /// Memuat daftar anak lalu data bagian Beranda untuk anak yang aktif.
  Future<void> _muatSemua({int? anakIdPilihan}) async {
    final versi = ++_versi;

    setState(() {
      if (_daftarAnak.isEmpty) _memuatAwal = true;
      if (anakIdPilihan != null) _memuatDataAnak = true;
      _galatAwal = null;
    });

    List<Anak> daftarAnak;

    try {
      daftarAnak = await _layanan.ambilDaftarAnak();
    } catch (e) {
      if (!mounted || versi != _versi) return;

      setState(() {
        _memuatAwal = false;
        _memuatDataAnak = false;
        _galatAwal = _pesanGalat(e);
      });

      return;
    }

    if (!mounted || versi != _versi) return;

    // Utamakan ID hasil pemilihan profil, atau pertahankan profil aktif.
    final idPilihan = anakIdPilihan ?? _anakAktifId;
    final anakAktif = daftarAnak.isEmpty
        ? null
        : daftarAnak.firstWhere(
            (a) => a.id == idPilihan,
            orElse: () => daftarAnak.first,
          );

    setState(() {
      _daftarAnak = daftarAnak;
      if (_anakAktifId != anakAktif?.id) {
        _kategoriFilter = null;
        _pencarian.clear();
      }
      _anakAktifId = anakAktif?.id;
      _memuatAwal = false;
      _memuatDataAnak = anakAktif != null;
      _kosongkanDataAnak();
    });

    if (anakAktif == null) return;

    await _muatBagianAnak(anakAktif.id, versi);
  }

  /// Mengganti profil anak yang dipilih.
  Future<void> _gantiAnak(Anak anak) async {
    if (anak.id == _anakAktifId) return;

    final versi = ++_versi;

    setState(() {
      _anakAktifId = anak.id;
      _kategoriFilter = null;
      _pencarian.clear();
      _kosongkanDataAnak();
      _memuatDataAnak = true;
    });

    await _muatBagianAnak(anak.id, versi);
  }

  /// Mengambil semua bagian data untuk satu anak.
  ///
  /// Setiap bagian memakai try/catch sendiri supaya jika satu query gagal,
  /// bagian lain tetap bisa ditampilkan.
  Future<void> _muatBagianAnak(int anakId, int versi) async {
    // Streak tidak menahan pemuatan bagian Beranda yang lain.
    unawaited(_muatStreak(anakId, versi));
    var buku = <Buku>[];
    var progres = <ProgresMembaca>[];
    var kategori = <Kategori>[];
    var idMinat = <int>[];
    var misi = <MisiAnak>[];

    String? galatBuku;
    String? galatProgres;
    String? galatKategori;
    String? galatMinat;
    String? galatMisi;

    try {
      buku = await _layanan.ambilBukuTerbit();
    } catch (e) {
      galatBuku = _pesanGalat(e);
    }

    if (!mounted || versi != _versi) return;

    try {
      progres = await _layanan.ambilProgresMembaca(anakId);
    } catch (e) {
      galatProgres = _pesanGalat(e);
    }

    if (!mounted || versi != _versi) return;

    try {
      kategori = await _layanan.ambilKategori();
    } catch (e) {
      galatKategori = _pesanGalat(e);
    }

    if (!mounted || versi != _versi) return;

    try {
      idMinat = await _layanan.ambilIdMinatAnak(anakId);
    } catch (e) {
      galatMinat = _pesanGalat(e);
    }

    if (!mounted || versi != _versi) return;

    try {
      misi = await _layanan.ambilMisiAnak(anakId);
    } catch (e) {
      galatMisi = _pesanGalat(e);
    }

    if (!mounted || versi != _versi) return;

    setState(() {
      _buku = buku;
      _progres = progres;
      _kategori = kategori;
      if (galatKategori == null &&
          !_kategori.any((k) => k.id == _kategoriFilter)) {
        _kategoriFilter = null;
      }
      _idMinat = idMinat;
      _misi = misi;

      _galatBuku = galatBuku;
      _galatProgres = galatProgres;
      _galatKategori = galatKategori;
      _galatMinat = galatMinat;
      _galatMisi = galatMisi;

      _memuatDataAnak = false;
    });
  }

  Future<void> _muatStreak(int anakId, int versi) async {
    try {
      final streak = await _layanan
          .ambilStreakMembaca(anakId)
          .timeout(const Duration(seconds: 8));
      if (!mounted || versi != _versi || anakId != _anakAktifId) return;
      setState(() {
        _streak = streak;
        _galatStreak = false;
      });
    } catch (_) {
      if (!mounted || versi != _versi || anakId != _anakAktifId) return;
      setState(() {
        _streak = null;
        _galatStreak = true;
      });
    }
  }

  /// Mengosongkan data anak aktif beserta pesan galatnya.
  void _kosongkanDataAnak() {
    _buku = [];
    _progres = [];
    _kategori = [];
    _idMinat = [];
    _misi = [];
    _streak = null;
    _galatStreak = false;

    _galatBuku = null;
    _galatProgres = null;
    _galatKategori = null;
    _galatMinat = null;
    _galatMisi = null;
  }

  /// Pesan galat yang ramah untuk ditampilkan di layar.
  String _pesanGalat(Object e) {
    if (e is PostgrestException) {
      return 'Server tidak dapat diakses (${e.message}).';
    }

    if (e is AuthException) {
      return 'Sesi login bermasalah: ${e.message}';
    }

    return e.toString().replaceFirst('Exception: ', '');
  }

  // ---------------------------------------------------------------------------
  // DATA TURUNAN (hasil pengolahan objek)
  // ---------------------------------------------------------------------------

  Anak? get _anakAktif {
    if (_daftarAnak.isEmpty) return null;

    for (final a in _daftarAnak) {
      if (a.id == _anakAktifId) return a;
    }

    return _daftarAnak.first;
  }

  /// Kategori yang menjadi minat anak.
  List<Kategori> get _minatKategori =>
      _kategori.where((k) => _idMinat.contains(k.id)).toList();

  /// Bacaan terakhir yang belum selesai.
  BacaanBerjalan? get _lanjutan {
    for (final p in _progres) {
      // Hanya menampilkan bacaan yang belum selesai.
      if (p.selesai) continue;

      for (final b in _buku) {
        if (b.id != p.bukuId) continue;

        // Buku yang belum mempunyai halaman tidak dapat dilanjutkan.
        if (b.tanpaHalaman) break;

        return BacaanBerjalan(b, p);
      }
    }

    return null;
  }

  /// POLYMORPHISM:
  /// Variabel strategi bertipe abstract Re komendasiBuku,
  /// tetapi objeknya dapat berupa RekomendasiMinat
  /// atau RekomendasiUmum.
  List<Buku> _susunRekomendasi() {
    // Pencarian/filter memakai seluruh koleksi, bukan enam rekomendasi saja.
    if (_sedangMenyaring) {
      return saringKoleksi(_buku, [
        if (_kategoriFilter == null)
          const FilterSemua()
        else
          FilterKategori(_kategoriFilter!),
        FilterPencarian(_pencarian.text),
      ]);
    }
    final minat = _minatKategori;

    final RekomendasiBuku strategi;

    if (minat.isEmpty) {
      strategi = RekomendasiUmum(_buku);
    } else {
      strategi = RekomendasiMinat(
        _buku,
        minat.map((k) => k.id).toList(),
      );
    }

    return strategi.rekomendasikan(batas: 6);
  }

  // ---------------------------------------------------------------------------
  // INTERAKSI
  // ---------------------------------------------------------------------------

  void _infoPengembangan(String fitur) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$fitur akan tersedia pada tahap berikutnya.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Pesan singkat di bagian bawah layar.
  void _pesan(String teks) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(teks),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Membuka layar baca milik anggota lain tanpa mengubah kontraknya.
  Future<void> _bukaBaca(Buku buku) async {
    final anak = _anakAktif;

    if (anak == null) return;

    // Jangan membuka buku berbayar atau harga yang belum terverifikasi.
    if (buku.hargaPoin != 0) {
      await _tampilkanDetailBuku(buku);
      return;
    }

    // Buku yang belum mempunyai halaman tidak dapat dibuka.
    if (buku.tanpaHalaman) {
      _pesan('Cerita "${buku.judul}" belum tersedia untuk dibaca.');
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BacaBuku(
          anakId: anak.id,
          bukuId: buku.id,
          judul: buku.judul,
        ),
      ),
    );

    // Segarkan progres setelah kembali dari layar baca.
    if (mounted) _segarkanSetelahKembali();
  }

  /// Menunda penyegaran sampai Beranda kembali menjadi halaman aktif.
  ///
  /// Layar baca berpindah ke kuis dengan pushReplacement.
  /// Penyegaran dilakukan setelah Beranda kembali aktif supaya
  /// hasil kuis dan progres terakhir tidak terlewat.
  void _segarkanSetelahKembali() {
    _penundaSegarkan?.cancel();

    final rute = ModalRoute.of(context);

    if (rute == null || rute.isCurrent) {
      _muatSemua();
      return;
    }

    _penundaSegarkan =
        Timer.periodic(const Duration(milliseconds: 400), (timer) {
      if (!mounted) {
        timer.cancel();
        _penundaSegarkan = null;
        return;
      }

      final sekarang = ModalRoute.of(context);

      if (sekarang == null || sekarang.isCurrent) {
        timer.cancel();
        _penundaSegarkan = null;
        _muatSemua();
      }
    });
  }

  /// Membuka layar Progres Belajar milik anggota lain.
  Future<void> _bukaProgres() async {
    final anak = _anakAktif;

    if (anak == null) {
      _infoPengembangan('Progres belajar');
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProgresBelajar(anakId: anak.id),
      ),
    );

    if (mounted) await _muatSemua();
  }

  /// Membuka daftar profil anak dari avatar.
  Future<void> _bukaProfilAnak({bool langsungTambah = false}) async {
    if (_membukaProfil) return;
    _membukaProfil = true;

    try {
      final namaOrangTua = _anakAktif?.namaOrangTua;
      if (langsungTambah) {
        final anakId = await Navigator.of(context).push<int>(
          MaterialPageRoute<int>(
            builder: (_) => FormulirProfilAnak(namaOrangTua: namaOrangTua),
          ),
        );
        if (mounted && anakId != null) {
          await _muatSemua(anakIdPilihan: anakId);
        }
        return;
      }

      final idPilihan = await Navigator.of(context).push<int>(
        MaterialPageRoute<int>(
          builder: (_) => PilihProfilAnak(
            namaOrangTua: namaOrangTua,
            tampilkanTombolKembali: true,
            onPilihAnak: (konteksProfil, anak) async {
              Navigator.of(konteksProfil).pop(anak.id);
            },
            onKelolaAnak: (konteksProfil, anak) async {
              await Navigator.of(konteksProfil).push<int>(
                MaterialPageRoute<int>(
                  builder: (_) => FormulirProfilAnak(
                    anak: anak,
                    namaOrangTua: anak.namaOrangTua ?? namaOrangTua,
                  ),
                ),
              );
            },
            onTambahAnak: (konteksProfil) async {
              await Navigator.of(konteksProfil).push<int>(
                MaterialPageRoute<int>(
                  builder: (_) => FormulirProfilAnak(
                    namaOrangTua: namaOrangTua,
                  ),
                ),
              );
            },
            onKeluar: (_) => _konfirmasiLogout(),
          ),
        ),
      );

      if (!mounted || Supabase.instance.client.auth.currentUser == null) {
        return;
      }

      // Muat ulang profil meskipun pengguna kembali tanpa mengganti anak,
      // karena nama, usia, atau daftar profil mungkin telah diperbarui.
      await _muatSemua(anakIdPilihan: idPilihan);
    } finally {
      _membukaProfil = false;
    }
  }

  Future<void> _konfirmasiLogout() async {
    final keluar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Text(
          'Keluar dari akun?',
          style: gaya(16),
        ),
        content: Text(
          'Kamu bisa masuk kembali kapan saja.',
          style: gaya(13, warna: Warna.biruGelap),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('Batal', style: gaya(13)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Keluar',
              style: gaya(13, warna: Warna.biruTua),
            ),
          ),
        ],
      ),
    );

    if (keluar == true) await _logout();
  }

  Future<void> _logout() async {
    await Supabase.instance.client.auth.signOut();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  /// Detail yang sama digunakan oleh Beranda dan Perpustakaan.
  Future<void> _tampilkanDetailBuku(Buku buku) async {
    final anak = _anakAktif;
    if (anak == null) return;

    FocusScope.of(context).unfocus();
    final kePoin = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => DetailBuku(
          buku: buku,
          anakId: anak.id,
          tampilkanTombolPoin: true,
        ),
      ),
    );
    if (!mounted) return;
    if (kePoin == true) {
      await _bukaPoin();
    } else {
      _segarkanSetelahKembali();
    }
  }

  /// Membuka koleksi untuk profil yang sedang aktif.
  Future<void> _bukaPerpustakaan({int? kategoriId}) async {
    final anak = _anakAktif;
    if (anak == null) {
      _pesan('Pilih profil anak terlebih dahulu.');
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Perpustakaan(anakId: anak.id, kategoriAwal: kategoriId),
      ),
    );
    if (mounted) _segarkanSetelahKembali();
  }

  // Poin tetap menggunakan halaman dan layanan milik anggota lain.
  Future<void> _bukaPoin() async {
    final anak = _anakAktif;
    if (anak == null) {
      _pesan('Pilih profil anak terlebih dahulu.');
      return;
    }
    if (_membukaPoin) return;
    _membukaPoin = true;
    FocusScope.of(context).unfocus();
    try {
      final tujuan = await bukaHalamanPoin(
        context,
        anakId: anak.id,
        namaAnak: anak.namaPanggilan,
        poin: anak.poin,
      );
      if (!mounted) return;
      // Muat saldo/progres terbaru setelah penukaran atau membaca.
      await _muatSemua();
      if (!mounted) return;
      if (tujuan == TujuanPoin.perpustakaan) {
        await _bukaPerpustakaan();
      } else if (tujuan == TujuanPoin.progres) {
        await _bukaProgres();
      }
    } finally {
      _membukaPoin = false;
    }
  }

  // ---------------------------------------------------------------------------
  // TAMPILAN
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return KerangkaSeluler(
      child: LayoutBuilder(
        builder: (context, batas) => Column(
          children: [
            if (batas.maxHeight >= 100) _bilahAtas(),
            Expanded(child: _isi()),
            if (batas.maxHeight >= 200) _navigasiBawah(),
          ],
        ),
      ),
    );
  }

  /// Bilah atas: nama aplikasi, saldo poin, dan akses profil anak.
  Widget _bilahAtas() {
    final anak = _anakAktif;

    return Container(
      width: double.infinity,
      color: const Color(0xFF6096C0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ringkas = constraints.maxWidth < 260;
          return Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Pustakoo',
                      style: gaya(24, warna: Colors.white),
                    ),
                  ),
                ),
              ),
              if (anak != null) ...[
                SizedBox(width: ringkas ? 4 : 10),
                InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _bukaPoin,
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: ringkas ? 76 : 138,
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: ringkas ? 6 : 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFD180),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${anak.poin} Poin', style: gaya(14)),
                    ),
                  ),
                ),
              ],
              SizedBox(width: ringkas ? 4 : 12),
              Tooltip(
                message: 'Pilih atau kelola profil anak',
                child: InkWell(
                  onTap: _bukaProfilAnak,
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: ringkas ? 36 : 48,
                    height: 48,
                    child: Center(
                      child: Panda(ukuran: ringkas ? 34 : 44),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _isi() {
    if (_memuatAwal) {
      return const Center(
        child: CircularProgressIndicator(
          color: Warna.biruTua,
        ),
      );
    }

    if (_galatAwal != null) {
      return KotakGalat(
        judul: 'Gagal memuat beranda.',
        pesan: _galatAwal!,
        onUlang: _muatSemua,
      );
    }

    return RefreshIndicator(
      onRefresh: _muatSemua,
      color: Warna.biruTua,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          _kepala(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_daftarAnak.length > 1) ...[
                  _pemilihAnak(),
                  const SizedBox(height: 18),
                ],
                if (_daftarAnak.isEmpty) ...[
                  _kartuKosong(
                    'Akun ini belum memiliki profil anak. Tambahkan profil '
                    'anak untuk mulai membaca bersama.',
                  ),
                  const SizedBox(height: 12),
                  TombolPustakoo(
                    label: '+ Tambah Profil Anak',
                    onTap: () => _bukaProfilAnak(langsungTambah: true),
                  ),
                ] else if (_memuatDataAnak) ...[
                  _kartuMemuat(),
                ] else ...[
                  _bagianLanjutkan(),
                  const SizedBox(height: 24),
                  _kartuTips(),
                  const SizedBox(height: 24),
                  _kolomCari(),
                  const SizedBox(height: 10),
                  _bagianKategori(),
                  const SizedBox(height: 14),
                  _bagianRekomendasi(),
                  const SizedBox(height: 24),
                  _bagianMisi(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Banner sambutan menggunakan nama profil anak yang sedang aktif.
  Widget _kepala() {
    final anak = _anakAktif;
    final sapaan =
        anak == null ? 'Halo, Ayah & Bunda!' : 'Halo, ${anak.namaPanggilan}!';
    const keterangan = 'Yuk lanjut petualangan membaca hari ini!';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFF377BAE), Color(0xFF4A85B0)],
          ),
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26003A5A),
              blurRadius: 6,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final ringkas = constraints.maxWidth < 240;
            final maskot = Container(
              width: ringkas ? 52 : 66,
              height: ringkas ? 52 : 66,
              decoration: BoxDecoration(
                color: const Color(0x33FFFFFF),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(child: Panda(ukuran: ringkas ? 38 : 50)),
            );
            final teks = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(sapaan, style: gaya(23, warna: Colors.white)),
                    if (anak != null) _indikatorStreak(),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  keterangan,
                  style: gaya(14, warna: Colors.white, tinggi: 1.4),
                ),
              ],
            );
            if (ringkas) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [maskot, const SizedBox(height: 10), teks],
              );
            }
            return Row(
              children: [
                maskot,
                const SizedBox(width: 14),
                Expanded(child: teks),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Angka hanya ditampilkan jika data streak berhasil dimuat.
  Widget _indikatorStreak() {
    final streak = _streak;
    final aktif = (streak?.jumlahHari ?? 0) > 0;
    final label = streak != null
        ? '${streak.jumlahHari} Hari'
        : (_galatStreak ? '— Hari' : '...');
    final keterangan = streak != null
        ? 'Hari membaca berturut-turut: ${streak.jumlahHari}'
        : (_galatStreak
            ? 'Streak belum tersedia. Segarkan Beranda untuk mencoba lagi.'
            : 'Memuat aktivitas membaca');
    return Tooltip(
      message: keterangan,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF9E7),
          borderRadius: BorderRadius.circular(20),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 18,
                color: aktif ? const Color(0xFFF59E0B) : Colors.grey,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: gaya(12,
                    warna: aktif ? const Color(0xFFB45309) : Warna.abuGelap),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Pemilih profil apabila akun mempunyai lebih dari satu anak.
  Widget _pemilihAnak() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pilih profil anak',
          style: gaya(
            12,
            warna: Warna.biruGelap,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _daftarAnak.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final anak = _daftarAnak[i];
              final dipilih = anak.id == _anakAktifId;

              return ChoiceChip(
                label: Text(
                  anak.namaPanggilan,
                  style: gaya(
                    12,
                    warna: Warna.biruTua,
                  ),
                ),
                selected: dipilih,
                onSelected: (_) => _gantiAnak(anak),
                selectedColor: Warna.kuning,
                backgroundColor: Colors.white,
                side: const BorderSide(
                  color: Warna.biruTitik,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Riwayat berdasarkan progres terakhir setiap buku milik anak aktif.
  /// Bukan catatan semua sesi membaca.
  Future<void> _tampilkanRiwayatBaca() async {
    final anak = _anakAktif;
    if (anak == null || _memuatDataAnak) return;

    if (_galatProgres != null || _galatBuku != null) {
      _pesan('Riwayat belum dapat dimuat. Silakan coba lagi.');
      return;
    }

    final daftar = List<ProgresMembaca>.of(_progres);
    final bukuPerId = {for (final buku in _buku) buku.id: buku};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (konteksRiwayat) => SafeArea(
        top: false,
        child: FractionallySizedBox(
          heightFactor: 0.75,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Riwayat Membaca', style: gaya(19)),
                    ),
                    IconButton(
                      tooltip: 'Tutup riwayat',
                      onPressed: () => Navigator.pop(konteksRiwayat),
                      icon: const Icon(Icons.close, color: Warna.biruTua),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  itemCount: daftar.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Text(
                        daftar.isEmpty
                            ? 'Belum ada riwayat membaca ${anak.namaPanggilan}.'
                            : 'Progres terakhir setiap buku • ${anak.namaPanggilan}',
                        style: gaya(12, warna: Warna.biruGelap),
                      );
                    }
                    final progres = daftar[index - 1];
                    final buku = bukuPerId[progres.bukuId];
                    final total = buku?.jumlahHalaman;
                    final halaman = progres.halamanTampil(total);
                    final keterangan = progres.selesai
                        ? 'Selesai dibaca'
                        : total != null && total > 0
                            ? 'Halaman $halaman dari $total'
                            : 'Halaman $halaman';

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Warna.latar,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          if (buku != null)
                            _sampulBuku(buku, lebar: 56, tinggi: 72)
                          else
                            const SizedBox(
                              width: 56,
                              height: 72,
                              child: Icon(Icons.menu_book_outlined,
                                  color: Warna.biruTua),
                            ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  buku?.judul ?? 'Cerita tidak lagi tersedia',
                                  style: gaya(14),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  keterangan,
                                  style: gaya(12,
                                      warna: progres.selesai
                                          ? Warna.hijau
                                          : Warna.biruGelap),
                                ),
                                if (buku == null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Buku tidak dapat diakses saat ini.',
                                    style: gaya(11, warna: Warna.biruGelap),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bagianLanjutkan() {
    final lanjut = _lanjutan;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _judulBagian(
          'Terakhir Dibaca',
          aksi: 'Riwayat',
          onAksi: _tampilkanRiwayatBaca,
        ),
        const SizedBox(height: 10),
        if (_galatBuku != null || _galatProgres != null)
          _kartuGalatBagian(_galatBuku ?? _galatProgres!)
        else if (lanjut == null)
          _kartuKosong(
            'Tidak ada bacaan yang sedang berjalan. Pilih cerita dari '
            'rekomendasi di bawah atau buka Riwayat untuk melihat bacaan sebelumnya.',
          )
        else
          _kartuLanjutkan(lanjut),
      ],
    );
  }

  Widget _kartuLanjutkan(BacaanBerjalan lanjut) {
    final buku = lanjut.buku;
    final progres = lanjut.progres;
    final total = buku.jumlahHalaman;
    final halaman = progres.halamanTampil(total);

    // Persentase hanya dihitung jika jumlah halaman diketahui.
    final kemajuan = total != null && total > 0
        ? (halaman / total).clamp(0.0, 1.0).toDouble()
        : null;
    final kategori = buku.kategori?.nama;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFCDD5FA),
        borderRadius: BorderRadius.circular(18),
      ),
      child: LayoutBuilder(
        builder: (context, batas) {
          final sempit = batas.maxWidth < 260;
          final lebarSampul = batas.maxWidth >= 520 ? 108.0 : 78.0;
          final sampul = _sampulBuku(
            buku,
            lebar: lebarSampul,
            tinggi: lebarSampul * 1.42,
          );
          final informasi = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFDFF2FC),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  total != null && total > 0
                      ? 'Halaman $halaman dari $total'
                      : 'Halaman $halaman',
                  style: gaya(12),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                buku.judul,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: gaya(16, warna: Warna.biruGelap),
              ),
              if (kategori != null && kategori.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(kategori, style: gaya(12, warna: Warna.abuGelap)),
              ],
              const SizedBox(height: 12),
              if (kemajuan != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text('Progres Baca',
                          style: gaya(12, warna: Warna.abuGelap)),
                    ),
                    Text('${(kemajuan * 100).round()}%', style: gaya(13)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: kemajuan,
                    minHeight: 8,
                    backgroundColor: const Color(0xFFDFF2FC),
                    color: const Color(0xFF10B981),
                  ),
                ),
              ] else
                Text('Jumlah halaman belum diketahui',
                    style: gaya(12, warna: Warna.abuGelap)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _bukaBaca(buku),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDFF2FC),
                    foregroundColor: Warna.biruTua,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 12),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    buku.hargaPoin == 0
                        ? 'Lanjut Baca Bersama'
                        : 'Lihat Detail Buku',
                    textAlign: TextAlign.center,
                    style: gaya(13),
                  ),
                ),
              ),
            ],
          );

          if (sempit) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: sampul),
                const SizedBox(height: 12),
                informasi,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              sampul,
              const SizedBox(width: 14),
              Expanded(child: informasi),
            ],
          );
        },
      ),
    );
  }

  Widget _bagianRekomendasi() {
    if (_galatBuku != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _judulBagian('Rekomendasi Buku'),
          const SizedBox(height: 10),
          _kartuGalatBagian(_galatBuku!),
        ],
      );
    }

    final rekomendasi = _susunRekomendasi();
    final minat = _minatKategori;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _judulBagian(
          _sedangMenyaring ? 'Hasil Pencarian' : 'Rekomendasi Buku',
          aksi: 'Lihat semua',
          onAksi: () => _bukaPerpustakaan(kategoriId: _kategoriFilter),
        ),
        const SizedBox(height: 4),
        Text(
          _sedangMenyaring
              ? '${rekomendasi.length} cerita ditemukan'
              : minat.isEmpty
                  ? 'Pilihan dari semua cerita terbit'
                  : 'Sesuai minat: ${minat.map((k) => k.nama).join(', ')}',
          style: gaya(
            11,
            warna: Warna.biruGelap,
          ),
        ),
        if (_galatMinat != null && !_sedangMenyaring)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Minat anak belum dapat dimuat, memakai rekomendasi umum.',
              style: gaya(
                10,
                warna: Warna.biruGelap,
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (_buku.isEmpty)
          _kartuKosong(
            'Belum ada cerita yang diterbitkan saat ini.',
          )
        else if (rekomendasi.isEmpty)
          _kartuKosong(
              'Tidak ada cerita yang cocok dengan pencarian atau kategori.')
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final lebar = constraints.maxWidth;
              final jumlahKolom = lebar >= 900
                  ? 4
                  : lebar >= 620
                      ? 3
                      : lebar >= 270
                          ? 2
                          : 1;
              const jarak = 12.0;
              final lebarKartu =
                  (lebar - jarak * (jumlahKolom - 1)) / jumlahKolom;
              final skala = MediaQuery.textScalerOf(context);
              final tinggi = lebarKartu * 4 / 3 +
                  32 +
                  skala.scale(14) * 2.4 +
                  skala.scale(12) * 2.4 +
                  skala.scale(10) * 1.2;
              return GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: jumlahKolom,
                  crossAxisSpacing: jarak,
                  mainAxisSpacing: 18,
                  mainAxisExtent: tinggi,
                ),
                itemCount: rekomendasi.length,
                itemBuilder: (context, i) => _kartuBuku(rekomendasi[i]),
              );
            },
          ),
      ],
    );
  }

  Widget _kartuBuku(Buku buku) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => _tampilkanDetailBuku(buku),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: SampulBukuPerpustakaan(buku: buku, tampilkanHarga: true),
          ),
          const SizedBox(height: 10),
          Text(
            buku.judul,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: gaya(14),
          ),
          if (buku.keteranganSingkat.isNotEmpty)
            Text(
              buku.keteranganSingkat,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: gaya(
                11,
                warna: Warna.biruGelap,
              ),
            ),
          if (buku.tanpaHalaman)
            Text(
              'Cerita belum tersedia',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: gaya(
                10,
                warna: Warna.abuGelap,
              ),
            )
          else if (buku.jumlahHalamanBelumDiketahui)
            Text(
              'Jumlah halaman belum diketahui',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: gaya(
                10,
                warna: Warna.abuGelap,
              ),
            ),
        ],
      ),
    );
  }

  /// Sampul menggunakan widget yang sama dengan Perpustakaan.
  Widget _sampulBuku(Buku buku, {double? lebar, double? tinggi}) {
    return SizedBox(
      width: lebar ?? 56,
      height: tinggi ?? 72,
      child: SampulBukuPerpustakaan(buku: buku),
    );
  }

  Widget _kartuTips() {
    // Tips editorial sederhana, bukan statistik kesehatan yang tidak terverifikasi.
    const tips = [
      'Luangkan waktu membaca bersama anak. Setelah selesai, ajak anak menceritakan kembali bagian favoritnya.',
      'Biarkan anak memilih cerita yang disukai. Tanyakan apa yang menurutnya akan terjadi pada halaman berikutnya.',
      'Saat bertemu kata baru, jelaskan maknanya dengan contoh sederhana dari kehidupan sehari-hari.',
      'Bacalah bergantian dan beri anak kesempatan bertanya tentang tokoh atau gambar dalam cerita.',
      'Coba membaca bersama selama 15 menit sebelum tidur jika waktunya memungkinkan.',
      'Ajak anak menghubungkan cerita dengan pengalaman sehari-hari, tanpa terburu-buru mengoreksi jawabannya.',
      'Apresiasi usaha anak memahami cerita dan nikmati waktu membaca bersama.',
    ];
    final tip = tips[DateTime.now().weekday - 1];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
              color: Color(0x14003A5A), blurRadius: 3, offset: Offset(0, 2))
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CircleAvatar(
            radius: 22,
            backgroundColor: Color(0xFFFFF0C2),
            child: Icon(Icons.lightbulb_rounded, color: Color(0xFFC76D00)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Tips Bunda & Ayah', style: gaya(15)),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Warna.krem,
                          borderRadius: BorderRadius.circular(8)),
                      child: Text('Hari Ini',
                          style: gaya(11, warna: const Color(0xFFA35400))),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(tip,
                    style: gaya(13, warna: Warna.abuGelap, tinggi: 1.45)
                        .copyWith(fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kolomCari() {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(30),
      borderSide: const BorderSide(color: Warna.biruMuda, width: 2),
    );
    return TextField(
      controller: _pencarian,
      onChanged: (_) => setState(() {}),
      style: gaya(14),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Cari cerita...',
        hintStyle: gaya(14),
        prefixIcon: const Icon(Icons.search, color: Warna.biruTua),
        suffixIcon: _pencarian.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Hapus pencarian',
                icon: const Icon(Icons.clear, color: Warna.biruTua),
                onPressed: () => setState(_pencarian.clear),
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
            borderSide: const BorderSide(color: Warna.biruTua, width: 2)),
      ),
    );
  }

  Widget _chipKategori(String nama, int? id) {
    final aktif = _kategoriFilter == id;
    return ChoiceChip(
      label: Text(nama, style: gaya(13)),
      selected: aktif,
      onSelected: (_) => setState(() => _kategoriFilter = id),
      showCheckmark: false,
      selectedColor: Warna.kuning,
      backgroundColor: Colors.white,
      side: BorderSide(color: aktif ? Warna.kuning : Warna.biruMuda, width: 2),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
    );
  }

  Widget _bagianKategori() {
    if (_galatKategori != null) return _kartuGalatBagian(_galatKategori!);
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      }),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _chipKategori('Semua', null),
            for (final kategori in _kategori) ...[
              const SizedBox(width: 6),
              _chipKategori(kategori.nama, kategori.id),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bagianMisi() {
    final daftar = _misi.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _judulBagian('Misi Membaca'),
        const SizedBox(height: 10),
        if (_galatMisi != null)
          _kartuGalatBagian(_galatMisi!)
        else if (daftar.isEmpty)
          _kartuKosong(
            'Belum ada misi membaca untuk saat ini.',
          )
        else
          for (final item in daftar) _kartuMisi(item),
      ],
    );
  }

  Widget _kartuMisi(MisiAnak item) {
    final selesai = item.selesai;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: Warna.krem,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.flag_rounded,
                  size: 18,
                  color: Warna.emas,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.misi.judul,
                  style: gaya(14),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: selesai ? Warna.hijauMuda : Warna.biruTitik,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  item.keteranganStatus,
                  style: gaya(
                    10,
                    warna: selesai ? Warna.hijau : Warna.biruTua,
                  ),
                ),
              ),
            ],
          ),
          if (item.misi.deskripsi != null) ...[
            const SizedBox(height: 6),
            Text(
              item.misi.deskripsi!,
              style: gaya(
                11,
                warna: Warna.biruGelap,
                tinggi: 1.3,
              ),
            ),
          ],
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: item.kemajuan,
              minHeight: 8,
              backgroundColor: Warna.biruTitik,
              color: selesai ? Warna.hijau : Warna.emas,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                item.misi.target > 0
                    ? '${item.progresSaatIni} dari ${item.misi.target}'
                    : 'Target belum ditentukan',
                style: gaya(
                  11,
                  warna: Warna.biruGelap,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.stars_rounded,
                size: 14,
                color: Warna.emas,
              ),
              const SizedBox(width: 4),
              Text(
                '${item.misi.hadiahPoin} poin',
                style: gaya(11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _judulBagian(
    String judul, {
    String? aksi,
    VoidCallback? onAksi,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            judul,
            style: gaya(17),
          ),
        ),
        if (aksi != null)
          TextButton(
            onPressed: onAksi,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
              ),
              minimumSize: const Size(0, 32),
            ),
            child: Text(
              aksi,
              style: gaya(
                11,
                warna: Warna.biruGelap,
              ),
            ),
          ),
      ],
    );
  }

  Widget _kartuMemuat() {
    final anak = _anakAktif;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Warna.biruTua,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Memuat data ${anak?.namaPanggilan ?? 'anak'}...',
              style: gaya(12, warna: Warna.biruGelap),
            ),
          ),
        ],
      ),
    );
  }

  /// Empty state ketika data berhasil diambil tetapi isinya kosong.
  Widget _kartuKosong(String pesan) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Warna.biruTitik,
        ),
      ),
      child: Text(
        pesan,
        style: gaya(
          12,
          warna: Warna.biruGelap,
          tinggi: 1.4,
        ),
      ),
    );
  }

  /// Error state per bagian agar bagian lain tetap dapat tampil.
  Widget _kartuGalatBagian(String pesan) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Warna.biruTitik,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Gagal memuat bagian ini.',
            style: gaya(
              12,
              warna: Warna.biruTua,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            pesan,
            style: gaya(
              11,
              warna: Warna.biruGelap,
              tinggi: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: 140,
            child: TombolPustakoo(
              label: 'Coba lagi',
              onTap: _muatSemua,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // NAVIGASI BAWAH
  // ---------------------------------------------------------------------------

  /// Navigasi bawah sesuai desain Figma Pustakoo.
  Widget _navigasiBawah() {
    const List<IconData> ikonNav = [
      Icons.home_outlined,
      Icons.menu_book_outlined,
      Icons.pie_chart_outline,
      Icons.star_outlined,
    ];

    const List<String> labelNav = [
      'Beranda',
      'Perpustakaan',
      'Progres',
      'Poin',
    ];

    return NavigasiBawahPustakoo(
      onTap: [
        () {},
        () => _bukaPerpustakaan(),
        () => _bukaProgres(),
        _bukaPoin,
      ],
      ikon: ikonNav,
      label: labelNav,
      indexAktif: 0,
    );
  }
}
