import 'package:flutter/material.dart';

import 'layanan_profil_anak.dart';
import 'model_anak.dart';
import 'tema_pustakoo.dart';

/// Formulir yang digunakan untuk menambah dan mengubah profil anak.
class FormulirProfilAnak extends StatefulWidget {
  final Anak? anak;
  final String? namaOrangTua;

  const FormulirProfilAnak({
    super.key,
    this.anak,
    this.namaOrangTua,
  });

  @override
  State<FormulirProfilAnak> createState() => _FormulirProfilAnakState();
}

class _FormulirProfilAnakState extends State<FormulirProfilAnak> {
  final _formKey = GlobalKey<FormState>();
  final _layanan = LayananProfilAnak();

  late final TextEditingController _namaOrangTua;
  late final TextEditingController _namaPanggilan;

  late int _usia;

  bool _menyimpan = false;

  // Menentukan apakah formulir digunakan untuk mengedit profil.
  bool get _modeEdit => widget.anak != null;

  static const _warnaLatar = Color(0xFFF5F6FC);
  static const _warnaInput = Color(0xFFEDF1FC);
  static const _warnaHeader = Color(0xFFE5EEFC);
  static const _warnaEmas = Color(0xFFFFC126);
  static const _warnaTeks = Color(0xFF142436);

  @override
  void initState() {
    super.initState();

    _namaOrangTua = TextEditingController(
      text: widget.anak?.namaOrangTua ?? widget.namaOrangTua ?? '',
    );

    _namaPanggilan = TextEditingController(
      text: widget.anak?.namaPanggilan ?? '',
    );

    _usia = widget.anak?.usia ?? 7;
  }

  @override
  void dispose() {
    _namaOrangTua.dispose();
    _namaPanggilan.dispose();
    super.dispose();
  }

  /// Memeriksa agar nama tidak boleh kosong.
  String? _validasiNama(String? nilai) {
    if (nilai == null || nilai.trim().isEmpty) {
      return 'Bagian ini wajib diisi.';
    }

    return null;
  }

  /// Mengubah usia melalui tombol tambah dan kurang.
  void _ubahUsia(int nilai) {
    if (_menyimpan) return;

    setState(() {
      _usia = nilai.clamp(3, 12).toInt();
    });
  }

  /// Menyimpan profil melalui RPC Supabase.
  Future<void> _simpanProfil() async {
    if (_menyimpan) return;

    if (!_formKey.currentState!.validate()) return;

    if (_usia < 3 || _usia > 12) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Silakan pilih usia antara 3 sampai 12 tahun.',
          ),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _menyimpan = true;
    });

    try {
      final int anakId;

      if (_modeEdit) {
        anakId = await _layanan.ubahProfilAnak(
          anakId: widget.anak!.id,
          namaOrangTua: _namaOrangTua.text.trim(),
          namaPanggilan: _namaPanggilan.text.trim(),
          usia: _usia,
        );
      } else {
        anakId = await _layanan.tambahProfilAnak(
          namaOrangTua: _namaOrangTua.text.trim(),
          namaPanggilan: _namaPanggilan.text.trim(),
          usia: _usia,
        );
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _modeEdit
                ? 'Profil anak berhasil diperbarui.'
                : 'Profil anak berhasil ditambahkan.',
          ),
        ),
      );

      // Mengembalikan ID anak kepada halaman sebelumnya.
      Navigator.of(context).pop(anakId);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Profil gagal disimpan. Silakan coba kembali.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _menyimpan = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return KerangkaSeluler(
      child: Container(
        color: _warnaLatar,
        child: Column(
          children: [
            _bilahAtas(),
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  children: [
                    _header(),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          _kartuNama(
                            judul: 'Nama Orang Tua',
                            controller: _namaOrangTua,
                            petunjuk: 'Masukkan nama orang tua',
                            deskripsi: 'Nama Bunda/Ayah untuk sapaan '
                                'hangat di aplikasi Pustakoo.',
                            ikon: Icons.family_restroom,
                            ikonInput: Icons.favorite,
                            warnaIkon: const Color(0xFFC9E4FA),
                          ),
                          const SizedBox(height: 20),
                          _kartuNama(
                            judul: 'Nama Panggilan Anak',
                            controller: _namaPanggilan,
                            petunjuk: 'Masukkan nama panggilan',
                            deskripsi: 'Nama ini akan digunakan untuk '
                                'menyapa si kecil saat membaca.',
                            ikon: Icons.child_care,
                            ikonInput: Icons.face,
                            warnaIkon: const Color(0xFFFFDDA0),
                          ),
                          const SizedBox(height: 20),
                          _kartuUsia(),
                          const SizedBox(height: 20),
                          _kartuPoin(),
                          const SizedBox(height: 24),
                          _tombolSimpan(),
                          const SizedBox(height: 16),
                          Text(
                            'Data profil dapat diubah kapan '
                            'saja melalui menu Kelola Profil.',
                            textAlign: TextAlign.center,
                            style: gaya(
                              13,
                              warna: Colors.blueGrey,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Bilah navigasi bagian atas.
  Widget _bilahAtas() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 10,
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _menyimpan ? null : () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Warna.biruTua,
            ),
          ),
          const Spacer(),
          Text(
            'Profil Anak',
            style: gaya(16),
          ),
          const SizedBox(width: 10),
          const CircleAvatar(
            radius: 18,
            backgroundColor: Warna.biruTua,
            child: Icon(
              Icons.person_outline,
              color: Colors.white,
              size: 21,
            ),
          ),
        ],
      ),
    );
  }

  /// Bagian pembuka formulir.
  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
      decoration: const BoxDecoration(
        color: _warnaHeader,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(30),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFFD1E3FA),
                width: 4,
              ),
            ),
            alignment: Alignment.center,
            child: const Text(
              '🐼',
              style: TextStyle(fontSize: 48),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _modeEdit ? 'Kelola Profil Anak' : 'Yuk, Lengkapi Profil!',
            textAlign: TextAlign.center,
            style: gaya(25, warna: _warnaTeks),
          ),
          const SizedBox(height: 8),
          Text(
            'Bantu Pustakoo menyiapkan rekomendasi '
            'dongeng dan petualangan seru yang pas '
            'untuk si kecil.',
            textAlign: TextAlign.center,
            style: gaya(14, warna: Colors.blueGrey),
          ),
        ],
      ),
    );
  }

  /// Dekorasi yang digunakan bersama oleh kartu formulir.
  BoxDecoration _dekorasiKartu() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(26),
      boxShadow: const [
        BoxShadow(
          color: Color(0x08000000),
          blurRadius: 5,
          offset: Offset(0, 2),
        ),
      ],
    );
  }

  /// Widget input nama yang dapat digunakan kembali.
  Widget _kartuNama({
    required String judul,
    required TextEditingController controller,
    required String petunjuk,
    required String deskripsi,
    required IconData ikon,
    required IconData ikonInput,
    required Color warnaIkon,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _dekorasiKartu(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: warnaIkon,
                child: Icon(
                  ikon,
                  size: 22,
                  color: Warna.biruTua,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  judul,
                  style: gaya(16, warna: _warnaTeks),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _warnaHeader,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Wajib Diisi',
                  style: gaya(11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: controller,
            enabled: !_menyimpan,
            validator: _validasiNama,
            textCapitalization: TextCapitalization.words,
            style: gaya(16, warna: _warnaTeks),
            decoration: InputDecoration(
              hintText: petunjuk,
              filled: true,
              fillColor: _warnaInput,
              suffixIcon: Icon(
                ikonInput,
                color: Warna.biruTua,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 16,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            deskripsi,
            style: gaya(13, warna: Colors.blueGrey),
          ),
        ],
      ),
    );
  }

  /// Kartu untuk memilih usia anak.
  Widget _kartuUsia() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _dekorasiKartu(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 19,
                backgroundColor: Color(0xFF68F5BD),
                child: Icon(
                  Icons.cake_outlined,
                  color: Color(0xFF00866B),
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Usia Anak',
                  style: gaya(16, warna: _warnaTeks),
                ),
              ),
              Text(
                'Rentang 3–12 Thn',
                style: gaya(12),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _warnaInput,
              borderRadius: BorderRadius.circular(40),
            ),
            child: Row(
              children: [
                _tombolUsia(
                  Icons.remove,
                  _usia > 3,
                  () => _ubahUsia(_usia - 1),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '$_usia Tahun',
                        textAlign: TextAlign.center,
                        style: gaya(26),
                      ),
                      Text(
                        'Usia si kecil',
                        style: gaya(
                          12,
                          warna: Colors.teal,
                        ),
                      ),
                    ],
                  ),
                ),
                _tombolUsia(
                  Icons.add,
                  _usia < 12,
                  () => _ubahUsia(_usia + 1),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Pilih Cepat:',
            style: gaya(13, warna: Colors.blueGrey),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [4, 5, 6, 7, 8].map((usia) {
              final dipilih = usia == _usia;

              return ChoiceChip(
                label: Text(
                  '$usia Thn',
                  style: gaya(
                    12,
                    warna: dipilih ? Colors.white : _warnaTeks,
                  ),
                ),
                selected: dipilih,
                showCheckmark: false,
                selectedColor: Warna.biruTua,
                backgroundColor: _warnaHeader,
                side: BorderSide.none,
                onSelected: _menyimpan ? null : (_) => _ubahUsia(usia),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _tombolUsia(
    IconData ikon,
    bool aktif,
    VoidCallback aksi,
  ) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: aktif && !_menyimpan ? aksi : null,
        icon: Icon(ikon),
        color: _warnaTeks,
      ),
    );
  }

  /// Poin hanya ditampilkan, tidak dapat diedit dari formulir.
  Widget _kartuPoin() {
    final poin = widget.anak?.poin ?? 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F1DF),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CircleAvatar(
            radius: 24,
            backgroundColor: _warnaEmas,
            child: Icon(
              Icons.stars_rounded,
              size: 30,
              color: Color(0xFF805900),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _modeEdit ? 'Saldo Poin: $poin Poin' : 'Poin Awal: 0 Poin',
                  style: gaya(18, warna: _warnaTeks),
                ),
                const SizedBox(height: 5),
                Text(
                  'Tersimpan Otomatis',
                  style: gaya(
                    12,
                    warna: const Color(0xFF805900),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Poin literasi si kecil dapat bertambah '
                  'melalui aktivitas membaca dan misi.',
                  style: gaya(
                    13,
                    warna: Colors.blueGrey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tombol penyimpanan untuk kedua mode formulir.
  Widget _tombolSimpan() {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: ElevatedButton(
        onPressed: _menyimpan ? null : _simpanProfil,
        style: ElevatedButton.styleFrom(
          backgroundColor: _warnaEmas,
          foregroundColor: const Color(0xFF805900),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
        ),
        child: _menyimpan
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Warna.biruTua,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _modeEdit ? 'Simpan Perubahan' : 'Simpan Profil',
                    style: gaya(
                      18,
                      warna: const Color(0xFF805900),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.arrow_forward_rounded),
                ],
              ),
      ),
    );
  }
}
