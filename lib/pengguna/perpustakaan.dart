import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'detail_buku.dart';
import 'filter_buku.dart';
import 'layanan_beranda.dart';
import 'model_buku.dart';
import 'model_kategori.dart';
import 'navigasi_bawah_pustakoo.dart';
import 'poin_penukaran.dart';
import 'progres_belajar.dart';
import 'tema_pustakoo.dart';

class Perpustakaan extends StatefulWidget {
  final int anakId;
  final int? kategoriAwal;

  const Perpustakaan({super.key, required this.anakId, this.kategoriAwal});

  @override
  State<Perpustakaan> createState() => _PerpustakaanState();
}

class _PerpustakaanState extends State<Perpustakaan> {
  final _layanan = LayananBeranda();
  final _pencarian = TextEditingController();
  List<Buku> _buku = [];
  List<Kategori> _kategori = [];
  int? _kategoriId;
  bool _memuat = true;
  String? _galat;
  int _versi = 0;
  bool _membukaHalaman = false;

  @override
  void initState() {
    super.initState();
    _kategoriId = widget.kategoriAwal;
    _muat();
  }

  @override
  void dispose() {
    _pencarian.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    final versi = ++_versi;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final buku = await _layanan.ambilBukuTerbit();
      final kategori = await _layanan.ambilKategori();
      if (!mounted || versi != _versi) return;
      setState(() {
        _buku = buku;
        _kategori = [
          ...kategori
        ]..sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));
        if (!_kategori.any((k) => k.id == _kategoriId)) _kategoriId = null;
        _memuat = false;
      });
    } catch (_) {
      if (!mounted || versi != _versi) return;
      setState(() {
        _galat = 'Koleksi belum dapat dimuat. Periksa koneksi lalu coba lagi.';
        _memuat = false;
      });
    }
  }

  List<Buku> get _hasil {
    final List<FilterBuku> filter = [
      if (_kategoriId == null)
        const FilterSemua()
      else
        FilterKategori(_kategoriId!),
      FilterPencarian(_pencarian.text),
    ];
    return saringKoleksi(_buku, filter);
  }

  Future<void> _bukaDetail(Buku buku) async {
    if (_membukaHalaman) return;
    _membukaHalaman = true;
    bool? kePoin;
    try {
      FocusScope.of(context).unfocus();
      kePoin = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
        builder: (_) => DetailBuku(
          buku: buku,
          anakId: widget.anakId,
          tampilkanTombolPoin: true,
        ),
      ));
    } finally {
      _membukaHalaman = false;
    }
    if (!mounted) return;
    if (kePoin == true) {
      await _bukaPoin();
    } else {
      await _muat();
    }
  }

  Future<void> _bukaProgres() async {
    if (_membukaHalaman) return;
    _membukaHalaman = true;
    try {
      FocusScope.of(context).unfocus();
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => ProgresBelajar(anakId: widget.anakId),
      ));
    } finally {
      _membukaHalaman = false;
    }
  }

  /// Membuka layar Poin & Penukaran Poin milik profil anak aktif.
  ///
  /// - Beranda: satu operasi popUntil ke rute akar (tanpa pop beruntun).
  /// - Perpustakaan: callback null sehingga halaman Poin hanya ditutup sekali.
  /// - Progres: pushReplacement agar halaman Poin tidak tertinggal.
  Future<void> _bukaPoin() async {
    if (_membukaHalaman) return;
    _membukaHalaman = true;
    try {
      FocusScope.of(context).unfocus();
      final navigator = Navigator.of(context);

      await navigator.push<void>(MaterialPageRoute<void>(
        builder: (_) => PoinPenukaranPage(
          anakId: widget.anakId,
          onBeranda: () => navigator.popUntil((rute) => rute.isFirst),
          onProgres: () => navigator.pushReplacement<void, void>(
            MaterialPageRoute<void>(
              builder: (_) => ProgresBelajar(anakId: widget.anakId),
            ),
          ),
        ),
      ));
    } finally {
      _membukaHalaman = false;
    }
  }

  Widget _kepala() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 30, 18, 30),
      decoration: const BoxDecoration(
        color: Warna.biruMuda,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Row(
        children: [
          const Panda(ukuran: 70),
          const SizedBox(width: 17),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Perpustakaan', style: gaya(22)),
                const SizedBox(height: 4),
                Text('Pilih cerita favoritmu',
                    style: gaya(14, warna: Warna.biruGelap)),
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

  Widget _chip(String teks, int? id) {
    final aktif = _kategoriId == id;
    return ChoiceChip(
      label: Text(teks, style: gaya(13)),
      selected: aktif,
      onSelected: (_) => setState(() => _kategoriId = id),
      showCheckmark: false,
      selectedColor: Warna.kuning,
      backgroundColor: Colors.white,
      side: BorderSide(color: aktif ? Warna.kuning : Warna.biruMuda, width: 2),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
    );
  }

  Widget _filterKategori() {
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
            _chip('Semua', null),
            for (final kategori in _kategori) ...[
              const SizedBox(width: 6),
              _chip(kategori.nama, kategori.id),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kartu(Buku buku) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _bukaDetail(buku),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: SampulBukuPerpustakaan(buku: buku, tampilkanHarga: true),
          ),
          const SizedBox(height: 8),
          Text(buku.judul,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: gaya(14, tinggi: 1.2)),
          const SizedBox(height: 3),
          Text(buku.keteranganSingkat,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: gaya(12, tinggi: 1.2)),
          if (buku.tanpaHalaman)
            Text('Cerita belum tersedia',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gaya(10, warna: Warna.abuGelap, tinggi: 1.2)),
        ],
      ),
    );
  }

  Widget _koleksi() {
    final hasil = _hasil;
    if (hasil.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
            child: Text(
          _buku.isEmpty
              ? 'Belum ada cerita yang diterbitkan.'
              : 'Tidak ada cerita yang cocok.',
          style: gaya(14),
          textAlign: TextAlign.center,
        )),
      );
    }
    return LayoutBuilder(
      builder: (context, batas) {
        final lebar = batas.maxWidth;
        final kolom = lebar >= 900
            ? 4
            : lebar >= 620
                ? 3
                : lebar >= 270
                    ? 2
                    : 1;
        const jarak = 12.0;
        final lebarKartu = (lebar - jarak * (kolom - 1)) / kolom;
        final skala = MediaQuery.textScalerOf(context);
        final tinggi = lebarKartu * 4 / 3 +
            28 +
            skala.scale(14) * 2.4 +
            skala.scale(12) * 2.4 +
            skala.scale(10) * 1.2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: kolom,
            crossAxisSpacing: jarak,
            mainAxisSpacing: 18,
            mainAxisExtent: tinggi,
          ),
          itemCount: hasil.length,
          itemBuilder: (_, i) => _kartu(hasil[i]),
        );
      },
    );
  }

  Widget _isi() {
    if (_memuat) {
      return const Center(
        child: CircularProgressIndicator(color: Warna.biruTua),
      );
    }
    if (_galat != null) {
      return Center(
        child: SingleChildScrollView(
          child: KotakGalat(
            judul: 'Gagal memuat perpustakaan.',
            pesan: _galat!,
            onUlang: _muat,
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: Warna.biruTua,
      onRefresh: _muat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          _kepala(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _kolomCari(),
                const SizedBox(height: 10),
                _filterKategori(),
                const SizedBox(height: 16),
                _koleksi(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navigasi() {
    return NavigasiBawahPustakoo(
      onTap: [
        () => Navigator.pop(context),
        () {},
        _bukaProgres,
        _bukaPoin,
      ],
      ikon: const [
        Icons.home_outlined,
        Icons.menu_book_outlined,
        Icons.pie_chart_outline,
        Icons.star_outlined
      ],
      label: const ['Beranda', 'Perpustakaan', 'Progres', 'Poin'],
      indexAktif: 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    return KerangkaSeluler(
      child: LayoutBuilder(
        builder: (context, batas) {
          // Sisakan ruang untuk isi saat viewport menyusut, misalnya
          // ketika keyboard terbuka atau ukuran browser sedang diubah.
          final tampilkanNavigasi = batas.maxHeight >= 160;
          return Column(
            children: [
              Expanded(child: _isi()),
              if (tampilkanNavigasi) _navigasi(),
            ],
          );
        },
      ),
    );
  }
}
