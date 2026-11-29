import 'package:supabase_flutter/supabase_flutter.dart';

import 'model_anak.dart';

/// Layanan untuk mengelola data profil anak di Supabase.
class LayananProfilAnak {
  final SupabaseClient _supabase;

  LayananProfilAnak({SupabaseClient? supabase})
      : _supabase = supabase ?? Supabase.instance.client;

  /// Mengambil ID pengguna yang sedang login.
  String get _penggunaId {
    final pengguna = _supabase.auth.currentUser;

    if (pengguna == null) {
      throw StateError('Pengguna belum login.');
    }

    return pengguna.id;
  }

  /// Mengambil seluruh profil anak milik orang tua yang login.
  Future<List<Anak>> ambilDaftarAnak() async {
    final data = await _supabase
        .from('anak')
        .select('id, nama_orang_tua, nama_panggilan, usia, poin')
        .eq('pengguna_id', _penggunaId)
        .order('id', ascending: true);

    return data.map((json) => Anak.dariJson(json)).toList();
  }

  /// Mengambil satu profil anak berdasarkan ID.
  Future<Anak?> ambilProfilAnak(int anakId) async {
    final data = await _supabase
        .from('anak')
        .select('id, nama_orang_tua, nama_panggilan, usia, poin')
        .eq('pengguna_id', _penggunaId)
        .eq('id', anakId)
        .maybeSingle();

    if (data == null) {
      return null;
    }

    return Anak.dariJson(data);
  }

  /// Menambahkan profil anak melalui RPC Supabase.
  /// Poin awal ditentukan oleh database.
  Future<int> tambahProfilAnak({
    required String namaOrangTua,
    required String namaPanggilan,
    required int usia,
  }) async {
    final hasil = await _supabase.rpc(
      'tambah_profil_anak',
      params: {
        'p_nama_orang_tua': namaOrangTua.trim(),
        'p_nama_panggilan': namaPanggilan.trim(),
        'p_usia': usia,
      },
    );

    if (hasil is! int) {
      throw StateError('ID profil anak tidak valid.');
    }

    return hasil;
  }

  /// Mengubah profil anak melalui RPC Supabase.
  /// Saldo poin dan ID pemilik tidak ikut diubah.
  Future<int> ubahProfilAnak({
    required int anakId,
    required String namaOrangTua,
    required String namaPanggilan,
    required int usia,
  }) async {
    final hasil = await _supabase.rpc(
      'ubah_profil_anak',
      params: {
        'p_anak_id': anakId,
        'p_nama_orang_tua': namaOrangTua.trim(),
        'p_nama_panggilan': namaPanggilan.trim(),
        'p_usia': usia,
      },
    );

    if (hasil is! int) {
      throw StateError('ID profil anak tidak valid.');
    }

    return hasil;
  }
}
