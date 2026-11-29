/// Model murni: menghitung hari berturut-turut tanpa akses database.
/// Tanggal adalah tanggal kalender WITA dari server, bukan jam perangkat.
class StreakMembaca {
  final int jumlahHari;

  const StreakMembaca._(this.jumlahHari);

  factory StreakMembaca.dariJson(Map<String, dynamic> json) {
    final hariIni = _tanggal(json['hari_ini']);
    final aktivitas = json['tanggal_aktivitas'];
    if (aktivitas is! List) {
      throw const FormatException('Daftar tanggal aktivitas tidak valid.');
    }
    final tanggal = aktivitas.map(_tanggal).toSet();

    // Jika belum membaca hari ini, streak kemarin masih berlaku.
    var hari = hariIni;
    if (!tanggal.contains(hari)) {
      hari = hari.subtract(const Duration(days: 1));
    }
    var jumlah = 0;
    while (tanggal.contains(hari)) {
      jumlah++;
      hari = hari.subtract(const Duration(days: 1));
    }
    return StreakMembaca._(jumlah);
  }

  // UTC digunakan sebagai representasi tanggal kalender (tanpa jam lokal),
  // sehingga pengurangan satu hari tidak dipengaruhi zona waktu perangkat.
  static DateTime _tanggal(dynamic nilai) {
    if (nilai is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(nilai)) {
      throw const FormatException('Format tanggal streak tidak valid.');
    }
    final tahun = int.parse(nilai.substring(0, 4));
    final bulan = int.parse(nilai.substring(5, 7));
    final hari = int.parse(nilai.substring(8, 10));
    final hasil = DateTime.utc(tahun, bulan, hari);
    if (hasil.year != tahun || hasil.month != bulan || hasil.day != hari) {
      throw const FormatException('Tanggal streak tidak valid.');
    }
    return hasil;
  }
}
