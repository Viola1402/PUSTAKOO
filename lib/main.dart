import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'autentikasi/login.dart';
import 'pengguna/beranda_pengguna.dart';
import 'pengguna/pilih_profil_anak.dart';
import 'pengguna/formulir_profil_anak.dart';
import 'admin/Dashboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://rzegnujjuuiezcjwwlql.supabase.co',
    publishableKey: 'sb_publishable_tEf-AdHoqb5j-NvVNtaWvQ_gPfGGMKe',
  );

  runApp(const PustakooApp());
}

class PustakooApp extends StatelessWidget {
  const PustakooApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Pustakoo',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const PemeriksaanSesi(),
    );
  }
}

// ==========================================================
// PEMERIKSAAN SESI LOGIN
// ==========================================================

class PemeriksaanSesi extends StatefulWidget {
  const PemeriksaanSesi({super.key});

  @override
  State<PemeriksaanSesi> createState() => _PemeriksaanSesiState();
}

class _PemeriksaanSesiState extends State<PemeriksaanSesi> {
  late Future<Widget> tujuanHalaman;

  @override
  void initState() {
    super.initState();
    tujuanHalaman = halamanPengguna();
  }

  void cobaLagi() {
    setState(() {
      tujuanHalaman = halamanPengguna();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: tujuanHalaman,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFFEAF6FD),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 15),
                  Text(
                    'Menyiapkan Pustakoo...',
                    style: TextStyle(
                      color: Color(0xFF005A8D),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: const Color(0xFFEAF6FD),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 55,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 15),
                    const Text(
                      'Gagal memuat akun',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF005A8D),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: cobaLagi,
                      child: const Text('Coba Lagi'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const LoginPage(),
                          ),
                        );
                      },
                      child: const Text('Kembali ke Login'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return snapshot.data ?? const LoginPage();
      },
    );
  }
}

// ==========================================================
// MENENTUKAN HALAMAN BERDASARKAN AKUN
// ==========================================================

Future<Widget> halamanPengguna() async {
  final supabase = Supabase.instance.client;
  final user = supabase.auth.currentUser;

  if (user == null) {
    return const LoginPage();
  }

  final profil = await supabase
      .from('pengguna')
      .select('peran, nama')
      .eq('id', user.id)
      .single();

  if (profil['peran'] == 'admin') {
    return const DashboardAdmin();
  }

  final namaOrangTua = profil['nama'] as String?;

  return PilihProfilAnak(
    namaOrangTua: namaOrangTua,
    onPilihAnak: (konteksProfil, anak) async {
      Navigator.of(konteksProfil).pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(
          builder: (_) => BerandaOrangTua(
            anakIdAwal: anak.id,
          ),
        ),
        (route) => false,
      );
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
    onKeluar: _keluarDariPemilihanProfil,
  );
}

// ==========================================================
// LOGOUT
// ==========================================================

Future<void> _keluarDariPemilihanProfil(
  BuildContext context,
) async {
  final keluar = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Keluar dari akun?'),
      content: const Text(
        'Kamu bisa masuk kembali kapan saja.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Keluar'),
        ),
      ],
    ),
  );

  if (keluar != true || !context.mounted) return;

  try {
    await Supabase.instance.client.auth.signOut();

    if (!context.mounted) return;

    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(
        builder: (_) => const LoginPage(),
      ),
      (route) => false,
    );
  } catch (_) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Gagal keluar. Silakan coba lagi.'),
      ),
    );
  }
}
