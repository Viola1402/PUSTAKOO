import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/pengguna/model_streak.dart';

void main() {
  int hitung(List<String> tanggal, {String hariIni = '2026-11-29'}) {
    return StreakMembaca.dariJson({
      'hari_ini': hariIni,
      'tanggal_aktivitas': tanggal,
    }).jumlahHari;
  }

  test('Belum ada aktivitas', () {
    expect(hitung([]), 0);
  });
  test('Pertama kali membaca hari ini', () {
    expect(hitung(['2026-11-29']), 1);
  });
  test('Tanggal yang sama tidak dihitung dua kali', () {
    expect(hitung(['2026-11-29', '2026-11-29']), 1);
  });
  test('Lima hari berturut-turut, urutan tidak penting', () {
    expect(
        hitung([
          '2026-11-27',
          '2026-11-29',
          '2026-11-25',
          '2026-11-28',
          '2026-11-26',
        ]),
        5);
  });
  test('Streak kemarin masih berlaku hari ini', () {
    expect(hitung(['2026-11-27', '2026-11-28']), 2);
  });
  test('Melewatkan satu hari penuh memutus streak', () {
    expect(hitung(['2026-11-27']), 0);
  });
  test('Mulai lagi setelah jeda', () {
    expect(hitung(['2026-11-26', '2026-11-27', '2026-11-29']), 1);
  });
  test('Lintas bulan', () {
    expect(hitung(['2026-10-31', '2026-11-01'], hariIni: '2026-11-01'), 2);
  });
  test('Lintas tahun', () {
    expect(hitung(['2026-12-31', '2027-01-01'], hariIni: '2027-01-01'), 2);
  });
  test('Tanggal masa depan tidak dihitung', () {
    expect(hitung(['2026-11-30']), 0);
  });
  test('Tanggal tahun kabisat', () {
    expect(
        hitung(['2028-02-28', '2028-02-29', '2028-03-01'],
            hariIni: '2028-03-01'),
        3);
  });
  test('Tanggal rusak tidak dianggap nol', () {
    expect(() => hitung(['2026-02-30']), throwsFormatException);
  });
  test('Respons tanpa tanggal aktivitas ditolak', () {
    expect(() => StreakMembaca.dariJson({'hari_ini': '2026-11-29'}),
        throwsFormatException);
  });
}
