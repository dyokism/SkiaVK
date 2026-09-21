# SkiaVK

<p align="center">
  <img src="vulkan.webp" alt="Logo Vulkan" width="600">
</p>

<p align="center">
  <strong>Paksa rendering Vulkan di Android dengan proteksi bootloop otomatis.</strong>
</p>

<p align="center">
  <a href="README.md">English</a> | <a href="README.id.md">Bahasa Indonesia</a>
</p>

## Ringkasan

Banyak sistem Android masih memakai OpenGL sebagai pipeline default HWUI. SkiaVK mengubah backend renderer 2D HWUI ke Vulkan (`skiavk`). Perubahan ini mengalihkan antrean grafis ke GPU secara asinkron, memangkas latensi frame, dan membagi beban CPU ke beberapa core sekaligus.

Penjelasan teknis arsitektur grafis tersedia di [RENDERING_REFERENCE.md](RENDERING_REFERENCE.md).

## Fitur

- Mengalihkan rendering antarmuka aplikasi ke Vulkan agar frame rate lebih stabil.
- Proteksi bootloop otomatis yang menonaktifkan modul jika gagal boot tiga kali berturut-turut.
- Tombol Action di root manager untuk cek diagnostik pipeline grafis dan pemulihan instan.
- Pengecekan HAL yang memblokir emulator software (SwiftShader, Lavapipe) agar antarmuka tidak macet.
- Dukungan komposisi SurfaceFlinger multithread lewat opsi RenderEngine.

## Persyaratan

| Komponen | Spesifikasi Minimum |
| :--- | :--- |
| Versi Android | Android 10 (API 29) atau lebih baru |
| Driver Grafis | Driver Vulkan hardware (`vulkan.*.so`) |
| Manajer Root | Magisk (v20.4+), KernelSU, atau APatch |

## Instalasi

1. Unduh arsip `SkiaVK.zip` terbaru dari halaman [Releases](https://github.com/dyokism/SkiaVK/releases).
2. Pasang berkas zip melalui menu **Modules** di root manager.
3. Muat ulang (reboot) perangkat untuk mengaktifkan pipeline Vulkan.

## Konfigurasi

SkiaVK menyimpan berkas status dan konfigurasinya di `/data/adb/modules_config/skia_vulkan/`. Pembaruan dari versi lawas otomatis memindahkan data dari lokasi lama.

- **Berkas log**: `/data/adb/modules_config/skia_vulkan/skia_vulkan.log`
- **Berkas status boot**: `/data/adb/modules_config/skia_vulkan/boot_state`

Modul ini menetapkan properti sistem berikut saat awal boot:
```properties
debug.hwui.renderer=skiavk
```

### Opsi RenderEngine

Kamu juga bisa mengatur RenderEngine di SurfaceFlinger agar memakai Vulkan multithread (`skiavkthreaded`).

> [!WARNING]
> Komposisi SurfaceFlinger Vulkan sangat bergantung pada kestabilan driver vendor. Jika driver bermasalah menangani transisi gambar, tampilan layar bisa berkedip.

Mengaktifkan RenderEngine multithread:
```bash
su -c "mkdir -p /data/adb/modules_config/skia_vulkan && touch /data/adb/modules_config/skia_vulkan/renderengine"
```

Jika ingin memakai backend khusus seperti `skiavk` single-thread, tulis nama backend ke berkas konfigurasi:
```bash
su -c "echo skiavk > /data/adb/modules_config/skia_vulkan/renderengine"
```

Menonaktifkan RenderEngine:
```bash
su -c "rm -f /data/adb/modules_config/skia_vulkan/renderengine"
```

Perangkat harus dimuat ulang (reboot) agar setelan RenderEngine aktif.

## Tombol Action

Kamu bisa menekan tombol **Action** pada kartu SkiaVK di KernelSU, APatch, atau Magisk kapan saja:

- **Saat sistem normal**: Menampilkan laporan diagnostik berisi renderer HWUI yang aktif, backend RenderEngine, driver HAL Vulkan yang terdeteksi, chipset SoC, dan versi Android.
- **Saat proteksi bootloop aktif**: Otomatis mengaktifkan kembali modul, mereset hitungan boot, dan menyiapkan modul agar aktif lagi pada boot berikutnya.
