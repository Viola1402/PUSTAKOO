// Entry uji: menjalankan halaman Poin & Penukaran Poin dengan data palsu,
// tanpa menyentuh Supabase. Jalankan dengan:
//   flutter run -d chrome -t lib/preview_poin.dart
//
// Navigasi di sini meniru pola yang dipakai Beranda (_bukaPoin) dan
// Perpustakaan (_bukaPoin): pushReplacement untuk Perpustakaan/Progres dan
// popUntil(rute.isFirst) untuk Beranda.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'layanan_poin.dart';
import 'model_poin.dart';
import 'navigasi_bawah_pustakoo.dart';
import 'poin_penukaran.dart';
import 'tema_pustakoo.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Pohon aksesibilitas selalu aktif supaya halaman bisa diperiksa di browser.
  SemanticsBinding.instance.ensureSemantics();
  runApp(const _AplikasiUji());
}

class _AplikasiUji extends StatelessWidget {
  const _AplikasiUji();

  @override
  Widget build(BuildContext context) {
    final layanan = LayananPoinUji();

    return MaterialApp(
      title: 'Pustakoo (data uji)',
      debugShowCheckedModeBanner: false,
      home: _BerandaUji(layanan: layanan),
    );
  }
}

/// Layanan poin dengan data uji di memori.
class LayananPoinUji extends LayananPoin {
  LayananPoinUji()
      : super(supabase: SupabaseClient('http://127.0.0.1:1', 'kunci-uji')) {
    _transaksi.addAll([
      TransaksiPoin(
        id: 1,
        jumlahPoin: 50,
        jenis: 'kuis',
        keterangan: 'Kuis Hutan Pelangi',
        waktu: DateTime.now().subtract(const Duration(hours: 3)),
      ),
      TransaksiPoin(
        id: 2,
        jumlahPoin: 80,
        jenis: 'misi',
        keterangan: 'Misi membaca 3 cerita',
        waktu: DateTime.now().subtract(const Duration(days: 1)),
      ),
      TransaksiPoin(
        id: 3,
        jumlahPoin: -120,
        jenis: 'penukaran_buku',
        keterangan: 'Membuka cerita Si Kucing Pemalu · buku:2',
        waktu: DateTime.now().subtract(const Duration(days: 2)),
      ),
    ]);
  }

  int _saldo = 300;
  int jumlahTukar = 0;

  final Set<int> _terbuka = {2};
  final List<TransaksiPoin> _transaksi = [];

  PoinAnak get anak => PoinAnak(
        id: 1,
        namaPanggilan: 'Rani',
        namaOrangTua: 'Bunda',
        poin: _saldo,
      );

  @override
  Future<PoinAnak> ambilAnak(int anakId) async => anak;

  @override
  Future<List<TransaksiPoin>> ambilTransaksi(
    int anakId, {
    int batas = 80,
  }) async {
    return List<TransaksiPoin>.from(_transaksi);
  }

  @override
  Future<List<BukuTukar>> ambilBukuTukar(
    int anakId, {
    List<TransaksiPoin>? transaksi,
  }) async {
    final data = <Map<String, dynamic>>[
      {
        'id': 1,
        'judul': 'Hutan Pelangi',
        'tingkat_membaca': 'Menengah',
        'harga_poin': 120,
        'kategori': {'nama': 'Petualangan'},
      },
      {
        'id': 3,
        'judul': 'Kancil dan Buaya',
        'tingkat_membaca': 'Pemula',
        'harga_poin': 250,
        'kategori': {'nama': 'Cerita Rakyat'},
      },
      {
        'id': 4,
        'judul': 'Malin Kundang',
        'tingkat_membaca': 'Lanjut',
        'harga_poin': 400,
        'kategori': {'nama': 'Legenda'},
      },
      {
        'id': 2,
        'judul': 'Si Kucing Pemalu',
        'tingkat_membaca': 'Pemula',
        'harga_poin': 180,
        'kategori': {'nama': 'Hewan'},
      },
    ];

    return data
        .map(
          (json) => BukuTukar.dariJson(
            json,
            sudahTerbuka: _terbuka.contains(json['id'] as int),
          ),
        )
        .toList();
  }

  @override
  Future<PoinAnak> tukarBuku({
    required PoinAnak anak,
    required BukuTukar buku,
  }) async {
    if (_saldo < buku.hargaPoin) {
      throw PoinKurangException(
        saldo: _saldo,
        harga: buku.hargaPoin,
        selisih: buku.hargaPoin - _saldo,
      );
    }

    jumlahTukar++;
    _saldo -= buku.hargaPoin;
    _terbuka.add(buku.id);
    _transaksi.insert(
      0,
      TransaksiPoin(
        id: 100 + jumlahTukar,
        jumlahPoin: -buku.hargaPoin,
        jenis: 'penukaran_buku',
        keterangan: 'Membuka cerita ${buku.judul} · buku:${buku.id}',
        waktu: DateTime.now(),
      ),
    );

    return this.anak;
  }
}

/// Beranda tiruan dengan pola navigasi yang sama seperti Beranda asli.
class _BerandaUji extends StatefulWidget {
  const _BerandaUji({required this.layanan});

  final LayananPoinUji layanan;

  @override
  State<_BerandaUji> createState() => _BerandaUjiState();
}

class _BerandaUjiState extends State<_BerandaUji> {
  bool _membukaPoin = false;

  Future<void> _bukaPoin() async {
    if (_membukaPoin) return;
    _membukaPoin = true;

    final anak = widget.layanan.anak;
    final navigator = Navigator.of(context);

    try {
      await navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PoinPenukaranPage(
            anakId: anak.id,
            namaAnakAwal: anak.namaPanggilan,
            poinAwal: anak.poin,
            layanan: widget.layanan,
            onPerpustakaan: () => navigator.pushReplacement<void, void>(
              MaterialPageRoute<void>(
                builder: (_) => _HalamanTujuan(
                  nama: 'Perpustakaan',
                  layanan: widget.layanan,
                ),
              ),
            ),
            onProgres: () => navigator.pushReplacement<void, void>(
              MaterialPageRoute<void>(
                builder: (_) => _HalamanTujuan(
                  nama: 'Progres Belajar',
                  layanan: widget.layanan,
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      _membukaPoin = false;
    }

    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final anak = widget.layanan.anak;

    return KerangkaSeluler(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: Warna.biruMuda,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Beranda (data uji)',
                    style: gaya(16, warna: Warna.biruTua),
                  ),
                ),
                InkWell(
                  key: const ValueKey('lencana-poin'),
                  borderRadius: BorderRadius.circular(20),
                  onTap: _bukaPoin,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Warna.persik,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('${anak.poin} Poin', style: gaya(14)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Data uji: Rani · 300 poin', style: gaya(14)),
                  const SizedBox(height: 6),
                  Text(
                    'Halaman poin memakai layanan palsu, jadi tidak ada '
                    'query ke Supabase.',
                    style: gaya(12, warna: Warna.biruGelap, tinggi: 1.4),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    key: const ValueKey('buka-poin'),
                    onPressed: _bukaPoin,
                    child: const Text('Buka Poin'),
                  ),
                ],
              ),
            ),
          ),
          NavigasiBawahPustakoo(
            onTap: [
              () {},
              () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => _HalamanTujuan(
                        nama: 'Perpustakaan',
                        layanan: widget.layanan,
                      ),
                    ),
                  ),
              () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => _HalamanTujuan(
                        nama: 'Progres Belajar',
                        layanan: widget.layanan,
                      ),
                    ),
                  ),
              _bukaPoin,
            ],
            ikon: const [
              Icons.home_outlined,
              Icons.menu_book_outlined,
              Icons.pie_chart_outline,
              Icons.star_outlined,
            ],
            label: const ['Beranda', 'Perpustakaan', 'Progres', 'Poin'],
            indexAktif: 0,
          ),
        ],
      ),
    );
  }
}

/// Halaman tujuan tiruan (Perpustakaan/Progres) dengan pola buka poin
/// seperti Perpustakaan asli.
class _HalamanTujuan extends StatelessWidget {
  const _HalamanTujuan({required this.nama, required this.layanan});

  final String nama;
  final LayananPoinUji layanan;

  Future<void> _bukaPoin(BuildContext context) async {
    final navigator = Navigator.of(context);
    final anak = layanan.anak;

    await navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PoinPenukaranPage(
          anakId: anak.id,
          namaAnakAwal: anak.namaPanggilan,
          poinAwal: anak.poin,
          layanan: layanan,
          onBeranda: () => navigator.popUntil((rute) => rute.isFirst),
          onProgres: () => navigator.pushReplacement<void, void>(
            MaterialPageRoute<void>(
              builder: (_) => _HalamanTujuan(
                nama: 'Progres Belajar',
                layanan: layanan,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Warna.latar,
      appBar: AppBar(
        backgroundColor: Warna.biruMuda,
        foregroundColor: Warna.biruTua,
        title: Text('$nama (tujuan uji)', style: gaya(15)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Halaman tujuan: $nama', style: gaya(15)),
            const SizedBox(height: 12),
            ElevatedButton(
              key: const ValueKey('buka-poin-tujuan'),
              onPressed: () => _bukaPoin(context),
              child: const Text('Buka Poin dari sini'),
            ),
          ],
        ),
      ),
    );
  }
}
