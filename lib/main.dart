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
      home: const LoginPage(),
    );
  }
}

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

  // Orang tua memilih profil anak sebelum masuk ke Beranda.
  return PilihProfilAnak(
    namaOrangTua: namaOrangTua,
    onPilihAnak: (konteksProfil, anak) async {
      Navigator.of(konteksProfil).pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(
          builder: (_) => BerandaOrangTua(anakIdAwal: anak.id),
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

// Konfirmasi logout dari halaman pemilihan profil setelah login.
Future<void> _keluarDariPemilihanProfil(BuildContext context) async {
  final keluar = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Keluar dari akun?'),
      content: const Text('Kamu bisa masuk kembali kapan saja.'),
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
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Gagal keluar. Silakan coba lagi.')),
    );
  }
}
