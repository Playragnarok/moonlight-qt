# Moonlight PC

[Moonlight PC](https://moonlight-stream.org) เป็นไคลเอนต์โอเพนซอร์สสำหรับพีซี เพื่อสตรีมเกมจาก NVIDIA GameStream และ [Sunshine](https://github.com/LizardByte/Sunshine)

นอกจากเวอร์ชันพีซีแล้ว ยังมีเวอร์ชันมือถือสำหรับ [Android](https://github.com/moonlight-stream/moonlight-android) และ [iOS](https://github.com/moonlight-stream/moonlight-ios)

ติดตามการพัฒนาได้ที่ [Discord](https://moonlight-stream.org/discord) และช่วยแปลภาษาได้ที่ [Weblate](https://hosted.weblate.org/projects/moonlight/moonlight-qt/)

[![Downloads](https://img.shields.io/github/downloads/moonlight-stream/moonlight-qt/total)](https://github.com/moonlight-stream/moonlight-qt/releases)
[![Translation Status](https://hosted.weblate.org/widgets/moonlight/-/moonlight-qt/svg-badge.svg)](https://hosted.weblate.org/projects/moonlight/moonlight-qt/)

## ฟีเจอร์หลัก
- ถอดรหัสวิดีโอด้วยฮาร์ดแวร์ (Hardware Acceleration) บน Windows, macOS และ Linux
- รองรับโคเดก H.264, HEVC และ AV1 (AV1 ต้องใช้ Sunshine และ GPU เครื่องโฮสต์ที่รองรับ)
- รองรับสีแบบ YUV 4:4:4 (เฉพาะ Sunshine)
- รองรับการสตรีม HDR
- รองรับระบบเสียงรอบทิศทาง 7.1
- รองรับมัลติทัชสูงสุด 10 จุด (เฉพาะ Sunshine)
- รองรับจอยเกมพร้อมระบบสั่น (Force Feedback) และเซนเซอร์จับการเคลื่อนไหว สูงสุด 16 ผู้เล่น
- รองรับทั้งโหมดจับเคอร์เซอร์สำหรับเล่นเกม (Pointer Capture) และควบคุมเมาส์โดยตรงสำหรับใช้งานเดสก์ท็อประยะไกล
- รองรับการส่งคีย์ลัดระบบ เช่น `Alt+Tab` ไปยังเครื่องโฮสต์

## ดาวน์โหลด
- [Windows, macOS และ Steam Link](https://github.com/moonlight-stream/moonlight-qt/releases)
- [Snap (สำหรับ Linux ตระกูล Ubuntu)](https://snapcraft.io/moonlight)
- [Flatpak (สำหรับ Linux ดิสโทรอื่น)](https://flathub.org/apps/details/com.moonlight_stream.Moonlight)
- [AppImage](https://github.com/moonlight-stream/moonlight-qt/releases)
- [Raspberry Pi 4 และ 5](https://github.com/moonlight-stream/moonlight-docs/wiki/Installing-Moonlight-Qt-on-Raspberry-Pi-4)
- [แพ็กเกจ Debian สำหรับ ARM 32-bit / 64-bit ทั่วไป](https://github.com/moonlight-stream/moonlight-docs/wiki/Installing-Moonlight-Qt-on-ARM%E2%80%90based-Single-Board-Computers) (ไม่สำหรับ Raspberry Pi)
- [แพ็กเกจ Debian สำหรับ RISC-V (ทดลอง)](https://github.com/moonlight-stream/moonlight-docs/wiki/Installing-Moonlight-Qt-on-RISC%E2%80%90V-Single-Board-Computers)
- [NVIDIA Jetson และ Nintendo Switch (Ubuntu L4T)](https://github.com/moonlight-stream/moonlight-docs/wiki/Installing-Moonlight-Qt-on-Linux4Tegra-(L4T)-Ubuntu)

### Nightly Builds
- [ดาวน์โหลด](https://nightly.link/moonlight-stream/moonlight-qt/workflows/build/master)

### ขอบคุณเป็นพิเศษ

[![Hosted By: Cloudsmith](https://img.shields.io/badge/OSS%20hosting%20by-cloudsmith-blue?logo=cloudsmith&style=flat-square)](https://cloudsmith.com)

พื้นที่โฮสต์คลังแพ็กเกจ Debian และ L4T ของ Moonlight ได้รับการสนับสนุนฟรีจาก [Cloudsmith](https://cloudsmith.com)

---

## การ Build จากซอร์สโค้ด

### ความต้องการของระบบ

#### Windows
- Qt 6.11 SDK ขึ้นไป (เลือกคอมโพเนนต์ **MSVC** เท่านั้น ไม่รองรับ MinGW)
- [Visual Studio 2026](https://visualstudio.microsoft.com/downloads/) (ใช้รุ่น Community ได้)
- [7-Zip](https://www.7-zip.org/) (จำเป็นเฉพาะเมื่อสร้างตัวติดตั้งสำหรับเครื่องอื่น)
- Graphics Tools (จำเป็นเฉพาะ Debug build)
  - เปิดติดตั้งได้ใน Windows Settings → Optional Features
  - หรือรัน `dism /online /add-capability /capabilityname:Tools.Graphics.DirectX~~~~0.0.1.0` แล้วรีสตาร์ท

#### macOS
- Qt 6.11 SDK ขึ้นไป
- Xcode 15 ขึ้นไป
- [create-dmg](https://github.com/sindresorhus/create-dmg) (จำเป็นเฉพาะเมื่อสร้างไฟล์ DMG สำหรับเครื่องอื่น)

#### Linux / Unix
- แนะนำ Qt 6 (รองรับ Qt 5.12 ขึ้นไปเช่นกัน โดยใช้ `qmake` แทน `qmake6`)
- GCC หรือ Clang
- FFmpeg 4.0 ขึ้นไป
- แพ็กเกจที่ต้องติดตั้ง:
  - **Debian / Ubuntu:**
    - พื้นฐาน: `libegl1-mesa-dev libgl1-mesa-dev libopus-dev libsdl2-dev libsdl2-ttf-dev libssl-dev libavcodec-dev libavformat-dev libswscale-dev libva-dev libvdpau-dev libxkbcommon-dev wayland-protocols libdrm-dev libexpat1-dev`
    - Qt 6 (แนะนำ): `qt6-base-dev qt6-declarative-dev libqt6svg6-dev qt6-wayland qml6-module-qtquick-controls qml6-module-qtquick-templates qml6-module-qtquick-layouts qml6-module-qtqml-workerscript qml6-module-qtquick-window qml6-module-qtquick`
    - Qt 5: `qtbase5-dev qt5-qmake qtdeclarative5-dev qtquickcontrols2-5-dev qml-module-qtquick-controls2 qml-module-qtquick-layouts qml-module-qtquick-window2 qml-module-qtquick2 qtwayland5`
  - **RedHat / Fedora (ต้องเปิด RPM Fusion):**
    - พื้นฐาน: `openssl-devel SDL2-devel SDL2_ttf-devel ffmpeg-devel libva-devel libvdpau-devel opus-devel pulseaudio-libs-devel alsa-lib-devel libdrm-devel expat-devel`
    - Qt 6 (แนะนำ): `qt6-qtsvg-devel qt6-qtdeclarative-devel`
    - Qt 5: `qt5-qtsvg-devel qt5-qtquickcontrols2-devel`
- หากต้องการ Build ตัวเรนเดอร์ Vulkan ต้องใช้ `libplacebo-dev` / `libplacebo-devel` เวอร์ชัน 7.349.0 ขึ้นไป และ FFmpeg 6.1 ขึ้นไป

#### Steam Link
- โคลน [Steam Link SDK](https://github.com/ValveSoftware/steamlink-sdk) ลงในเครื่อง
- ตั้งค่า environment variable `STEAMLINK_SDK_PATH` ชี้ไปยังโฟลเดอร์ SDK

**ข้อจำกัดด้านฮาร์ดแวร์ของ Steam Link**
- ความละเอียดสูงสุด: **1080p (1920x1080)**
- เฟรมเรตสูงสุด: **60 FPS**
- บิตเรตวิดีโอสูงสุด: **40 Mbps**
- **ไม่รองรับการสตรีม HDR**

#### Docker
สามารถใช้คอนเทนเนอร์สำเร็จรูปพร้อม dependencies สำหรับหลายสถาปัตยกรรมได้ที่ [moonlight-packaging](https://github.com/cgutman/moonlight-packaging)

---

### ขั้นตอนการตั้งค่าและ Build
1. **ติดตั้ง Qt SDK** (และ Qt Creator หากต้องการ) จาก https://www.qt.io/download
   - บน macOS ติดตั้งผ่าน Homebrew ได้ (หากต้องการ Debug build ให้ใช้ `brew install qt --with-debug`)
   - บน Linux ติดตั้งจากตัวจัดการแพ็กเกจได้ (ต้องเป็น Qt 5.12 ขึ้นไป)
   - Steam Link ไม่ต้องติดตั้งขั้นตอนนี้ เพราะใน SDK มี Qt 5.14 มาให้แล้ว
2. **ดาวน์โหลด Submodule และ Dependencies** (ควรรันซ้ำทุกครั้งหลัง pull โค้ดใหม่)
   - รัน `git submodule update --init --recursive` ในโฟลเดอร์ `moonlight-qt/`
   - บน Windows รัน `setup-deps.ps1` / บน macOS รัน `setup-deps.py`
3. **เปิดโปรเจกต์ใน Qt Creator หรือ Build ผ่าน Command Line**
   - **สร้างไฟล์สำหรับแจกจ่าย (ใช้สคริปต์ในโฟลเดอร์ `scripts` จาก root ของโปรเจกต์):**
     - Windows: รัน `scripts\build-arch.bat` และ `scripts\generate-bundle.bat` ใน Qt Command Prompt (ต้องมี 7-Zip ใน `%PATH%`)
     - macOS: รัน `scripts/generate-dmg.sh` (ต้องมีโฟลเดอร์ `bin` ของ Qt ใน `$PATH`)
     - Steam Link: รัน `scripts/build-steamlink-app.sh`
   - **Build สำหรับพัฒนาบน macOS / Linux:**
     - รัน `qmake6 moonlight-qt.pro` แล้วตามด้วย `make debug` หรือ `make release` (ไฟล์ผลลัพธ์อยู่ที่ `app/moonlight`)
   - **Build สำหรับอุปกรณ์ Embedded:**
     - รัน `qmake6 "CONFIG+=embedded" moonlight-qt.pro` (ตัดโหมดหน้าต่าง ลิงก์ Discord/Help และฟีเจอร์ที่ไม่จำเป็นออก)
     - หากอุปกรณ์มี GPU ประสิทธิภาพต่ำ ให้เพิ่ม `"CONFIG+=gpuslow"` เพื่อใช้การเรนเดอร์ KMSDRM โดยตรงแทน GL/Vulkan

## การมีส่วนร่วม (Contribute)
1. Fork โปรเจกต์
2. แก้ไขหรือเพิ่มโค้ด
3. ส่ง Pull Request

ดูข้อมูลและลิงก์ทั้งหมดเพิ่มเติมได้ที่ [เว็บไซต์หลักของ Moonlight](https://moonlight-stream.org)
