import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/sampul_cerita.dart';
import 'baca_buku.dart';
import 'layanan_beranda.dart';
import 'model_belajar.dart';
import 'model_buku.dart';
import 'model_misi.dart';
import 'navigasi_bawah_pustakoo.dart';
import 'perpustakaan.dart';
import 'poin_penukaran.dart';
import 'navigasi_bawah_pustakoo.dart';
import 'perpustakaan.dart';
import 'tema_pustakoo.dart';

/// Layar Progres Belajar.
///
/// Susunannya mengikuti desain: ringkasan skor kuis + buku yang sudah
/// ditamatkan, kartu "Lanjutkan Membaca", daftar "Progres Misi", dan
/// "Rekomendasi Buku Cerita".
class ProgresBelajar extends StatefulWidget {
  final int anakId;

  const ProgresBelajar({super.key, required this.anakId});

  @override
  State<ProgresBelajar> createState() => _ProgresBelajarState();
}

class _ProgresBelajarState extends State<ProgresBelajar> {
  final _supabase = Supabase.instance.client;
  final _layanan = LayananBeranda();

  bool _memuat = true;
  String? _error;
  String _namaAnak = 'Teman';
  int _poin = 0;

  List<Buku> _buku = [];
  List<ProgresMembaca> _progres = [];
  List<MisiAnak> _misi = [];
  List<RiwayatKuis> _skor = [];

  static const _warnaSampul = <Color>[
    Warna.kuning,
    Color(0xFFF8D7E6),
    Warna.hijauMuda,
    Warna.biruTitik,
  ];

  static const _warnaMisi = <Color>[
    Warna.krem,
    Color(0xFFE7E1FA),
    Warna.hijauMuda,
  ];

  static const _ikonMisi = <IconData>[
    Icons.auto_stories_rounded,
    Icons.quiz_rounded,
    Icons.emoji_events_rounded,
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
      _memuat = true;
      _error = null;
    });

    try {
      final anak = await _supabase
          .from('anak')
          .select('nama_panggilan, poin')
          .eq('id', widget.anakId)
          .limit(1);

      final dataAnak = anak.isNotEmpty ? anak.first : null;

      final skor = await _muatSkor();
      final buku = await _muatBuku();
      final progres = await _muatProgres();
      final misi = await _muatMisi();

      if (!mounted) return;

      setState(() {
        _namaAnak = (dataAnak?['nama_panggilan'] as String?) ?? 'Teman';
        _poin = (dataAnak?['poin'] as num?)?.toInt() ?? 0;
        _skor = skor;
        _buku = buku;
        _progres = progres;
        _misi = misi;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = _pesanGalat(e);
        _memuat = false;
      });
    }
  }

  /// Nilai kuis per percobaan, dikelompokkan per kuis.
  Future<List<RiwayatKuis>> _muatSkor() async {
    final riwayat = await _supabase
        .from('riwayat_kuis')
        .select('kuis_id, percobaan_ke, nilai')
        .eq('anak_id', widget.anakId)
        .order('percobaan_ke');

    final perKuis = <int, List<TitikSkor>>{};
    for (final r in riwayat) {
      perKuis
          .putIfAbsent((r['kuis_id'] as num).toInt(), () => [])
          .add(TitikSkor.dariJson(Map<String, dynamic>.from(r)));
    }

    if (perKuis.isEmpty) return [];

    final kuis = await _supabase
        .from('kuis')
        .select('id, judul')
        .inFilter('id', perKuis.keys.toList());

    final judulKuis = <int, String>{
      for (final k in kuis)
        (k['id'] as num).toInt(): (k['judul'] as String?) ?? 'Kuis',
    };

    final hasil = <RiwayatKuis>[];
    perKuis.forEach((id, daftarTitik) {
      final rk = RiwayatKuis(judulKuis[id] ?? 'Kuis');
      for (final t in daftarTitik) {
        rk.tambah(t);
      }
      hasil.add(rk);
    });

    // Kuis dengan nilai terbaik tampil lebih dulu.
    hasil.sort((a, b) => _nilaiTerbaik(b).compareTo(_nilaiTerbaik(a)));
    return hasil;
  }

  Future<List<Buku>> _muatBuku() async {
    try {
      return await _layanan.ambilBukuTerbit();
    } catch (_) {
      return <Buku>[];
    }
  }

  Future<List<ProgresMembaca>> _muatProgres() async {
    try {
      return await _layanan.ambilProgresMembaca(widget.anakId);
    } catch (_) {
      return <ProgresMembaca>[];
    }
  }

  Future<List<MisiAnak>> _muatMisi() async {
    try {
      return await _layanan.ambilMisiAnak(widget.anakId);
    } catch (_) {
      return <MisiAnak>[];
    }
  }

  String _pesanGalat(Object e) {
    if (e is PostgrestException) {
      return 'Server tidak dapat diakses (${e.message}).';
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  // ---------------------------------------------------------------------------
  // DATA TURUNAN
  // ---------------------------------------------------------------------------

  static int _nilaiTerbaik(RiwayatKuis s) {
    final titik = s.titik;
    if (titik.isEmpty) return 0;
    return titik
        .map((t) => t.nilai)
        .reduce((a, b) => a > b ? a : b)
        .round();
  }

  int get _nilaiTerbaikSemua => _skor.isEmpty ? 0 : _nilaiTerbaik(_skor.first);

  Buku? _cariBuku(int id) {
    for (final b in _buku) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// Buku yang sudah selesai dibaca, urut sesuai riwayat progres.
  List<Buku> get _bukuSelesai {
    final hasil = <Buku>[];
    for (final p in _progres) {
      if (!p.selesai) continue;
      final buku = _cariBuku(p.bukuId);
      if (buku != null && !hasil.contains(buku)) hasil.add(buku);
    }
    return hasil;
  }

  /// Bacaan yang sedang berjalan (belum selesai), terbaru lebih dulu.
  ({Buku buku, ProgresMembaca progres})? get _lanjutan {
    for (final p in _progres) {
      if (p.selesai) continue;
      final buku = _cariBuku(p.bukuId);
      if (buku != null) return (buku: buku, progres: p);
    }
    return null;
  }

  /// Dua cerita terbit yang belum ditamatkan, untuk bagian rekomendasi.
  List<Buku> get _rekomendasi {
    final selesai = _bukuSelesai.map((b) => b.id).toSet();
    return _buku.where((b) => !selesai.contains(b.id)).take(2).toList();
  }

  // ---------------------------------------------------------------------------
  // INTERAKSI
  // ---------------------------------------------------------------------------

  Future<void> _baca(Buku buku) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BacaBuku(
          anakId: widget.anakId,
          bukuId: buku.id,
          judul: buku.judul,
  // ---------------------------------------------------------------------------
  // NAVIGASI BAWAH (sama dengan Beranda dan Perpustakaan)
  // ---------------------------------------------------------------------------

  /// Kembali ke Beranda (layar paling bawah di tumpukan halaman).
  void _keBeranda() {
    Navigator.popUntil(context, (route) => route.isFirst);
  }

  /// Membuka Perpustakaan di atas Beranda.
  void _bukaPerpustakaan() {
    // Navigator diambil dulu karena layar ini ikut tertutup saat popUntil.
    final navigator = Navigator.of(context);
    final anakId = widget.anakId;

    navigator.popUntil((route) => route.isFirst);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => Perpustakaan(anakId: anakId),
      ),
    );
  }

  void _infoPoin() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Fitur poin masih dalam pengembangan.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _navigasiBawah() {
    return NavigasiBawahPustakoo(
      onTap: [
        () => _keBeranda(),
        () => _bukaPerpustakaan(),
        () {},
        () => _infoPoin(),
      ],
      ikon: const [
        Icons.home_outlined,
        Icons.menu_book_outlined,
        Icons.pie_chart_outline,
        Icons.star_outlined,
      ],
      label: const ['Beranda', 'Perpustakaan', 'Progres', 'Poin'],
      indexAktif: 2,
    );
  }

  // HEADER HALAMAN
  Widget _kepala() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 12, 20, 22),
      decoration: const BoxDecoration(
        color: Warna.biruMuda,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(28),
        ),
      ),
    );

    if (mounted) await _muat();
  }

  Future<void> _bukaPoin() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PoinPenukaranPage(anakId: widget.anakId),
      ),
    );

    if (mounted) await _muat();
  }

  void _keBeranda() {
    Navigator.of(context).popUntil((rute) => rute.isFirst);
  }

  void _kePerpustakaan() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => Perpustakaan(anakId: widget.anakId),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAMPILAN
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
    return Container(
      width: double.infinity,
      color: Warna.biruMuda,
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      child: Row(
        children: [
          Text(
            'Pustakoo',
            style: gaya(20, warna: Colors.white),
          ),
          const Spacer(),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _bukaPoin,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: Warna.emas,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.stars_rounded,
                    size: 14,
                    color: Warna.biruTua,
                  ),
                  const SizedBox(width: 5),
                  Text('$_poin Poin', style: gaya(13)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Warna.kuning,
              shape: BoxShape.circle,
            ),
            child: Text(
              _namaAnak.isEmpty ? '?' : _namaAnak[0].toUpperCase(),
              style: gaya(15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _isi() {
    if (_memuat) {
      return const Center(
        child: CircularProgressIndicator(color: Warna.biruTua),
      );
    }

    if (_error != null) {
      return KotakGalat(
        judul: 'Gagal memuat progres.',
        pesan: _error!,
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
          _kepala(),
          const SizedBox(height: 14),
          for (final s in _skor) ...[
            _kartuSkor(s),
            const SizedBox(height: 14),
          ],
          _kartuBukuSelesai(),
          const SizedBox(height: 20),
          _judulBagian('Lanjutkan Membaca'),
          const SizedBox(height: 10),
          _kartuLanjutan(),
          const SizedBox(height: 20),
          _judulBagian('Progres Misi'),
          const SizedBox(height: 10),
          if (_misi.isEmpty)
            _kartuKosong('Belum ada misi untuk profil ini.')
          else
            for (var i = 0; i < _misi.length && i < 3; i++)
              _kartuMisi(_misi[i], i),
          const SizedBox(height: 20),
          _judulBagian('Rekomendasi Buku Cerita'),
          const SizedBox(height: 10),
          _gridRekomendasi(),
        ],
      ),
    );
  }

  Widget _kepala() {
    final sempurna = _nilaiTerbaikSemua >= 100;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Progres Belajar $_namaAnak',
            style: gaya(19),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: sempurna ? const Color(0xFFDDF3E4) : Warna.biruTitik,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            sempurna ? 'Sempurna!' : 'Semangat!',
            style: gaya(
              11,
              warna: sempurna ? Warna.hijau : Warna.biruTua,
            ),
          ),
        ),
      ],
    );
  }

  Widget _judulBagian(String judul) {
    return Text(judul, style: gaya(17));
  }

  Widget _kartuPutih({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE9F0F5)),
      ),
      child: child,
    );
  }

  Widget _kartuKosong(String pesan) {
    return _kartuPutih(
      child: Text(
        pesan,
        style: gaya(12, warna: Warna.biruGelap, tinggi: 1.4),
      ),
    );
  }

  // SKOR KUIS ----------------------------------------------------------------

  Widget _kartuSkor(RiwayatKuis s) {
    final tampil = s.terakhir(8);
    final terbaik = _nilaiTerbaik(s);

    return _kartuPutih(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Skor Kuis: ${s.judul}',
                  style: gaya(14),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF9E7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF5DF91)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.stars_rounded,
                      size: 13,
                      color: Color(0xFFB58A18),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Nilai $terbaik',
                      style: gaya(11, warna: const Color(0xFFB58A18)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Makin sering membaca, pemahaman $_namaAnak makin keren!',
            style: gaya(11.5, warna: Warna.biruGelap),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F8FC),
              borderRadius: BorderRadius.circular(18),
            ),
            child: SizedBox(
              height: 160,
              width: double.infinity,
              child: CustomPaint(painter: _GrafikSkor(tampil)),
            ),
          ),
        ],
      ),
    );
  }

  // BUKU SELESAI -------------------------------------------------------------

  Widget _kartuBukuSelesai() {
    final daftar = _bukuSelesai;

    return _kartuPutih(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BUKU YANG SUDAH DITAMATKAN:',
            style: gaya(11, warna: const Color(0xFF718096)),
          ),
          const SizedBox(height: 12),
          if (daftar.isEmpty)
            Text(
              'Belum ada buku yang ditamatkan.',
              style: gaya(12, warna: Warna.biruGelap),
            )
          else
            for (var i = 0; i < daftar.length; i++) ...[
              _barisBukuSelesai(daftar[i], i),
              if (i != daftar.length - 1) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _barisBukuSelesai(Buku buku, int urutan) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAFC),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _warnaSampul[urutan % _warnaSampul.length],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(buku.hurufAwal, style: gaya(15)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  buku.judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gaya(12.5),
                ),
                const SizedBox(height: 2),
                Text(
                  buku.kategori?.nama ?? 'Selesai dibaca',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gaya(10.5, warna: Warna.biruGelap),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF20B28C),
            size: 21,
          ),
        ],
      ),
    );
  }

  // LANJUTKAN MEMBACA --------------------------------------------------------

  Widget _kartuLanjutan() {
    final lanjut = _lanjutan;

    if (lanjut == null) {
      return _kartuKosong(
        'Belum ada bacaan yang sedang berjalan. Pilih cerita dari '
        'rekomendasi di bawah untuk memulai.',
      );
    }

    final buku = lanjut.buku;
    final progres = lanjut.progres;
    final total = buku.jumlahHalaman;
    final adaTotal = total != null && total > 0;
    final halaman = progres.halamanTampil(total);

    final kemajuan = adaTotal
        ? (halaman / total).clamp(0.0, 1.0).toDouble()
        : null;

    final sisaHalaman = adaTotal ? (total - halaman).clamp(1, total) : 1;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Warna.biruMuda,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _sampul(buku, lebar: 58, tinggi: 72),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            buku.judul,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: gaya(15.5),
                          ),
                        ),
                        if (kemajuan != null)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              '${(kemajuan * 100).round()}%',
                              style: gaya(10.5),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      adaTotal
                          ? 'Halaman $halaman dari $total Halaman'
                          : 'Halaman ${progres.halamanTerakhir}',
                      style: gaya(10.5, warna: Warna.biruGelap),
                    ),
                    const SizedBox(height: 8),
                    if (kemajuan != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: kemajuan,
                          minHeight: 9,
                          backgroundColor: Colors.white,
                          color: Warna.emas,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 13,
                color: Warna.biruGelap,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Tinggal ${sisaHalaman * 2} menit lagi!',
                  style: gaya(10.5, warna: Warna.biruGelap),
                ),
              ),
              Material(
                color: Warna.kuning,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _baca(buku),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    child: Row(
                      children: [
                        Text('Lanjut Baca', style: gaya(11.5)),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 13,
                          color: Warna.biruTua,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // PROGRES MISI -------------------------------------------------------------

  Widget _kartuMisi(MisiAnak item, int urutan) {
    final selesai = item.selesai;
    final persen = (item.kemajuan * 100).round();
    final unit = item.misi.judul.toLowerCase().contains('kuis')
        ? 'kuis'
        : 'cerita';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selesai ? const Color(0xFFCBEDD3) : const Color(0xFFE9F0F5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _warnaMisi[urutan % _warnaMisi.length],
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _ikonMisi[urutan % _ikonMisi.length],
                  size: 17,
                  color: Warna.biruTua,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.misi.judul, style: gaya(13)),
                    if (item.misi.deskripsi != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.misi.deskripsi!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: gaya(10.5, warna: Warna.biruGelap),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (selesai)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 13,
                      color: Warna.hijau,
                    ),
                    const SizedBox(width: 3),
                    Text('Selesai', style: gaya(10.5, warna: Warna.hijau)),
                  ],
                )
              else
                _chipPoin('+${item.misi.hadiahPoin} Poin'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  item.misi.target > 0
                      ? '${item.progresSaatIni} dari ${item.misi.target} $unit'
                      : 'Target belum ditentukan',
                  style: gaya(10.5, warna: Warna.biruGelap),
                ),
              ),
              if (!selesai)
                Text(
                  '$persen%',
                  style: gaya(10.5, warna: Warna.biruTua),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDDF3E4),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '+${item.misi.hadiahPoin} Poin Diterima',
                    style: gaya(9.5, warna: Warna.hijau),
                  ),
                ),
            ],
          ),
          if (!selesai) ...[
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: item.kemajuan,
                minHeight: 8,
                backgroundColor: const Color(0xFFE6EFF6),
                color: Warna.biruTua,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chipPoin(String teks) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Warna.kuning,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(teks, style: gaya(10)),
    );
  }

  // REKOMENDASI --------------------------------------------------------------

  Widget _gridRekomendasi() {
    final daftar = _rekomendasi;

    if (daftar.isEmpty) {
      return _kartuKosong('Belum ada cerita lain yang bisa direkomendasikan.');
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final jumlahKolom = constraints.maxWidth >= 620 ? 3 : 2;

        return GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: jumlahKolom,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.60,
          ),
          itemCount: daftar.length,
          itemBuilder: (context, i) => _kartuRekomendasi(daftar[i], i),
        );
      },
    );
  }

  Widget _kartuRekomendasi(Buku buku, int urutan) {
    final warna = _warnaSampul[(buku.id + urutan) % _warnaSampul.length];
    final berbayar = (buku.hargaPoin ?? 0) > 0;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE9F0F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      color: warna,
                      child: Center(
                        child: Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Text(buku.hurufAwal, style: gaya(22)),
                        ),
                      ),
                    ),
                  ),
                ),
                if (berbayar)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Warna.biruTua,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.stars_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${buku.hargaPoin} Poin',
                            style: gaya(9.5, warna: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (buku.kategori != null)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        buku.kategori!.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: gaya(9.5, warna: Warna.biruTua),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            buku.judul,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: gaya(13),
          ),
          if (buku.keteranganSingkat.isNotEmpty)
            Text(
              buku.keteranganSingkat,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: gaya(10, warna: Warna.biruGelap),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 32,
            child: Material(
              color: berbayar ? Warna.krem : const Color(0xFFE8F2FA),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: berbayar ? _bukaPoin : () => _baca(buku),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (berbayar) ...[
                        const Icon(
                          Icons.lock_rounded,
                          size: 11,
                          color: Warna.biruTua,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        berbayar ? 'Tukar Poin' : 'Buka Buku',
                        style: gaya(11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sampul(Buku buku, {required double lebar, required double tinggi}) {
    final url = buku.gambarSampul;

    return SizedBox(
      width: lebar,
      height: tinggi,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: (url == null || url.trim().isEmpty)
            ? Container(
                color: Colors.white,
                alignment: Alignment.center,
                child: Text(buku.hurufAwal, style: gaya(20)),
              )
            : SampulCerita(
                sumber: url,
                lebar: lebar,
                tinggi: tinggi,
                radius: BorderRadius.circular(12),
                warnaIkon: Warna.biruTua,
              ),
      ),
    );
  }

  // NAVIGASI BAWAH -----------------------------------------------------------

  Widget _navigasiBawah() {
    return NavigasiBawahPustakoo(
      onTap: [
        _keBeranda,
        _kePerpustakaan,
        () {},
        _bukaPoin,
      ],
      ikon: const [
        Icons.home_outlined,
        Icons.menu_book_outlined,
        Icons.pie_chart_outline,
        Icons.star_outlined,
      ],
      label: const ['Beranda', 'Perpustakaan', 'Progres', 'Poin'],
      indexAktif: 2,
  @override
  Widget build(BuildContext context) {
    return KerangkaSeluler(
      child: Column(
        children: [
          Expanded(child: _isi()),
          _navigasiBawah(),
        ],
      ),
    );
  }
}

/// Grafik garis nilai kuis per percobaan.
class _GrafikSkor extends CustomPainter {
  final List<TitikSkor> _data;

  _GrafikSkor(this._data);

  void _teks(
    Canvas canvas,
    String isi,
    Offset tengah,
    double ukuran, {
    Color warna = Warna.biruGelap,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: isi, style: gaya(ukuran, warna: warna)),
      textDirection: TextDirection.ltr,
    )..layout();

    tp.paint(
      canvas,
      Offset(tengah.dx - tp.width / 2, tengah.dy - tp.height / 2),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_data.isEmpty) return;

    const padX = 32.0;
    const atas = 30.0;
    const bawah = 28.0;

    final lebar = size.width - padX * 2;
    final tinggi = size.height - atas - bawah;

    final nilaiMaks = _data
        .map((t) => t.nilai)
        .reduce((a, b) => a > b ? a : b);
    final indeksJuara = _data.indexWhere((t) => t.nilai == nilaiMaks);

    Offset posisi(int i) {
      final x = _data.length == 1
          ? size.width / 2
          : padX + lebar * i / (_data.length - 1);

      final nilai = _data[i].nilai.clamp(0, 100);
      final y = atas + tinggi * (1 - nilai / 100);

      return Offset(x, y);
    }

    final garis = Paint()
      ..color = Warna.biruTua
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final garisPanduan = Paint()
      ..color = const Color(0xFFDCE8F0)
      ..strokeWidth = 1;

    for (var i = 0; i < 3; i++) {
      final y = atas + tinggi * i / 2;
      canvas.drawLine(
        Offset(padX, y),
        Offset(size.width - padX, y),
        garisPanduan,
      );
    }

    for (var i = 0; i < _data.length - 1; i++) {
      canvas.drawLine(posisi(i), posisi(i + 1), garis);
    }

    final isi = Paint()..color = Warna.emas;
    final tepi = Paint()
      ..color = Warna.biruTua
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < _data.length; i++) {
      final p = posisi(i);

      canvas.drawCircle(p, 7, isi);
      canvas.drawCircle(p, 7, tepi);

      _teks(
        canvas,
        _data[i].nilai.round().toString(),
        Offset(p.dx, p.dy - 18),
        12,
        warna: Warna.biruTua,
      );

      final juara = i == indeksJuara && _data.length > 1;
      _teks(
        canvas,
        'Ke-${_data[i].ke}${juara ? ' (juara)' : ''}',
        Offset(p.dx, size.height - 8),
        10,
        warna: juara ? Warna.biruTua : Warna.biruGelap,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GrafikSkor lama) => true;
}
  bool shouldRepaint(covariant _GrafikSkor lama) {
    return true;
  }
}
