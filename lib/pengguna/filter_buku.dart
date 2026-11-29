import 'model_buku.dart';

/// Abstraksi: semua filter menggunakan kontrak yang sama.
abstract class FilterBuku {
  const FilterBuku();

  bool cocok(Buku buku);

  List<Buku> saring(Iterable<Buku> buku) => buku.where(cocok).toList();
}

class FilterSemua extends FilterBuku {
  const FilterSemua();

  @override
  bool cocok(Buku buku) => true;
}

class FilterPencarian extends FilterBuku {
  final String _kata;

  FilterPencarian(String kata) : _kata = kata.trim().toLowerCase();

  @override
  bool cocok(Buku buku) => buku.judul.toLowerCase().contains(_kata);
}

class FilterKategori extends FilterBuku {
  final int _kategoriId;

  const FilterKategori(this._kategoriId);

  @override
  bool cocok(Buku buku) => buku.kategori?.id == _kategoriId;
}

/// Polymorphism: tiap filter menjalankan implementasi cocok() miliknya.
/// Semua filter diterapkan berurutan agar pencarian dan kategori bisa digabung.
List<Buku> saringKoleksi(
  Iterable<Buku> buku,
  Iterable<FilterBuku> filter,
) {
  var hasil = buku.where((b) => b.status == 'diterbitkan').toList();
  for (final strategi in filter) {
    hasil = strategi.saring(hasil);
  }
  hasil.sort((a, b) => a.judul.toLowerCase().compareTo(b.judul.toLowerCase()));
  return hasil;
}
