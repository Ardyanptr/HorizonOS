# HorizonOS | Refactoring inti

## Analisis dan urutan kerja

Firmware menjalankan `init.lua` dari disk boot. Loader membaca metadata HOS1 sebelum kernel memilih pemeriksaan media dan installer atau shell terpasang. Shell menyediakan proxy partisi ke desktop. Compositor memanggil widget, window, menubar dan taskbar melalui konteks desktop. Aplikasi mengembalikan fungsi pembuat instance. Driver filesystem membutuhkan driver partisi melalui registri driver.

1. Pulihkan sintaks dan delay. Kompilasi awal Lua 5.2 berhenti di akhir blok desktop baris 368. Deklarasi dispatcher serta percabangan popup hilang. Kedua delay memakai global `time` yang tidak tersedia.
2. Satukan pemuatan modul dan sumber sinyal. Sebelumnya setiap pemanggil dapat memuat ulang kode atau mengambil input saat menunggu.
3. Pisahkan proses dan jendela. Monitor membaca ID dan waktu mulai yang belum diisi. Compositor, Settings dan menu mengharapkan widget serta fungsi kunci yang belum dipasang.
4. Lindungi operasi file. Penghitungan kapasitas menelusuri direktori berulang kali. Membuka tujuan dalam mode tulis dapat menghapus isi lama sebelum penulisan berhasil.

Referensi desain berasal dari [OS.lua](https://github.com/IgorTimofeev/MineOS/blob/master/OS.lua) untuk cache serta penanda modul yang sedang dimuat dan [Event.lua](https://github.com/IgorTimofeev/MineOS/blob/master/Libraries/Event.lua) untuk waktu tunggu berdasarkan timer terdekat. Implementasi ditulis untuk API HorizonOS tanpa menyalin kode MineOS.

## Kontrak runtime

- `load_module(path)` memakai path absolut virtual. Cache global memakai nilai lemah sehingga GC dapat melepas hasil tanpa referensi kuat. Driver dan event manager dipertahankan selama boot sampai sistem berhenti. `modules.lazy(path)` menghasilkan fungsi pemuat. `modules.unload(path)` menghapus entri yang tidak dipertahankan. Referensi yang sudah dipegang pemanggil tetap hidup. Penanda siklus dibersihkan juga ketika inisialisasi gagal.
- `kernel/events.lua` menjadi satu-satunya pembaca sinyal perangkat. `listen(name,fn)` dan `timer(seconds,fn,repeatTimer)` menghasilkan token untuk `cancel(token)`. `emit` memakai antrean komputer. `dispatch` memanggil listener sinkron. Callback harus singkat. Kegagalan membatalkan token dan mengisi `lastError`. Loop aktif memanggil `pull`. Timer dapat membangunkannya tanpa input.
- `sleep` dan `checkpoint` menahan sampai 64 sinyal untuk loop aktif. Saat penuh, sinyal tertua dibuang dan `dropped` bertambah. Input keyboard dan clipboard saat prompt privat tidak disiarkan ke listener. Mode modal memiliki inputnya sendiri. Antrean ini tidak menjamin pengiriman tanpa batas.
- Setiap sesi desktop memiliki manager dengan PID mulai 2. `start` mencatat aplikasi dan cleanup. `spawn` menjalankan tugas melalui `step` dan `coroutine.yield(detik)` dengan jeda minimum 50 ms. `timeout` membatasi waktu tidur desktop. `stop` menghapus entri dan menjalankan cleanup sekali. `shutdown` menghentikan tugas ketika desktop keluar. Task Manager mempertahankan konfirmasi dokumen kotor untuk aplikasi dan dapat membatalkan tugas jaringan. Monitor shell tanpa desktop masih menampilkan baris kernel dan shell statis.
- Callback UI tetap sinkron. Tugas latar berjalan kooperatif selama loop desktop aktif. Tidak ada preemption, isolasi, atau pengukuran heap per PID. Callback panjang atau prompt modal dapat menunda tugas lain. Resource yang dilacak mencakup permintaan jaringan, coroutine dan keterkaitan jendela. Modul yang memasang listener sendiri harus membatalkan token saat selesai.
- Desktop memeriksa 16 KiB setelah cadangan driver memori sebelum memuat aplikasi dan 8 KiB sebelum membuat instance. Ini ambang heuristik. Saat tertekan, desktop membuang referensi factory, memangkas buffer dan data aplikasi, lalu meminta GC bila tersedia. Buffer GPU, fallback scanline, damage rectangle dan mode hemat daya tetap dipakai.

## Penyimpanan dan pemulihan

Format HOS1 dan aturan mount terpanjang tetap berlaku. Cache ukuran payload per volume berlaku pada objek perangkat dan metadata yang sama. Setelah tulis berhasil, total diperbarui dari selisih ukuran. Rename, remove dan kegagalan commit membatalkan cache terkait. Panggil `proxy.invalidate()` setelah perubahan di luar proxy. Akses langsung dari perangkat lain dapat membuat kuota usang.

Satu penulis per volume. Periksa hasil `write` dan `close`, atau gunakan `abort` saat sumber gagal. Proxy menulis potongan hingga 4096 byte ke `.hos-new`, memeriksa ukuran setelah close, mencadangkan tujuan ke `.hos-old`, lalu mengganti tujuan. Append menyalin isi lama dahulu. Penggantian menghitung kuota akhir dan memerlukan ruang fisik untuk salinan baru. Penyimpanan lock mempertahankan konvensi pemulihan `.hde-old`.

Kegagalan rename memicu upaya pemulihan. Tidak ada jurnal tahan mati listrik. Jika disk terlepas atau pemulihan gagal, pertahankan kedua berkas sementara, periksa isinya dan pulihkan cadangan ke nama asli saat tujuan hilang. Nama pemulihan yang masih terpakai memblokir penulisan ulang. Perlindungan proxy berlaku pada sistem terpasang. Akses komponen mentah di media instalasi memiliki semantik driver aslinya.

## Perubahan file

| Area | File |
| --- | --- |
| Baru | kernel/events.lua, kernel/process.lua, tests/core.lua, tests/run.py, ARSITEKTUR.md |
| Boot dan driver | init.lua, kernel/core.lua, kernel/crash.lua, drivers/drivers.lua, drivers/timer.lua, drivers/filesystem.lua |
| Desktop | desktop/desktop.lua, desktop/files.lua, desktop/preferences.lua, desktop/lock.lua, libraries/pbkdf2.lua |
| Sistem dan instalasi | system/shell.lua, system/monitor.lua, system/fileutils.lua, system/diskcheck.lua, installer/launch.lua, installer/partition.lua, installer/install.lua |

## Verifikasi

Jalankan dari root HorizonOS dengan Python dan Lupa 2.9 di host pengembangan. Keduanya hanya dipakai oleh pengujian.

```sh
python tests/run.py 5.2
python tests/run.py 5.3
```

Tahap awal lulus kompilasi 62 file dan uji delay setelah koreksi. Tahap event lulus 63 file dan uji antrean. Tahap proses lulus 64 file serta uji lifecycle. Suite akhir lulus pada kedua versi Lua untuk 64 file termasuk pengujian.

Simulasi menguji timer berulang, listener, sinyal kustom, input privat, siklus dan pemuatan ulang modul, Task Manager, pembatalan jaringan, penolakan RAM rendah dan timeout idle hemat daya. Disk dalam memori menguji rollback installer, instalasi Desktop dengan /drivers terpisah, kuota, append, abort, rename antarvolume, cache serta kegagalan write, close dan rename. Boot media mencapai penantian pertama installer. Boot terpasang mencapai desktop lalu prompt shell setelah logout. Pemeriksaan awal 17 aplikasi mencakup Task Manager melalui renderer software.

Simulasi mengganti display fisik dan penangan crash saat boot. Tidak ada verifikasi visual piksel, pengujian menyeluruh setiap menu, jaringan nyata, perangkat OpenComputers atau pemadaman saat commit. Cache mengurangi pembacaan dan traversal berulang dengan biaya tabel tambahan. Penyimpanan sementara menambah I/O. Tidak ada angka benchmark RAM, CPU atau waktu boot. Untuk validasi perangkat, ulangi instalasi pada disk kosong, buka dan tutup aplikasi berulang, periksa sisa RAM dan buffer, lalu uji simpan serta boot ulang dengan data cadangan.

## Respons desktop

Uji tambahan di tests/core.lua menghitung panggilan display.fill dan display.erase pada layar simulasi 80 x 25 dengan wallpaper Sunset, animasi mati dan jalur buffer GPU aktif. Kedua runtime menghasilkan hitungan yang sama.

| Skenario | Sebelum | Sesudah |
| --- | ---: | ---: |
| Membuka Terminal dari taskbar | 146 | 15 |
| Menggeser Terminal 10 kali dengan interval 0,05 detik | 1437 | 176 |
| Satu sampel widget Apps tanpa perubahan | 20 | 0 |

desktop/wallpaper.lua dan libraries/gui.lua membatasi tile sesuai area gambar dan jendela aktif. desktop/compositor.lua melewati lapisan di belakang popup. desktop/desktop.lua memperbarui baris menu terpilih, mempertahankan koordinat drop dan menghitung jeda drag setelah frame selesai. desktop/widgets.lua membatasi pembaruan saat nilai tampilan berubah. applications/terminal.lua mengembalikan area prompt untuk pengetikan biasa. Selama drag jendela, sampling widget dan monitor ditunda hingga dilepas.

Simulasi dengan biaya present 0,2 detik menggabungkan tujuh sinyal drag beruntun dan satu drop menjadi dua present. Hitungan operasi ini tidak mengukur FPS atau latensi perangkat. Menutup jendela masih perlu menggambar ulang latar yang terlihat kembali.
