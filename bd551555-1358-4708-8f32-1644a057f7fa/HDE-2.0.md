# Horizon Desktop Environment 2.0

## Penggunaan

| Tindakan | Kontrol |
| --- | --- |
| Pilih atau buka shortcut | Klik sekali untuk memilih, dua kali dalam 0,45 detik untuk membuka |
| Pindah shortcut | Seret lalu lepas. Posisi yang bertabrakan dengan shortcut lain dikembalikan |
| Atur desktop | Klik kanan area kosong untuk membuat shortcut, merapikan grid, mengubah snap, membuka widget atau Settings |
| Hapus shortcut | Klik kanan ikon lalu pilih Remove shortcut. Aplikasi tetap terpasang |
| Buka aplikasi | Start. Gulir, gunakan panah atau klik tanda di tepi menu jika layar pendek |
| Buka berkas Lua | Start lalu Lua files membuka Finder di /home/Apps jika belum ada jendela Lua |
| Sematkan aplikasi | Klik kanan grup taskbar atau klik kanan Start dan pilih Pin / Unpin |
| Pilih instance | Klik grup berangka atau gunakan Alt+Tab. Tanda + menunjukkan satu instance, warna biru menandai jendela aktif |
| Buat instance | File lalu New window atau klik kanan grup. Tersedia untuk Terminal, Editor dan Finder |
| Ubah ukuran | Seret tanda / di sudut kanan bawah jendela biasa |
| Posisikan jendela | Seret bilah judul ke sisi kiri, kanan, atau baris teratas untuk memenuhi layar |
| Pulihkan | Klik ganda judul atau tekan tombol = pada bilah judul |
| Buka menu utama | Esc. F12 membuka layar kunci bila passcode telah disetel |

Jendela membutuhkan lebar minimal 38 sel dan tinggi 11 baris, kecuali About yang dapat menggunakan 10 baris. Batas layar selalu didahulukan. Di layar kurang dari 76 kolom, dua jendela yang ditempel di sisi berbeda dapat bertumpang tindih. Menu More + menampung grup yang tidak muat di taskbar.

## Arsitektur

- `desktop/manager.lua` mengelola urutan jendela, fokus, geometri, input judul, resize dan lifecycle. `d.wm.byId` mengacu ke jendela per PID. `d.apps[name]` tetap tersedia untuk pemanggil lama. `system/monitor.lua` memilih PID tertentu. Penutupan melewati pemeriksaan dokumen kotor dan cleanup proses. Instance berbagi runtime, sistem berkas dan clipboard.
- `desktop/shortcuts.lua` menyimpan posisi, snap dan pin ke `/.horizon-layout` dalam format HDL1. Baris I berisi nama aplikasi dan koordinat, P berisi nama pin. Perubahan disimpan melalui desktop/files.lua. Jika disk tidak dapat ditulis, sesi tetap bisa dipakai dan kesalahan ditampilkan. Ikon yang tidak muat saat resolusi turun disimpan untuk resolusi lebih tinggi. Klik Auto arrange untuk merapikan ikon yang terlihat.
- `desktop/icons.lua` memakai lima byte yang ditulis sebagai heksadesimal untuk setiap ikon 5 x 6 piksel. Tiga baris karakter blok membentuk ikon. Launcher dan taskbar menggunakan satu baris ringkas. Dekode berlangsung saat pertama kali diperlukan. Cache dikosongkan saat tekanan memori. Ikon File menggantikan aset yang hilang.
- `desktop/controls.lua` memuat kontrol internal, layout vertikal, dialog dan pengolahan input. Aplikasi bisa memakai fungsi gambar melalui `v.ui` sambil mempertahankan handler lama. `desktop/theme.lua` menyediakan warna, spacing dan padding terang atau gelap. `desktop/window.lua` menggambar bingkai dan membatasi area isi.
- `desktop/desktop.lua`, `desktop/compositor.lua`, `desktop/menubar.lua`, `desktop/taskbar.lua` dan `desktop/office.lua` mengintegrasikan menu, ikon, jendela, grup, dan tampilan dokumen. Desktop menggambar wallpaper, shortcut, widget, jendela lalu popup. Widget tetap bisa menutupi shortcut jika ditempatkan di posisi yang sama.
- Finder mendapat ikon, daftar dan grid, navigasi, scrollbar dan sidebar adaptif. Settings menggunakan tab, checkbox, switch dan pilihan wallpaper. Terminal membungkus riwayat yang terlalu lebar. Editor mengikuti kursor saat resize. Browser dapat digeser horizontal dengan panah kiri dan kanan saat keluar dari mode alamat. Task Manager memakai tombol dan scrollbar. About, Store, Paint, Words, Sheets, Slides, Mesh, Cut, Rally, Physics dan Lua memakai pembaruan bingkai atau kontrol bersama. Physics memiliki slider pantulan ketika ruang cukup.
- `installer/install.lua` memverifikasi modul baru untuk profil Desktop dan mengecualikan tata letak pribadi dari penyalinan media. Konfigurasi HDE1, HDE2, widget HW1 dan passcode menggunakan jalur sebelumnya. Kernel, filesystem, loader, event manager dan scheduler tidak diubah.

[GUI.lua MineOS](https://github.com/IgorTimofeev/MineOS/blob/master/Libraries/GUI.lua) digunakan untuk meninjau cakupan kontrol, container, layout dan fungsi jendela. Implementasi serta pola piksel ditulis untuk HorizonOS. Tidak ada dependensi runtime baru atau SDK publik.

## Validasi

Dari root HorizonOS dengan Python dan Lupa 2.9 pada host pengembangan, jalankan kedua perintah berikut.

```sh
python tests/run.py 5.2
python tests/run.py 5.3
```

Kedua versi lulus pada baseline 64 file Lua, tahap ikon 66, window manager serta taskbar 67, dan kontrol serta migrasi aplikasi 68. Jumlah ini termasuk tes. Pengujian tambahan ada di `tests/core.lua`.

- [x] Boot media dan sistem terpasang, installer, shell, scheduler, driver timer, event, modul dan filesystem simulasi.
- [x] Shortcut, klik ganda, fallback ikon, posisi setelah muat ulang, auto-arrange, pin/unpin, pengelompokan dan pemilihan instance.
- [x] PID, fokus, Alt+Tab, minimize, snap kiri/kanan/atas, batas resize, maximize, restore, konfirmasi dirty, close dan cleanup permintaan jaringan.
- [x] Pembukaan 17 aplikasi, resize, zoom dan restore di 50 x 16 software dan 160 x 50 GPU simulasi. Uji memeriksa batas koordinat teks pada jalur ini. Pengujian 80 x 25 mencakup desktop, operasi render dan fallback software.
- [x] Penolakan peluncuran saat RAM rendah, timeout Eco, HDE1 ke HDE2, pembacaan HW1, menu ringkas dan pemulihan jumlah shortcut setelah perubahan resolusi.

### Operasi display pada 80 x 25

Snapshot Git `c1ff198` dan HDE 2.0 menggunakan skenario yang sama, wallpaper Sunset, animasi mati, dan buffer GPU simulasi. Untuk baseline, penghitung teks ditambahkan dalam memori ke tes snapshot dan dofile diarahkan ke sumber snapshot. Angka sebelum dan sesudah berurutan menyatakan jumlah pemanggilan fungsi display. Fill mencakup erase. Setiap jenis operasi dapat memiliki biaya berbeda.

| Skenario | Fill sebelum / sesudah | Text sebelum / sesudah | Present sebelum / sesudah |
| --- | ---: | ---: | ---: |
| Gambar awal desktop | 245 / 242 | 15 / 35 | 1 / 1 |
| Buka menu H | 7 / 2 | 6 / 6 | 1 / 1 |
| Pindah pilihan | 3 / 2 | 2 / 2 | 1 / 1 |
| Tutup menu | 29 / 26 | 15 / 25 | 3 / 3 |
| Buka Terminal | 15 / 12 | 21 / 20 | 3 / 3 |
| Ketik satu karakter | 1 / 1 | 1 / 1 | 1 / 1 |
| Geser Terminal 10 langkah | 176 / 166 | 60 / 67 | 10 / 10 |
| Tutup Terminal | 140 / 137 | 15 / 15 | 3 / 3 |
| Sampel widget Apps tanpa perubahan | 0 / 0 | 0 / 0 | 0 / 0 |

Ikon menambah jumlah panggilan teks saat pertama tampil dan saat area desktop terlihat kembali. Penggeseran cepat tetap menggabungkan damage selama perangkat sibuk. Cache ikon dan state per jendela membutuhkan RAM tambahan. Belum ada pengukuran RAM aktual, latensi, FPS atau konsumsi energi.

### Belum selesai diverifikasi

- [ ] Uji perangkat OpenComputers nyata untuk GPU tier 1, 2 dan 3, warna palet terbatas, bentuk glyph blok, dukungan buffer, serta penerusan Alt+Tab dari host Minecraft. Simulasi mengganti glyph dengan karakter satu sel.
- [ ] Validasi visual dan interaksi lengkap setiap aplikasi dengan dokumen besar, banyak jendela, koneksi internet dan sesi panjang. Tes pembukaan dan resize tidak mencakup setiap alur aplikasi.
- [ ] Uji kehabisan memori fisik. Simulasi mengatur nilai freeMemory dan tidak membatasi heap VM seperti komputer di dalam gim.
