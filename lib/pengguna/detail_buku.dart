import 'package:flutter/material.dart';

import '../widgets/sampul_cerita.dart';
import 'baca_buku.dart';
import 'model_buku.dart';
import 'tema_pustakoo.dart';

/// Sampul bersama untuk koleksi dan detail, memakai gambar dari database.
class SampulBukuPerpustakaan extends StatelessWidget {
  final Buku buku;
  final bool tampilkanHarga;
  final BoxFit fit;

  const SampulBukuPerpustakaan({
    super.key,
    required this.buku,
    this.tampilkanHarga = false,
    this.fit = BoxFit.cover,
  });

  static const _warnaSampul = <Color>[
    Warna.persik,
    Color(0xFFF8D7E6),
    Warna.hijauMuda,
    Warna.biruTitik,
  ];

  // Khusus detail: tampilkan gambar utuh tanpa mengubah widget bersama.
  Widget _gambarUtuh(String sumber, Color warna) {
    final alamat = sumber.trim();
    Widget gambarKosong() => const Center(
          child: Icon(Icons.menu_book, color: Warna.biruTua, size: 48),
        );

    final Widget gambar;
    if (alamat.startsWith(awalanDataGambar)) {
      final bytes = byteDariSampul(alamat);
      gambar = bytes == null
          ? gambarKosong()
          : Image.memory(
              bytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => gambarKosong(),
            );
    } else {
      gambar = Image.network(
        alamat,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => gambarKosong(),
      );
    }
    return ColoredBox(color: warna, child: gambar);
  }

  @override
  Widget build(BuildContext context) {
    final warna = _warnaSampul[buku.id % _warnaSampul.length];
    final harga = buku.hargaPoin;
    return LayoutBuilder(
      builder: (context, batas) {
        final sisi = batas.biggest.shortestSide;
        final ukuran = sisi * 0.40;
        final sumber = buku.gambarSampul;
        return ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (sumber == null || sumber.trim().isEmpty)
                ColoredBox(
                  color: warna,
                  child: Center(
                    child: Container(
                      width: ukuran,
                      height: ukuran,
                      padding: EdgeInsets.all(ukuran * 0.15),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child:
                              Text(buku.hurufAwal, style: gaya(ukuran * 0.62)),
                        ),
                      ),
                    ),
                  ),
                )
              else if (fit == BoxFit.contain)
                _gambarUtuh(sumber, warna)
              else
                SampulCerita(
                  sumber: sumber,
                  lebar: batas.maxWidth,
                  tinggi: batas.maxHeight,
                  radius: BorderRadius.circular(18),
                  warnaLatar: warna,
                  warnaIkon: Warna.biruTua,
                ),
              if (tampilkanHarga && harga != 0)
                Positioned(
                  top: 8,
                  right: 8,
                  left: 8,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Warna.biruTua,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lock_outline,
                                size: 14, color: Colors.white),
                            const SizedBox(width: 4),
                            Text(
                                harga == null
                                    ? 'Akses belum pasti'
                                    : '$harga Poin',
                                style: gaya(11, warna: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class DetailBuku extends StatefulWidget {
  final Buku buku;
  final int anakId;
  final bool tampilkanTombolPoin;

  const DetailBuku({
    super.key,
    required this.buku,
    required this.anakId,
    this.tampilkanTombolPoin = false,
  });

  @override
  State<DetailBuku> createState() => _DetailBukuState();
}

class _DetailBukuState extends State<DetailBuku> {
  bool _membukaBaca = false;

  Future<void> _bukaBaca() async {
    final buku = widget.buku;
    // Akses langsung hanya untuk buku gratis. Buku berbayar memakai
    // alur penukaran/baca dari halaman Poin sampai kepemilikan terverifikasi.
    if (_membukaBaca ||
        buku.hargaPoin != 0 ||
        buku.tanpaHalaman ||
        buku.status != 'diterbitkan') {
      return;
    }
    setState(() => _membukaBaca = true);
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => BacaBuku(
            anakId: widget.anakId,
            bukuId: buku.id,
            judul: buku.judul,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _membukaBaca = false);
    }
  }

  Widget _label(String teks, {bool utama = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: utama ? Warna.kuning : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: utama ? null : Border.all(color: Warna.biruMuda, width: 2),
      ),
      child: Text(teks, style: gaya(13)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final buku = widget.buku;
    final harga = buku.hargaPoin;
    final adaSampul = buku.gambarSampul?.trim().isNotEmpty ?? false;
    final bisaBaca = harga == 0 &&
        !buku.tanpaHalaman &&
        buku.status == 'diterbitkan' &&
        !_membukaBaca;
    final String labelTombol;
    final String? catatan;
    if (buku.tanpaHalaman) {
      labelTombol = 'Cerita belum tersedia';
      catatan = 'Buku ini belum mempunyai halaman cerita.';
    } else if (harga == null) {
      labelTombol = 'Akses belum tersedia';
      catatan = 'Harga buku belum dapat dipastikan.';
    } else if (harga > 0) {
      labelTombol = widget.tampilkanTombolPoin
          ? 'Buka Menu Poin'
          : 'Tukar dengan $harga Poin';
      catatan = widget.tampilkanTombolPoin
          ? 'Harga cerita: $harga poin. Buka tab Tukar Cerita untuk menukar atau membaca cerita yang sudah terbuka.'
          : 'Buka menu Poin untuk memeriksa akses cerita.';
    } else {
      labelTombol = 'Mulai Membaca';
      catatan = buku.jumlahHalamanBelumDiketahui
          ? 'Jumlah halaman belum diketahui.'
          : null;
    }

    return KerangkaSeluler(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back, color: Warna.biruTua),
              label: Text('Kembali', style: gaya(14)),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: adaSampul ? 360 : 600),
              child: AspectRatio(
                aspectRatio: adaSampul ? 3 / 4 : 1.38,
                child: SampulBukuPerpustakaan(
                  buku: buku,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(buku.judul, style: gaya(24)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (buku.kategori != null)
                _label(buku.kategori!.nama, utama: true),
              if (buku.tingkatMembaca != null) _label(buku.tingkatMembaca!),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sinopsis', style: gaya(16)),
                const SizedBox(height: 8),
                Text(buku.deskripsi ?? 'Sinopsis belum tersedia.',
                    style: gaya(14, tinggi: 1.45)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (buku.punyaHalaman)
            Text('${buku.jumlahHalaman} halaman', style: gaya(13)),
          // Hadiah poin tidak ditampilkan karena sumber datanya belum pasti.
          if (catatan != null) ...[
            const SizedBox(height: 8),
            Text(catatan, style: gaya(12, warna: Warna.abuGelap, tinggi: 1.4)),
          ],
          const SizedBox(height: 24),
          TombolPustakoo(
            label: labelTombol,
            onTap: bisaBaca
                ? _bukaBaca
                : widget.tampilkanTombolPoin &&
                        harga != null &&
                        harga > 0 &&
                        !buku.tanpaHalaman &&
                        buku.status == 'diterbitkan'
                    ? () => Navigator.of(context).pop(true)
                    : null,
          ),
        ],
      ),
    );
  }
}
