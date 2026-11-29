import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/pengguna/filter_buku.dart';
import 'package:flutter_application_1/pengguna/model_buku.dart';
import 'package:flutter_application_1/pengguna/model_kategori.dart';

void main() {
  final hewan = Kategori(id: 1, nama: 'Hewan');
  final rakyat = Kategori(id: 2, nama: 'Cerita Rakyat');
  final daftar = [
    Buku(id: 1, judul: 'Kancil dan Buaya', kategori: rakyat, hargaPoin: 0),
    Buku(id: 2, judul: 'Si Kucing Pemalu', kategori: hewan, hargaPoin: 0),
    Buku(id: 3, judul: 'Kancil di Hutan', kategori: hewan, hargaPoin: 80),
    Buku(id: 4, judul: 'Kancil Draf', kategori: hewan, status: 'draf'),
    Buku(id: 5, judul: 'Tanpa Kategori'),
  ];

  test('Semua hanya menampilkan buku terbit dan urut judul', () {
    expect(saringKoleksi(daftar, [const FilterSemua()]).map((b) => b.id),
        [1, 3, 2, 5]);
  });

  test('Pencarian mengabaikan kapital dan spasi di tepi', () {
    expect(
        saringKoleksi(daftar, [FilterPencarian(' KANCIL ')]).map((b) => b.id),
        [1, 3]);
  });

  test('Kategori menggunakan ID dan mengecualikan kategori null', () {
    expect(saringKoleksi(daftar, [const FilterKategori(1)]).map((b) => b.id),
        [3, 2]);
  });

  test('Kategori dan pencarian berlaku bersamaan', () {
    expect(
        saringKoleksi(
                daftar, [const FilterKategori(1), FilterPencarian('kancil')])
            .map((b) => b.id),
        [3]);
  });

  test('Pencarian kosong tidak membuang buku terbit', () {
    expect(saringKoleksi(daftar, [FilterPencarian('  ')]).length, 4);
  });

  test('Pencarian tanpa kecocokan menghasilkan daftar kosong', () {
    expect(saringKoleksi(daftar, [FilterPencarian('tidak ada')]), isEmpty);
  });

  test('Harga tidak tersedia tetap null, tidak dianggap gratis', () {
    final buku = Buku.dariJson({'id': 7, 'judul': 'Uji', 'harga_poin': null});
    expect(buku.hargaPoin, isNull);
  });

  test('Harga nol dan harga positif dibaca sesuai data', () {
    expect(Buku.dariJson({'id': 7, 'harga_poin': 0}).hargaPoin, 0);
    expect(Buku.dariJson({'id': 8, 'harga_poin': 120}).hargaPoin, 120);
    expect(Buku.dariJson({'id': 9, 'harga_poin': -1}).hargaPoin, isNull);
  });
}
