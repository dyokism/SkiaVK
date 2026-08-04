# SkiaVK

<p align="center">
  <img src="vulkan.webp" alt="Logo Vulkan" width="600">
</p>

<p align="center">
  <strong>Paksa rendering Vulkan di Android, dengan proteksi bootloop bawaan.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Lisensi-MIT-708090?style=for-the-badge" alt="Lisensi">
  <img src="https://img.shields.io/badge/Android-10.0%2B-78c257?style=for-the-badge&logo=android&logoColor=white" alt="Android">
  <img src="https://img.shields.io/badge/Versi-2.3.3-0078d7?style=for-the-badge&logo=github&logoColor=white" alt="Versi">
  <img src="https://img.shields.io/badge/Root-KSU%20%7C%20APatch%20%7C%20Magisk-e52b20?style=for-the-badge&logo=linux&logoColor=white" alt="Root">
  <br>
  <br>
  <a href="README.md">English</a> | <a href="README.id.md">Bahasa Indonesia</a>
</p>

## Deskripsi

SkiaVK mengganti renderer bawaan HWUI dari OpenGL ke Vulkan. Hasilnya UI lebih mulus, latensi animasi lebih rendah, dan pemanfaatan GPU lebih optimal di perangkat yang mendukung.


## Kenapa Pakai SkiaVK?

- **UI super mulus**: Rendering Vulkan bikin animasi lebih cepat dan minim lag GPU.
- **Proteksi bootloop**: Otomatis nonaktif setelah 3x gagal boot pakai penulisan file atomic yang aman.
- **Recovery sekali ketuk**: Aktifkan ulang modul dan reset counter lewat tombol **Action** di root manager.
- **Proteksi Vulkan software**: Blokir instalasi di emulator atau perangkat dengan renderer software (SwiftShader, Lavapipe) supaya GUI nggak freeze.

Diuji di **Samsung Galaxy S23 (Snapdragon 8 Gen 2)** pakai KernelSU-Next. Overlay GPUWatch menampilkan pipeline Vulkan (`skiavk`) aktif:

<p align="center">
  <img src="s23_verify.webp" alt="GPUWatch menunjukkan SkiaVK aktif" width="500">
</p>


## Persyaratan

| Persyaratan | Detail |
|-------------|--------|
| Android | 10.0+ (API 29+) |
| Hardware | Perangkat dengan dukungan Vulkan hardware |
| Root | Magisk, KernelSU, atau APatch |


## Instalasi & Konfigurasi

1. Download `SkiaVK.zip` terbaru dari [Releases](https://github.com/dyokism/SkiaVK/releases).
2. Flash lewat tab **Modules** di root manager.
3. **Reboot** untuk mengaktifkan.

### Detail Teknis

SkiaVK bekerja lewat injeksi properti. Data persisten disimpan di `/data/adb/skia_vulkan/`:
- **Log**: `/data/adb/skia_vulkan/skia_vulkan.log` (ditimpa setiap boot)
- **Status boot**: `/data/adb/skia_vulkan/boot_state` (counter bootloop)

**Properti yang diinjeksi (early boot):**
- `debug.hwui.renderer=skiavk`

### RenderEngine (Opsional)

Kamu juga bisa memaksa **SurfaceFlinger RenderEngine** pakai Vulkan (`debug.renderengine.backend=skiavk`).

> [!WARNING]
> RenderEngine Vulkan masih eksperimental di beberapa ROM dan bisa bikin glitch UI atau layar berkedip. Gunakan dengan risiko sendiri.

* **Aktifkan**:
  ```bash
  su -c "touch /data/adb/skia_vulkan/enable_renderengine"
  ```
* **Nonaktifkan**:
  ```bash
  su -c "rm -f /data/adb/skia_vulkan/enable_renderengine"
  ```
  *(Reboot diperlukan untuk menerapkan)*


## Lisensi

Proyek ini dilisensikan di bawah MIT License. Lihat [LICENSE](LICENSE) untuk detail lengkap.
