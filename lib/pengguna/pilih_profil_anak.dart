import 'package:flutter/material.dart';

import 'layanan_profil_anak.dart';
import 'model_anak.dart';
import 'tema_pustakoo.dart';

/// Halaman untuk memilih dan mengelola profil anak.
class PilihProfilAnak extends StatefulWidget {
  final String? namaOrangTua;
  final bool tampilkanTombolKembali;

  final Future<void> Function(BuildContext, Anak) onPilihAnak;
  final Future<void> Function(BuildContext, Anak) onKelolaAnak;
  final Future<void> Function(BuildContext) onTambahAnak;
  final Future<void> Function(BuildContext) onKeluar;

  const PilihProfilAnak({
    super.key,
    this.namaOrangTua,
    this.tampilkanTombolKembali = false,
    required this.onPilihAnak,
    required this.onKelolaAnak,
    required this.onTambahAnak,
    required this.onKeluar,
  });

  @override
  State<PilihProfilAnak> createState() => _PilihProfilAnakState();
}

class _PilihProfilAnakState extends State<PilihProfilAnak> {
  final LayananProfilAnak _layanan = LayananProfilAnak();

  List<Anak> _daftarAnak = [];
  bool _memuat = true;
  bool _adaKesalahan = false;
  bool _sedangMemproses = false;

  @override
  void initState() {
    super.initState();
    _muatData();
  }

  /// Mengambil daftar profil anak dari Supabase.
  Future<void> _muatData() async {
    if (!mounted) return;

    setState(() {
      _memuat = true;
      _adaKesalahan = false;
    });

    try {
      final daftar = await _layanan.ambilDaftarAnak();

      if (!mounted) return;

      setState(() {
        _daftarAnak = daftar;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _adaKesalahan = true;
        _memuat = false;
      });
    }
  }

  /// Menentukan nama orang tua untuk sapaan.
  String get _sapaan {
    final nama = widget.namaOrangTua?.trim();

    if (nama != null && nama.isNotEmpty) {
      return nama;
    }

    if (_daftarAnak.isNotEmpty) {
      final namaProfil = _daftarAnak.first.namaOrangTua?.trim();

      if (namaProfil != null && namaProfil.isNotEmpty) {
        return namaProfil;
      }
    }

    return 'Ayah/Bunda';
  }

  /// Menjalankan aksi dan mencegah tombol ditekan berulang.
  Future<void> _jalankanAksi(
    Future<void> Function() aksi, {
    bool muatUlang = true,
  }) async {
    if (_sedangMemproses) return;

    setState(() {
      _sedangMemproses = true;
    });

    try {
      await aksi();

      if (mounted && muatUlang) {
        await _muatData();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Terjadi kesalahan. Silakan coba kembali.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sedangMemproses = false;
        });
      }
    }
  }

  /// Menyerahkan konfirmasi dan proses logout kepada halaman pemanggil.
  Future<void> _keluarAkun() async {
    await _jalankanAksi(
      () => widget.onKeluar(context),
      muatUlang: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return KerangkaSeluler(
      child: Column(
        children: [
          Stack(
            children: [
              _header(),
              if (widget.tampilkanTombolKembali)
                Positioned(
                  top: 0,
                  left: 8,
                  child: IconButton(
                    tooltip: 'Kembali ke Beranda',
                    onPressed: _sedangMemproses
                        ? null
                        : () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back,
                      color: Warna.biruTua,
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            child: _isiHalaman(),
          ),
        ],
      ),
    );
  }

  /// Bagian atas halaman sesuai desain Figma.
  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 36),
      decoration: const BoxDecoration(
        color: Warna.biruMuda,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(26),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'Halo, $_sapaan!',
            textAlign: TextAlign.center,
            style: gaya(26),
          ),
          const SizedBox(height: 6),
          Text(
            'Siapa yang mau membaca hari ini?',
            textAlign: TextAlign.center,
            style: gaya(16),
          ),
        ],
      ),
    );
  }

  /// Menampilkan kondisi loading, error, atau daftar profil.
  Widget _isiHalaman() {
    if (_memuat) {
      return const Center(
        child: CircularProgressIndicator(
          color: Warna.biruTua,
        ),
      );
    }

    if (_adaKesalahan) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: Warna.biruTua,
                size: 44,
              ),
              const SizedBox(height: 12),
              Text(
                'Profil anak gagal dimuat.',
                style: gaya(16),
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: _muatData,
                child: Text(
                  'Coba Lagi',
                  style: gaya(14),
                ),
              ),
              TextButton(
                onPressed: _sedangMemproses ? null : _keluarAkun,
                child: Text(
                  'Keluar akun',
                  style: gaya(14),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _muatData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: [
          if (_daftarAnak.isEmpty)
            _profilKosong()
          else
            ..._daftarAnak.map(
              (anak) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _kartuAnak(anak),
              ),
            ),
          const SizedBox(height: 8),
          _tombolTambahProfil(),
          const SizedBox(height: 16),
          TextButton(
            onPressed: _sedangMemproses ? null : _keluarAkun,
            child: Text(
              'Keluar akun',
              style: gaya(16),
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu profil menggunakan data asli dari model Anak.
  Widget _kartuAnak(Anak anak) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _sedangMemproses
            ? null
            : () => _jalankanAksi(
                  () => widget.onPilihAnak(context, anak),
                ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Warna.kuning,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  anak.hurufAwal,
                  style: gaya(24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      anak.namaPanggilan,
                      style: gaya(19),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      anak.keteranganUsia,
                      style: gaya(13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Warna.persik,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${anak.poin} Poin',
                      style: gaya(13),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 34,
                    child: ElevatedButton(
                      onPressed: _sedangMemproses
                          ? null
                          : () => _jalankanAksi(
                                () => widget.onKelolaAnak(
                                  context,
                                  anak,
                                ),
                              ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Warna.kuning,
                        foregroundColor: Warna.biruTua,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        'Kelola',
                        style: gaya(13),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tampilan ketika orang tua belum memiliki profil anak.
  Widget _profilKosong() {
    return Container(
      padding: const EdgeInsets.all(24),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.child_care_rounded,
            size: 48,
            color: Warna.biruTua,
          ),
          const SizedBox(height: 12),
          Text(
            'Belum ada profil anak',
            style: gaya(18),
          ),
          const SizedBox(height: 6),
          Text(
            'Tambahkan profil anak untuk mulai membaca bersama.',
            style: gaya(14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// Tombol menuju formulir penambahan profil anak.
  Widget _tombolTambahProfil() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: _sedangMemproses
            ? null
            : () => _jalankanAksi(
                  () => widget.onTambahAnak(context),
                ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Warna.kuning,
          foregroundColor: Warna.biruTua,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        child: Text(
          '+ Tambah Profil Anak',
          style: gaya(18),
        ),
      ),
    );
  }
}
