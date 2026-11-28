import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_shell.dart';

class KelolaMisiPoinPage extends StatefulWidget {
  const KelolaMisiPoinPage({super.key});

  @override
  State<KelolaMisiPoinPage> createState() => _KelolaMisiPoinPageState();
}

class _KelolaMisiPoinPageState extends State<KelolaMisiPoinPage> {
  final supabase = Supabase.instance.client;

  static const Color biruTua = Color(0xFF073D70);
  static const Color biru = Color(0xFF00577F);
  static const Color biruMuda = Color(0xFF83C7EF);
  static const Color krem = Color(0xFFF4E9CE);
  static const Color lavender = Color(0xFFF0F2FF);
  static const Color abu = Color(0xFF8190A5);
  static const Color hijau = Color(0xFF10B981);

  bool sedangMemuat = true;
  bool sedangMenyimpan = false;

  String cariMisi = '';
  String cariBuku = '';

  List<Map<String, dynamic>> daftarMisi = [];
  List<Map<String, dynamic>> daftarProgres = [];
  List<Map<String, dynamic>> daftarAnak = [];
  List<Map<String, dynamic>> daftarTransaksi = [];
  List<Map<String, dynamic>> daftarBuku = [];

  @override
  void initState() {
    super.initState();
    muatData();
  }

  // =========================
  // MUAT DATA SUPABASE
  // =========================

  Future<void> muatData() async {
    if (!mounted) return;

    setState(() => sedangMemuat = true);

    try {
      // Data utama tetap dimuat meskipun query buku bermasalah.
      final hasil = await Future.wait([
        supabase
            .from('misi')
            .select('id, judul, deskripsi, target, hadiah_poin')
            .order('id', ascending: false),
        supabase.from('progres_misi').select(
              'id, anak_id, misi_id, progres_saat_ini, status, waktu_selesai',
            ),
        supabase.from('anak').select('id, nama_panggilan, poin').order('id'),
        supabase
            .from('transaksi_poin')
            .select(
              'id, anak_id, jumlah_poin, jenis, keterangan, tanggal_transaksi',
            )
            .order('tanggal_transaksi', ascending: false)
            .limit(50),
      ]);

      if (!mounted) return;

      setState(() {
        daftarMisi = List<Map<String, dynamic>>.from(hasil[0]);
        daftarProgres = List<Map<String, dynamic>>.from(hasil[1]);
        daftarAnak = List<Map<String, dynamic>>.from(hasil[2]);
        daftarTransaksi = List<Map<String, dynamic>>.from(hasil[3]);
      });

      // Query buku dipisahkan agar tidak menggagalkan data lainnya.
      try {
        final hasilBuku = await supabase
            .from('buku')
            .select(
              'id, judul, harga_poin, status, gambar_sampul',
            )
            .order('judul');

        if (!mounted) return;

        setState(() {
          daftarBuku = List<Map<String, dynamic>>.from(hasilBuku);
        });
      } catch (e) {
        if (mounted) {
          tampilPesan(
            'Data utama berhasil dimuat, tetapi data buku gagal: $e',
            error: true,
          );
        }
      }

      if (!mounted) return;
      setState(() => sedangMemuat = false);
    } catch (e) {
      if (!mounted) return;

      setState(() => sedangMemuat = false);
      tampilPesan('Gagal memuat data: $e', error: true);
    }
  }

  void tampilPesan(String pesan, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: error ? Colors.redAccent : hijau,
      ),
    );
  }

  String teks(dynamic nilai, [String awal = '-']) {
    if (nilai == null || nilai.toString().trim().isEmpty) {
      return awal;
    }
    return nilai.toString();
  }

  int angka(dynamic nilai) {
    if (nilai is num) return nilai.toInt();
    return int.tryParse(nilai.toString()) ?? 0;
  }

  List<Map<String, dynamic>> get daftarMisiTampil {
    return daftarMisi.where((item) {
      return teks(item['judul'], '')
          .toLowerCase()
          .contains(cariMisi.toLowerCase());
    }).toList();
  }

  List<Map<String, dynamic>> get daftarBukuTampil {
    return daftarBuku.where((item) {
      return teks(item['judul'], '')
          .toLowerCase()
          .contains(cariBuku.toLowerCase());
    }).toList();
  }

  int get totalPoinAnak {
    return daftarAnak.fold(
      0,
      (total, anak) => total + angka(anak['poin']),
    );
  }

  int get totalMisiSelesai {
    return daftarProgres.where((item) {
      return teks(item['status']).toLowerCase() == 'selesai';
    }).length;
  }

  int get totalMisiBerlangsung {
    return daftarProgres.where((item) {
      return teks(item['status']).toLowerCase() == 'berlangsung';
    }).length;
  }

  Widget kartu({
    required Color warna,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: warna,
        borderRadius: BorderRadius.circular(11),
      ),
      child: child,
    );
  }

  Widget judulBagian(String judul, String subjudul) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          judul,
          style: const TextStyle(
            fontSize: 25,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: biruTua,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subjudul,
          style: const TextStyle(
            fontSize: 12,
            color: biruTua,
          ),
        ),
      ],
    );
  }

  Widget tombol(
    String label,
    IconData ikon,
    bool utama,
    VoidCallback aksi,
  ) {
    return ElevatedButton.icon(
      onPressed: aksi,
      icon: Icon(ikon, size: 15),
      label: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: utama ? biru : Colors.white,
        foregroundColor: utama ? Colors.white : biruTua,
        elevation: 0,
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
        ),
      ),
    );
  }

  // =========================
  // JUDUL HALAMAN
  // =========================

  Widget judulHalaman() {
    return LayoutBuilder(
      builder: (context, ukuran) {
        final judul = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Kelola Misi & Poin',
              style: TextStyle(
                fontSize: 30,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: biruTua,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Kelola misi, hadiah poin, harga tukar cerita, dan transaksi poin anak.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF667085),
                height: 1.4,
              ),
            ),
          ],
        );

        final aksi = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            tombol(
              'Riwayat Transaksi',
              Icons.receipt_long_outlined,
              false,
              dialogTransaksi,
            ),
            tombol(
              'Tambah Misi',
              Icons.add_circle_outline,
              true,
              () => dialogMisi(),
            ),
          ],
        );

        if (ukuran.maxWidth > 650) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: judul),
              const SizedBox(width: 10),
              aksi,
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            judul,
            const SizedBox(height: 12),
            aksi,
          ],
        );
      },
    );
  }

  // =========================
  // RINGKASAN
  // =========================

  Widget kartuRingkasan() {
    return LayoutBuilder(
      builder: (context, ukuran) {
        final jumlahKolom = ukuran.maxWidth >= 650 ? 4 : 2;

        final data = [
          {
            'judul': 'Total Misi',
            'nilai': '${daftarMisi.length}',
            'ikon': Icons.flag_outlined,
            'warna': biruMuda,
          },
          {
            'judul': 'Misi Berlangsung',
            'nilai': '$totalMisiBerlangsung',
            'ikon': Icons.timelapse,
            'warna': const Color(0xFFFFE7B5),
          },
          {
            'judul': 'Misi Selesai',
            'nilai': '$totalMisiSelesai',
            'ikon': Icons.task_alt,
            'warna': const Color(0xFFC8F3DF),
          },
          {
            'judul': 'Total Poin Anak',
            'nilai': '$totalPoinAnak',
            'ikon': Icons.monetization_on_outlined,
            'warna': const Color(0xFFF5DDE5),
          },
        ];

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: data.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: jumlahKolom,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 95,
          ),
          itemBuilder: (context, index) {
            final item = data[index];

            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: item['warna'] as Color,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Icon(
                        item['ikon'] as IconData,
                        size: 17,
                        color: biruTua,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item['judul'] as String,
                          style: const TextStyle(
                            fontSize: 10,
                            color: biruTua,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item['nilai'] as String,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: biruTua,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // =========================
  // PENCARIAN
  // =========================

  Widget inputPencarian({
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 17, color: abu),
          const SizedBox(width: 7),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(fontSize: 11),
                border: InputBorder.none,
                isDense: true,
              ),
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  // =========================
  // KELOLA MISI
  // =========================

  Widget kartuMisi() {
    return kartu(
      warna: krem,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: judulBagian(
                  'Misi Membaca',
                  'Kelola target misi dan hadiah poin anak.',
                ),
              ),
              IconButton(
                onPressed: muatData,
                tooltip: 'Muat ulang',
                icon: const Icon(Icons.refresh, color: biruTua),
              ),
            ],
          ),
          const SizedBox(height: 15),
          inputPencarian(
            hint: 'Cari judul misi...',
            onChanged: (value) {
              setState(() => cariMisi = value);
            },
          ),
          const SizedBox(height: 14),
          if (daftarMisiTampil.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(22),
                child: Text(
                  'Belum ada data misi.',
                  style: TextStyle(fontSize: 12, color: abu),
                ),
              ),
            ),
          for (final item in daftarMisiTampil)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: itemMisi(item),
            ),
        ],
      ),
    );
  }

  int jumlahProgres(int idMisi) {
    return daftarProgres.where((item) {
      return angka(item['misi_id']) == idMisi;
    }).length;
  }

  int jumlahSelesai(int idMisi) {
    return daftarProgres.where((item) {
      return angka(item['misi_id']) == idMisi &&
          teks(item['status']).toLowerCase() == 'selesai';
    }).length;
  }

  Widget itemMisi(Map<String, dynamic> item) {
    final id = angka(item['id']);
    final target = angka(item['target']);
    final progres = jumlahProgres(id);
    final selesai = jumlahSelesai(id);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1EFF0),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.flag_circle_outlined,
                size: 16,
                color: biru,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  teks(item['judul'], 'Tanpa Judul'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: biruTua,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Ubah misi',
                onPressed: () => dialogMisi(item: item),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 17,
                  color: biru,
                ),
              ),
              IconButton(
                tooltip: 'Hapus misi',
                onPressed: () => hapusMisi(item),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 17,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
          Text(
            teks(item['deskripsi'], 'Tidak ada deskripsi'),
            style: const TextStyle(
              fontSize: 10,
              color: abu,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              chipPoin('+${angka(item['hadiah_poin'])} Poin'),
              chipInfo('Target: $target'),
              chipInfo('$progres anak mengikuti'),
              chipInfo('$selesai selesai'),
            ],
          ),
        ],
      ),
    );
  }

  // =========================
  // HARGA TUKAR BUKU
  // =========================

  Widget kartuHargaBuku() {
    return kartu(
      warna: const Color(0xFFE4F1FC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: judulBagian(
                  'Harga Tukar Buku',
                  'Atur jumlah poin yang dibutuhkan untuk membuka setiap cerita.',
                ),
              ),
              IconButton(
                onPressed: muatData,
                tooltip: 'Muat ulang',
                icon: const Icon(Icons.refresh, color: biruTua),
              ),
            ],
          ),
          const SizedBox(height: 15),
          inputPencarian(
            hint: 'Cari judul buku...',
            onChanged: (value) {
              setState(() => cariBuku = value);
            },
          ),
          const SizedBox(height: 14),
          if (daftarBukuTampil.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(22),
                child: Text(
                  'Belum ada data buku.',
                  style: TextStyle(fontSize: 12, color: abu),
                ),
              ),
            ),
          for (final item in daftarBukuTampil) itemHargaBuku(item),
        ],
      ),
    );
  }

  // Menampilkan sampul dari kolom gambar_sampul.
  Widget gambarSampul(Map<String, dynamic> item) {
    final url = teks(item['gambar_sampul'], '');

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 65,
        height: 85,
        color: lavender,
        child: url.isEmpty
            ? const Icon(
                Icons.menu_book_outlined,
                color: biru,
                size: 30,
              )
            : Image.network(
                url,
                width: 65,
                height: 85,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return const Icon(
                    Icons.broken_image_outlined,
                    color: abu,
                    size: 28,
                  );
                },
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;

                  return const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: biru,
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget itemHargaBuku(Map<String, dynamic> item) {
    final harga = angka(item['harga_poin']);
    final status = teks(item['status'], 'draf');

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          gambarSampul(item),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teks(item['judul'], 'Tanpa Judul'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: biruTua,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Status: $status',
                  style: const TextStyle(
                    fontSize: 10,
                    color: abu,
                  ),
                ),
                const SizedBox(height: 7),
                chipPoin('$harga Poin'),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Ubah harga poin',
            onPressed: () => dialogHargaBuku(item),
            icon: const Icon(
              Icons.edit_outlined,
              color: biru,
              size: 19,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> dialogHargaBuku(Map<String, dynamic> item) async {
    final controller = TextEditingController(
      text: angka(item['harga_poin']).toString(),
    );

    final disimpan = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: const Text(
            'Atur Harga Tukar Buku',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: biruTua,
            ),
          ),
          content: SizedBox(
            width: 350,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teks(item['judul'], 'Tanpa Judul'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: biru,
                  ),
                ),
                const SizedBox(height: 14),
                inputDialog(
                  'Harga penukaran (poin)',
                  controller,
                  angka: true,
                ),
                const Text(
                  'Masukkan 0 jika buku dapat dibuka tanpa menukar poin.',
                  style: TextStyle(
                    fontSize: 10,
                    color: abu,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                final harga = int.tryParse(controller.text.trim());

                if (harga == null || harga < 0) {
                  tampilPesan(
                    'Harga poin harus berupa angka 0 atau lebih.',
                    error: true,
                  );
                  return;
                }

                Navigator.pop(dialogContext, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: biru,
                foregroundColor: Colors.white,
              ),
              child: const Text('Simpan Harga'),
            ),
          ],
        );
      },
    );

    if (disimpan == true && mounted) {
      final harga = int.parse(controller.text.trim());

      await simpanHargaBuku(
        idBuku: angka(item['id']),
        harga: harga,
      );
    }

    controller.dispose();
  }

  Future<void> simpanHargaBuku({
    required int idBuku,
    required int harga,
  }) async {
    if (sedangMenyimpan) return;

    setState(() => sedangMenyimpan = true);

    try {
      await supabase
          .from('buku')
          .update({'harga_poin': harga}).eq('id', idBuku);

      tampilPesan('Harga tukar buku berhasil diperbarui.');
      await muatData();
    } catch (e) {
      tampilPesan(
        'Gagal memperbarui harga buku: $e',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => sedangMenyimpan = false);
      }
    }
  }

  // =========================
  // FORM MISI
  // =========================

  Future<void> dialogMisi({
    Map<String, dynamic>? item,
  }) async {
    final judul = TextEditingController(
      text: teks(item?['judul'], ''),
    );
    final deskripsi = TextEditingController(
      text: teks(item?['deskripsi'], ''),
    );
    final target = TextEditingController(
      text: item == null ? '' : teks(item['target'], ''),
    );
    final poin = TextEditingController(
      text: item == null ? '30' : teks(item['hadiah_poin'], '30'),
    );

    final disimpan = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: Text(
            item == null ? 'Tambah Misi Baru' : 'Ubah Misi',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: biruTua,
            ),
          ),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  inputDialog('Judul Misi', judul),
                  inputDialog(
                    'Deskripsi Misi',
                    deskripsi,
                    maxLines: 3,
                  ),
                  inputDialog(
                    'Target Misi',
                    target,
                    angka: true,
                  ),
                  inputDialog(
                    'Hadiah Poin',
                    poin,
                    angka: true,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                final nilaiTarget = int.tryParse(target.text.trim());
                final nilaiPoin = int.tryParse(poin.text.trim());

                if (judul.text.trim().isEmpty ||
                    nilaiTarget == null ||
                    nilaiTarget <= 0 ||
                    nilaiPoin == null ||
                    nilaiPoin < 0) {
                  tampilPesan(
                    'Judul, target, dan hadiah poin harus diisi dengan benar.',
                    error: true,
                  );
                  return;
                }

                Navigator.pop(dialogContext, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: biru,
                foregroundColor: Colors.white,
              ),
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );

    if (disimpan == true && mounted) {
      await simpanMisi(
        item: item,
        judul: judul.text.trim(),
        deskripsi: deskripsi.text.trim(),
        target: int.parse(target.text.trim()),
        poin: int.parse(poin.text.trim()),
      );
    }

    judul.dispose();
    deskripsi.dispose();
    target.dispose();
    poin.dispose();
  }

  Widget inputDialog(
    String label,
    TextEditingController controller, {
    bool angka = false,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: biruTua,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            keyboardType: angka ? TextInputType.number : TextInputType.text,
            maxLines: maxLines,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF6F8FC),
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> simpanMisi({
    Map<String, dynamic>? item,
    required String judul,
    required String deskripsi,
    required int target,
    required int poin,
  }) async {
    if (sedangMenyimpan) return;

    setState(() => sedangMenyimpan = true);

    try {
      final data = {
        'judul': judul,
        'deskripsi': deskripsi.isEmpty ? null : deskripsi,
        'target': target,
        'hadiah_poin': poin,
      };

      if (item == null) {
        await supabase.from('misi').insert(data);
        tampilPesan('Misi berhasil ditambahkan.');
      } else {
        await supabase.from('misi').update(data).eq('id', item['id']);
        tampilPesan('Misi berhasil diperbarui.');
      }

      await muatData();
    } catch (e) {
      tampilPesan('Gagal menyimpan misi: $e', error: true);
    } finally {
      if (mounted) {
        setState(() => sedangMenyimpan = false);
      }
    }
  }

  Future<void> hapusMisi(Map<String, dynamic> item) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Misi?'),
        content: Text(
          'Misi "${teks(item['judul'])}" akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (konfirmasi != true) return;

    try {
      await supabase.from('misi').delete().eq('id', item['id']);

      tampilPesan('Misi berhasil dihapus.');
      await muatData();
    } catch (e) {
      tampilPesan(
        'Gagal menghapus misi. Periksa apakah misi masih digunakan pada progres anak: $e',
        error: true,
      );
    }
  }

  // =========================
  // PROGRES MISI ANAK
  // =========================

  Widget kartuProgres() {
    return kartu(
      warna: biruMuda,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          judulBagian(
            'Progres Misi Anak',
            'Data perkembangan misi dari tabel progres_misi.',
          ),
          const SizedBox(height: 15),
          if (daftarProgres.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Belum ada progres misi anak.',
                  style: TextStyle(fontSize: 11, color: biruTua),
                ),
              ),
            ),
          for (final item in daftarProgres)
            Builder(
              builder: (context) {
                final anak = daftarAnak.firstWhere(
                  (a) => angka(a['id']) == angka(item['anak_id']),
                  orElse: () => {},
                );

                final misi = daftarMisi.firstWhere(
                  (m) => angka(m['id']) == angka(item['misi_id']),
                  orElse: () => {},
                );

                final status = teks(item['status']);

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 9),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 17,
                        backgroundColor: lavender,
                        child: Icon(
                          Icons.child_care,
                          size: 18,
                          color: biru,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              teks(anak['nama_panggilan'], 'Anak'),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: biruTua,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              teks(misi['judul'], 'Misi tidak ditemukan'),
                              style: const TextStyle(
                                fontSize: 10,
                                color: abu,
                              ),
                            ),
                            Text(
                              'Progres: ${angka(item['progres_saat_ini'])} / ${angka(misi['target'])}',
                              style: const TextStyle(
                                fontSize: 9,
                                color: abu,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: status.toLowerCase() == 'selesai'
                              ? const Color(0xFFC8F3DF)
                              : const Color(0xFFFFE7B5),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: biruTua,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // =========================
  // POIN ANAK
  // =========================

  Widget kartuAnak() {
    return kartu(
      warna: const Color(0xFFF5DDE5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          judulBagian(
            'Poin Anak',
            'Saldo poin yang tercatat pada tabel anak.',
          ),
          const SizedBox(height: 14),
          if (daftarAnak.isEmpty)
            const Text(
              'Belum ada data anak.',
              style: TextStyle(fontSize: 11, color: biruTua),
            ),
          for (final item in daftarAnak)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 16,
                    backgroundColor: lavender,
                    child: Icon(
                      Icons.person_outline,
                      color: biru,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      teks(item['nama_panggilan'], 'Tanpa Nama'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: biruTua,
                      ),
                    ),
                  ),
                  chipPoin('${angka(item['poin'])} Poin'),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // =========================
  // RIWAYAT TRANSAKSI
  // =========================

  Widget kartuTransaksi() {
    return kartu(
      warna: const Color(0xFFE9EAFB),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: judulBagian(
                  'Riwayat Transaksi Poin',
                  '50 transaksi terbaru dari tabel transaksi_poin.',
                ),
              ),
              IconButton(
                onPressed: dialogTransaksi,
                tooltip: 'Lihat semua transaksi',
                icon: const Icon(
                  Icons.open_in_full,
                  color: biruTua,
                  size: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (daftarTransaksi.isEmpty)
            const Text(
              'Belum ada transaksi poin.',
              style: TextStyle(fontSize: 11, color: biruTua),
            ),
          for (final item in daftarTransaksi.take(5)) itemTransaksi(item),
        ],
      ),
    );
  }

  Widget itemTransaksi(Map<String, dynamic> item) {
    final anak = daftarAnak.firstWhere(
      (a) => angka(a['id']) == angka(item['anak_id']),
      orElse: () => {},
    );

    final jumlah = angka(item['jumlah_poin']);
    final tanggal = item['tanggal_transaksi'] == null
        ? '-'
        : item['tanggal_transaksi'].toString().replaceFirst('T', ' ');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            jumlah >= 0
                ? Icons.add_circle_outline
                : Icons.remove_circle_outline,
            color: jumlah >= 0 ? hijau : Colors.redAccent,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teks(anak['nama_panggilan'], 'Anak'),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: biruTua,
                  ),
                ),
                Text(
                  teks(item['keterangan'], teks(item['jenis'])),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9,
                    color: abu,
                  ),
                ),
                Text(
                  tanggal,
                  style: const TextStyle(
                    fontSize: 8,
                    color: abu,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${jumlah >= 0 ? '+' : ''}$jumlah',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: jumlah >= 0 ? hijau : Colors.redAccent,
            ),
          ),
        ],
      ),
    );
  }

  void dialogTransaksi() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          title: const Text(
            'Riwayat Transaksi Poin',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: biruTua,
            ),
          ),
          content: SizedBox(
            width: 500,
            height: 450,
            child: daftarTransaksi.isEmpty
                ? const Center(
                    child: Text('Belum ada transaksi poin.'),
                  )
                : ListView.builder(
                    itemCount: daftarTransaksi.length,
                    itemBuilder: (context, index) {
                      return itemTransaksi(daftarTransaksi[index]);
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  // =========================
  // CHIP INFORMASI
  // =========================

  Widget chipPoin(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFFDDAF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.monetization_on,
            size: 11,
            color: Color(0xFF98621D),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: Color(0xFF865514),
            ),
          ),
        ],
      ),
    );
  }

  Widget chipInfo(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: lavender,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 9,
          color: biruTua,
        ),
      ),
    );
  }

  // =========================
  // TAMPILAN UTAMA
  // =========================

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      aktif: 'Kelola Misi & Poin',
      child: LayoutBuilder(
        builder: (context, ukuran) {
          final lebar = ukuran.maxWidth;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              lebar > 700 ? 17 : 12,
              14,
              lebar > 700 ? 17 : 12,
              28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: sedangMemuat
                    ? const Padding(
                        padding: EdgeInsets.all(50),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: biru,
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          judulHalaman(),
                          const SizedBox(height: 18),
                          kartuRingkasan(),
                          const SizedBox(height: 20),
                          kartuMisi(),
                          const SizedBox(height: 20),
                          kartuHargaBuku(),
                          const SizedBox(height: 20),
                          kartuProgres(),
                          const SizedBox(height: 20),
                          kartuAnak(),
                          const SizedBox(height: 20),
                          kartuTransaksi(),
                          const SizedBox(height: 15),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: muatData,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Muat Ulang Data'),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}
