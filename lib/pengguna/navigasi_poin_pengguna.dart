import 'package:flutter/material.dart';

import 'poin_penukaran.dart';

/// Tujuan setelah halaman Poin ditutup melalui navbar.
enum TujuanPoin { beranda, perpustakaan, progres }

/// Mengembalikan pilihan navigasi kepada pemanggil. Tidak menumpuk halaman
/// utama baru dari dalam halaman Poin dan tidak mengubah kode pemilik fitur.
Future<TujuanPoin?> bukaHalamanPoin(
  BuildContext context, {
  required int anakId,
  String? namaAnak,
  int? poin,
}) {
  return Navigator.of(context).push<TujuanPoin>(
    MaterialPageRoute<TujuanPoin>(
      builder: (konteksPoin) {
        void pilih(TujuanPoin tujuan) {
          if (ModalRoute.of(konteksPoin)?.isCurrent != true) return;
          Navigator.of(konteksPoin).pop(tujuan);
        }

        return PoinPenukaranPage(
          anakId: anakId,
          namaAnakAwal: namaAnak,
          poinAwal: poin,
          onBeranda: () => pilih(TujuanPoin.beranda),
          onPerpustakaan: () => pilih(TujuanPoin.perpustakaan),
          onProgres: () => pilih(TujuanPoin.progres),
        );
      },
    ),
  );
}
