# ToothGauge

Lihat persentase baterai aksesori Bluetooth langsung di menu bar Mac. Klik ikon baterai untuk melihat semua perangkat yang terhubung. Untuk earbud yang mendukungnya, menu menampilkan baterai kiri, kanan, dan casing secara terpisah.

## Instalasi

1. Unduh [ToothGauge.zip dari GitHub Releases](https://github.com/rizqiramadhannn/ToothGauge/releases/latest/download/ToothGauge.zip).
2. Ekstrak ZIP, pindahkan **ToothGauge.app** ke folder **Applications**, lalu buka.
3. Hubungkan aksesori melalui pengaturan Bluetooth macOS. Ikon ToothGauge muncul di menu bar.

Mendukung macOS 13 Ventura atau lebih baru, di Mac Apple Silicon dan Intel. Paket rilis menggunakan tanda tangan lokal (*ad hoc*) dan belum dinotarisasi Apple. Jika macOS memblokir unduhan, aplikasi juga bisa dibangun langsung dari kode sumber dengan langkah di bawah.

## Penggunaan

- **Otomatis** menampilkan persentase terendah di antara perangkat yang melaporkan baterai. Untuk earbud dengan pembacaan terpisah, angka berasal dari sisi dengan daya terendah. Daya casing dipakai jika hanya angka itu yang tersedia.
- **Klik nama perangkat** untuk menyematkan angkanya ke menu bar. Jika perangkat terputus, ToothGauge menampilkan perangkat lain yang tersedia. Pilihan semula kembali saat perangkat tersambung lagi.
- **Perbarui** membaca ulang baterai saat itu juga. Aplikasi memperbarui data setiap menit dan saat Mac bangun dari tidur.
- **Ikon bergaris tanpa angka** muncul saat belum ada persentase yang bisa ditampilkan. Buka menu untuk melihat apakah Bluetooth mati, aksesori terputus, atau perangkat belum melaporkan baterainya.

Aksesori yang tidak membagikan persentase ke macOS tetap muncul di daftar dengan keterangan *Baterai tidak tersedia*. Angka 0% hanya ditampilkan jika dilaporkan oleh perangkat. Menu menggunakan bahasa Indonesia atau Inggris mengikuti preferensi bahasa Mac.

## Membangun dari sumber

Di Mac dengan Xcode atau Command Line Tools yang menyediakan Swift 5.9 atau lebih baru, jalankan:

```sh
git clone https://github.com/rizqiramadhannn/ToothGauge.git
cd ToothGauge
swift test
./scripts/build-app.sh
open dist/ToothGauge.app
```

Untuk membuat ZIP rilis universal, jalankan `./scripts/build-app.sh --universal`. Bundel aplikasi dan `ToothGauge.zip` ada di `dist/`.

Untuk memeriksa data yang diterima aplikasi dari macOS, jalankan perintah berikut di folder proyek. Hasilnya mencantumkan nama aksesori yang terhubung dan angka baterai yang tersedia.

```sh
dist/ToothGauge.app/Contents/MacOS/ToothGauge --snapshot
```

## Cara kerja dan privasi

ToothGauge membaca daftar koneksi dan informasi baterai dari `system_profiler`. Bila aksesori input tidak memiliki angka di laporan itu, aplikasi memeriksa data HID (*Human Interface Device*) melalui IOKit dan mencocokkan alamat Bluetooth aksesori yang terhubung. Seluruh pemrosesan berlangsung di Mac. Pilihan perangkat tersimpan di preferensi lokal.

## Lisensi

Kode sumber dan aset aplikasi tersedia di bawah [lisensi MIT](LICENSE).
