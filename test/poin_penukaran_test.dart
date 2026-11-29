import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/pengguna/layanan_poin.dart';
import 'package:flutter_application_1/pengguna/model_poin.dart';
import 'package:flutter_application_1/pengguna/poin_penukaran.dart';

/// Layanan poin dengan data uji di memori (tanpa jaringan).
///
/// Memakai `implements` supaya tidak membuat `SupabaseClient` yang
/// menjalankan timer auto-refresh auth di dalam widget test.
class LayananPoinUji implements LayananPoin {
  int saldo = 300;
  int jumlahTukar = 0;
  final Set<int> terbuka = {2};

  PoinAnak get anak => PoinAnak(
      id: 1, namaPanggilan: 'Rani', namaOrangTua: 'Bunda', poin: saldo);

  @override
  Future<PoinAnak> ambilAnak(int anakId) async => anak;

  @override
  Future<List<TransaksiPoin>> ambilTransaksi(
    int anakId, {
    int batas = 80,
  }) async {
    return [
      TransaksiPoin(
        id: 1,
        jumlahPoin: 50,
        jenis: 'kuis',
        keterangan: 'Kuis Hutan Pelangi',
        waktu: DateTime(2026, 11, 29, 8),
      ),
      TransaksiPoin(
        id: 2,
        jumlahPoin: -120,
        jenis: 'penukaran_buku',
        keterangan: 'Membuka cerita Si Kucing Pemalu · buku:2',
        waktu: DateTime(2026, 11, 28, 8),
      ),
    ];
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
            sudahTerbuka: terbuka.contains(json['id'] as int),
          ),
        )
        .toList();
  }

  @override
  Future<PoinAnak> tukarBuku({
    required PoinAnak anak,
    required BukuTukar buku,
  }) async {
    jumlahTukar++;
    saldo -= buku.hargaPoin;
    terbuka.add(buku.id);
    return this.anak;
  }
}

class _PengamatNavigasi extends NavigatorObserver {
  int push = 0;
  int pop = 0;
  int replace = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => push++;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => pop++;

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      replace++;
}

/// Host yang meniru pola `_bukaPoin` Beranda: penjaga tap ganda, push biasa,
/// lalu pushReplacement untuk Perpustakaan/Progres.
class _HostBeranda extends StatefulWidget {
  const _HostBeranda({required this.layanan, required this.pengamat});

  final LayananPoinUji layanan;
  final _PengamatNavigasi pengamat;

  @override
  State<_HostBeranda> createState() => _HostBerandaState();
}

class _HostBerandaState extends State<_HostBeranda> {
  bool _membukaPoin = false;

  Future<void> _bukaPoin() async {
    if (_membukaPoin) return;
    _membukaPoin = true;

    final navigator = Navigator.of(context);
    final anak = widget.layanan.anak;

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
                builder: (_) => const _Tujuan(nama: 'Perpustakaan'),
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
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          key: const ValueKey('buka-poin'),
          onPressed: _bukaPoin,
          child: const Text('Buka Poin'),
        ),
      ),
    );
  }
}

class _Tujuan extends StatelessWidget {
  const _Tujuan({required this.nama});

  final String nama;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(child: Text('Halaman $nama')),
    );
  }
}

Widget _aplikasiUji(Widget home) {
  return MaterialApp(home: home);
}

void main() {
  setUp(() {
    // Ukuran layar ponsel supaya kartu cerita dan dialog tampil wajar.
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.physicalSize = const Size(430, 1200);
    binding.platformDispatcher.views.first.devicePixelRatio = 1;
  });

  tearDown(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.resetPhysicalSize();
    binding.platformDispatcher.views.first.resetDevicePixelRatio();
  });

  Future<void> bukaTabTukar(WidgetTester tester) async {
    await tester.tap(find.text('Tukar Cerita'));
    await tester.pumpAndSettle();
  }

  Future<void> bukaDialog(WidgetTester tester) async {
    await bukaTabTukar(tester);
    final tombol = find.text('Tukar Poin').first;
    await tester.ensureVisible(tombol);
    await tester.pumpAndSettle();
    await tester.tap(tombol);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'popup konfirmasi menampilkan rincian poin dan Batal tidak '
      'memotong poin', (tester) async {
    final layanan = LayananPoinUji();

    await tester.pumpWidget(
      _aplikasiUji(
        PoinPenukaranPage(
          anakId: 1,
          namaAnakAwal: 'Rani',
          poinAwal: 300,
          layanan: layanan,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await bukaDialog(tester);

    expect(find.text('Tukar Poin Rani?'), findsOneWidget);
    expect(find.text('Poin Rani saat ini'), findsOneWidget);
    expect(find.text('Poin yang ditukar'), findsOneWidget);
    expect(find.text('-120 Poin'), findsWidgets);
    expect(find.text('Sisa poin setelah ditukar'), findsOneWidget);
    expect(find.text('180 Poin'), findsOneWidget);
    expect(find.text('Ya, Tukar Poin'), findsOneWidget);
    // Kartu cerita di dalam dialog memuat judul dan kategori • tingkat.
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Petualangan • Menengah'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    expect(find.text('Tukar Poin Rani?'), findsNothing);
    expect(layanan.jumlahTukar, 0);
    expect(layanan.saldo, 300);
  });

  testWidgets('Ya, Tukar Poin memanggil penukaran dan menampilkan umpan balik',
      (tester) async {
    final layanan = LayananPoinUji();

    await tester.pumpWidget(
      _aplikasiUji(
        PoinPenukaranPage(
          anakId: 1,
          namaAnakAwal: 'Rani',
          poinAwal: 300,
          layanan: layanan,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await bukaDialog(tester);
    await tester.tap(find.text('Ya, Tukar Poin'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(layanan.jumlahTukar, 1);
    expect(layanan.saldo, 180);
    expect(find.textContaining('Berhasil membuka "Hutan Pelangi"'),
        findsOneWidget);
    // Setelah penukaran, halaman memuat ulang data dengan saldo baru.
    expect(find.text('180 Poin'), findsWidgets);
  });

  testWidgets('tap Poin dua kali hanya membuka satu halaman', (tester) async {
    final layanan = LayananPoinUji();
    final pengamat = _PengamatNavigasi();

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [pengamat],
        home: _HostBeranda(layanan: layanan, pengamat: pengamat),
      ),
    );
    await tester.pumpAndSettle();

    final tombol = find.byKey(const ValueKey('buka-poin'));
    await tester.tap(tombol);
    // Tap kedua terjadi sebelum frame berikutnya; tombol lama bisa sudah
    // tertutup rute baru sehingga peringatan hit-test diabaikan.
    await tester.tap(tombol, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.byType(PoinPenukaranPage), findsOneWidget);
    // 1 push untuk halaman Poin (rute host sudah dihitung sebagai push awal).
    expect(pengamat.push, 2);
  });

  testWidgets('tombol Perpustakaan di halaman Poin mengganti halaman tanpa pop',
      (tester) async {
    final layanan = LayananPoinUji();
    final pengamat = _PengamatNavigasi();

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [pengamat],
        home: _HostBeranda(layanan: layanan, pengamat: pengamat),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('buka-poin')));
    await tester.pumpAndSettle();
    expect(find.byType(PoinPenukaranPage), findsOneWidget);

    await tester.tap(find.text('Perpustakaan'));
    await tester.pumpAndSettle();

    expect(find.text('Halaman Perpustakaan'), findsOneWidget);
    expect(find.byType(PoinPenukaranPage), findsNothing);
    expect(pengamat.replace, 1);
    expect(pengamat.pop, 0);
  });

  testWidgets('tombol Beranda di halaman Poin menutup halaman satu kali',
      (tester) async {
    final layanan = LayananPoinUji();
    final pengamat = _PengamatNavigasi();

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [pengamat],
        home: _HostBeranda(layanan: layanan, pengamat: pengamat),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('buka-poin')));
    await tester.pumpAndSettle();

    final popSebelum = pengamat.pop;
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();

    expect(find.byType(PoinPenukaranPage), findsNothing);
    expect(find.byKey(const ValueKey('buka-poin')), findsOneWidget);
    expect(pengamat.pop - popSebelum, 1);
  });
}
