<p align="center">
  <img src="assets/ktan-logo.png" width="160" alt="KTAN Launcher logosu">
</p>

<h1 align="center">KTAN Launcher</h1>

<p align="center">iPhone ve iPad için Minecraft: Java Edition · Rust / Horizon motoru</p>

<p align="center">
  <a href="README.md">English</a> · Türkçe ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/releases">Sürümler</a> ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/issues">Sorunlar</a>
</p>

KTAN Launcher, iPhone ve iPad üzerinde Minecraft: Java Edition çalıştıran açık kaynak bir başlatıcıdır. Oyun, Horizon Rust istemcisi üzerinde çalışır ve wgpu ile Metal üzerinden işlenir. Oyun kaynakları doğrudan cihazda hazırlanır; bilgisayara gerek yoktur.

![KTAN Launcher oyun görünümü](assets/readme/gameplay.webp)

## Özellikler

- iOS / iPadOS 15.0 ve üzeri, arm64, yatay
- Ekran yenileme hızına uyan Metal işleme (60 / 120 Hz)
- Microsoft resmî, üçüncü taraf Yggdrasil ve çevrimdışı hesaplar
- Sürüm, mod, gölgelendirici ve kaynak paketi yönetimi; dahili mod topluluğu ve indirme merkezi
- Düzenlenebilir dokunmatik düzenler: tuş konumu, boyutu, saydamlığı, makrolar ve dört sahne (oyun içi, envanter, duraklatma menüsü, sohbet)
- Tuş takımı veya dokunmatik alan, nişangâh veya dokunma modu, joystick ölü bölgesi ve güvenli alan, basılı tutma kontrolleri ve TouchController dokunmatik modu
- Envanter ve duraklatma ekranları için sağ üst köşede tek kapatma düğmesi
- Harici klavye ve fare desteği, özel menü imleçleri, jiroskopla bakış ve hassasiyet ayarları
- Cihazda kaynak indirme ve doğrulama; varsayılan olarak BMCLAPI, hata durumunda resmî kaynağa otomatik geçiş
- Yerel ağ ve sunucu çok kişilik oyunu, ayrıca doğrudan çok kişilik oyun
- Yes Steve Model (YSM) Lab: açık model klasörlerini içe aktarma, dokulu modelleri önizleme, animasyonları bağlama ve varlık başına görünüm seçme
- Bedrock `poly_mesh` desteği ve oyun içi varlık başına model seçici
- Koyu, açık ve sistem temaları
- Tamamen Türkçe ve İngilizce arayüz

## Kurulum

IPA dosyasını [Sürümler](https://github.com/ktanlabs/KTAN-Launcher/releases) sayfasından indirin.

Sürüm paketleri imzasızdır. Kurmadan önce IPA'yı kendi Apple geliştirici sertifikanızla veya bir yükleme aracıyla imzalayın. Paket yalnızca KTAN Launcher kodunu içerir. Uygulama ilk açılışta Mojang'ın resmî sürüm listesini okur ve oyun dosyalarını doğrular. Dosyalar varsayılan olarak BMCLAPI'den indirilir; hata olursa resmî kaynağa geçilir. Aynı ayar sayfasından resmî kaynağı da seçebilirsiniz. Kaynaklar hazırlanırken uygulamayı ön planda tutun.

Çevrimiçi giriş ve çok kişilik oyun için Minecraft: Java Edition sahipliği olan geçerli bir Microsoft hesabı gerekir.

## Nasıl çalışır

KTAN Launcher oyun motoru olarak Horizon'ı kullanır. Başlatıcı arayüzü, iOS platform entegrasyonunu, girişi ve kaynak hazırlamayı yönetir. Horizon, Java Edition istemci mantığını, dünyayı ve işlemeyi sağlar. KTAN Launcher belirli bir üst kaynak sürümünü sabitler, onu arm64 statik kütüphanesi olarak derler ve C ABI üzerinden UIKit yaşam döngüsüne bağlar.

Oyun dosyaları doğrudan cihaz tarafından indirilir. Ne depo ne de sürüm paketleri Mojang'a ait özel oyun içeriklerini barındırır.

## Cihazda Rust kaynak dışa aktarma ve birleştirme zinciri

KTAN Launcher, yazarlar tarafından taşınıp birleştirilen bir Rust kaynak dışa aktarma ve cihaz içi birleştirme zinciri içerir. Bu zincir, iPhone'un Horizon için gereken veri tablolarını oyuncunun kendi `client.jar` dosyasından üretmesini sağlar; önceden üretilmiş `ship.hzr3` dosyasına veya bilgisayarda kaynak aracı çalıştırmaya gerek kalmaz.

Kaynak hazırlama adımları:

1. Mojang'ın resmî sürüm listesinden geçerli sürümün `client.jar` ve kaynak dizinini al
2. `hzr-export` cihazda JAR bayt kodunu ve Minecraft veri dosyalarını okur
3. 38 veri tablosu grubu üretir (bloklar, eşyalar, komutlar, çarpışma, yaratıklar, işleme, yapılar, yaratıcı mod ve daha fazlası)
4. `hzr-device` tabloları yerel kaynak dizininde birleştirir
5. `horizon-resources.json` ve hazırlama işaretini yazar
6. Tüm özgün dosyalar ve üretilen veriler cihazda kalır

## Kaynaktan derleme

macOS, Xcode ve Rust araç zinciri gerekir. Ayrıntılı adımlar [docs/project-notes.md](docs/project-notes.md) dosyasındadır.

```bash
rustup target add aarch64-apple-ios wasm32-unknown-unknown
HORIZON_DIR="$PWD/.local/horizon" bash scripts/prepare-horizon.sh
HORIZON_DIR="$PWD/.local/horizon" PROFILE=release bash scripts/build-launcher.sh
```

Çıktılar `dist/` klasörüne yazılır. Derleme betiği ayrıca commit numarası ve çalışma alanı durumunu içeren bir manifest oluşturur. Depodaki iOS iş akışı (`.github/workflows/ios-build.yml`), `main` dalına gönderilen her değişiklikte IPA'yı derler ve doğrular.

`ios/build.sh` için isteğe bağlı imzalama ortam değişkenleri:

- `KTAN_SIGNING_PROFILE`: `com.ktan.launcher` için Apple sağlama profili yolu
- `KTAN_SIGNING_IDENTITY`: Bu profildeki imzalama sertifikasının SHA-1 parmak izi

Bu değişkenler yoksa derleme geçici (ad-hoc) imza kullanır; böylece IPA Sideloadly veya AltStore ile yeniden imzalanabilir.

## Notlar

KTAN Launcher, Mojang veya Microsoft ile bağlantılı değildir ve onlar tarafından onaylanmamıştır. Depo oyun JAR'ları, kaynak dizinleri, dokular, sesler veya diğer resmî içerikleri içermez ve oyun kaynağı aynası barındırmaz. Telif notları, kaynak dağıtım kuralları, derleme ayrıntıları ve TouchController bağlantı noktası için [docs/project-notes.md](docs/project-notes.md) dosyasına bakın.

Proje [LGPL-3.0](LICENSE) lisansıyla yayımlanır. Üçüncü taraf bileşenler kendi lisanslarını korur.

## Geliştiriciler

**ZRXMAXLNX & 可心** — NCLR'nin özgün yazarları  
**KTAN Launcher**, Türkçe ve İngilizce yerelleştirme, KTAN markalaması ve genişletilmiş dokunmatik sistem içeren bir çatallamadır (fork).

Horizon, Starling, winit, TouchController ve tüm katkıcılara teşekkürler.
