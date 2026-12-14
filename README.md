# Stokly

Aplikasi Flutter untuk Android dan iOS 15 ke atas. Stokly menyimpan barang dan transaksi secara lokal di SQLite. Daftar stok dari versi sebelumnya diimpor saat database dibuat.

- **Dashboard** menampilkan jumlah jenis barang, total modal, pemasukan, pengeluaran, dan saldo kas.
- **Barang** digunakan untuk menambah, mengubah, dan menghapus barang serta memperbarui jumlah stok.
- **Modal** mencatat setoran modal dalam rupiah.
- **Pemasukan dan pengeluaran** mencatat arus kas dalam rupiah, dengan tanggal pencatatan otomatis dan catatan opsional.
- **Profil** dibuka dari ikon pengguna di dashboard untuk mengubah nama dan kategori toko. Di bagian Keamanan, PIN 6 digit dapat diaktifkan, diubah, atau dinonaktifkan. Saat PIN aktif, Stokly terkunci setelah dibuka ulang atau kembali dari latar belakang. Pilih **Kunci sekarang** untuk menguncinya secara manual.

Saldo kas dihitung dari modal ditambah pemasukan lalu dikurangi pengeluaran. Stok dan transaksi kas dicatat secara terpisah.

## Menjalankan aplikasi

Hubungkan HP, lalu jalankan `make devices` dari folder proyek. Untuk Android, aktifkan USB debugging dan setujui akses komputer di HP. Untuk iPhone, aktifkan Developer Mode dan atur signing target Runner di Xcode.

```sh
make                         # Jalankan di perangkat yang terdeteksi
make run DEVICE=ID_HP         # Ganti ID_HP dengan ID dari make devices
```

Jalankan `flutter test` untuk memeriksa alur inventaris dan penyimpanan SQLite.
