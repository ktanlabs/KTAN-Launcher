<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/ktan-logo-mark.png">
    <img src="assets/ktan-logo.png" width="168" alt="KTAN Launcher logosu">
  </picture>
</p>

<h1 align="center">KTAN Launcher</h1>

<p align="center"><strong>iPhone ve iPad için Minecraft: Java Edition</strong><br>
Horizon Rust motoru ve Metal ile çalışan, dokunmatiğe öncelik veren iOS başlatıcısı.</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/releases">Sürümler</a> ·
  <a href="https://github.com/ktanlabs/KTAN-Launcher/issues">Sorunlar</a> ·
  <a href="docs/project-notes.md">Belgeler</a>
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/platform-iOS%20%7C%20iPadOS%2015%2B-0A84FF?style=flat-square">
  <img alt="Motor" src="https://img.shields.io/badge/motor-Horizon%20%2F%20Rust-2F6FED?style=flat-square">
  <img alt="Lisans" src="https://img.shields.io/badge/lisans-LGPL--3.0-4C8DFF?style=flat-square">
  <a href="https://github.com/ktanlabs/KTAN-Launcher/actions/workflows/ios-build.yml"><img alt="Derleme" src="https://github.com/ktanlabs/KTAN-Launcher/actions/workflows/ios-build.yml/badge.svg"></a>
</p>

![KTAN Launcher oyun görünümü](assets/readme/gameplay.webp)

KTAN Launcher, Minecraft: Java Edition'ı iPhone ve iPad üzerinde doğrudan çalıştırır; bilgisayar, yayın servisi veya ayrı bir Java çalışma ortamı gerekmez. Oyun kaynakları cihazın kendisinde indirilir, doğrulanır ve birleştirilir. Java Edition istemcisini, dünyayı ve işlemeyi Horizon sağlar; KTAN Launcher ise iOS kabuğunu, dokunmatik kontrolleri, menüleri, hesap ve içerik yönetimini ve Türkçe / İngilizce yerelleştirmeyi ekler.

## Öne çıkanlar

| | |
| --- | --- |
| **Akıcı Metal işleme** | Metal ve wgpu kullanan yerel arm64 derleme; ekran yenileme hızına uyar (60 veya 120 Hz). |
| **Dokunmatik için tasarlandı** | Düzenlenebilir tuş düzenleri, tuş takımı veya dokunmatik alan görünümü, nişangâh veya dokunma modu, makrolar, dört düzen sahnesi ve Bedrock tarzı basılı tutma etkileşimi. |
| **Sanal fare ve gerçek fare** | Taşınabilir L/R düğmeleri olan ekran imleci, özel imleçler, menülerde kaydırma çubuğu sürükleme; ayrıca harici klavye ve fare desteği. |
| **Hesaplar** | Microsoft resmî hesapları, üçüncü taraf Yggdrasil servisleri ve çevrimdışı profiller. |
| **Modlar ve içerik** | Sürüm, mod, gölgelendirici ve kaynak paketi yönetimi; dahili mod topluluğu ve indirme merkezi. |
| **Çok kişilik oyun** | Yerel ağ dünyaları, çevrimiçi sunucular ve altı haneli davet koduyla katılınan doğrudan P2P odaları. |
| **Cihazda kaynak hazırlama** | Resmî Mojang listesini okur, varsayılan olarak BMCLAPI'den indirir ve hata durumunda resmî kaynağa otomatik geçer. |
| **Modeller ve ekstralar** | Yes Steve Model (YSM) Lab ile model içe aktarma, önizleme ve animasyon bağlama; varlık başına model seçici; Bedrock `poly_mesh` desteği. |
| **Temalar ve dil** | Koyu, açık ve sistem görünümü; tamamen Türkçe ve İngilizce arayüz. |

## Kurulum

Sürüm paketleri imzasız IPA dosyalarıdır. Kurmadan önce IPA'yı kendi Apple geliştirici sertifikanızla veya Sideloadly, AltStore gibi bir yükleme aracıyla imzalayın.

1. En son IPA dosyasını [Sürümler](https://github.com/ktanlabs/KTAN-Launcher/releases) sayfasından indirin.
2. iOS / iPadOS 15.0 veya üzeri bir iPhone ya da iPad'e imzalayıp kurun.
3. KTAN Launcher'ı açın ve oyun kaynaklarını indirip doğrulamasına izin verin. Kaynaklar hazırlanırken uygulamayı ön planda tutun. Dosyalar varsayılan olarak BMCLAPI'den gelir; bir dosya eksikse, zaman aşımına uğrarsa veya doğrulamadan geçemezse otomatik olarak resmî kaynağa geçilir.
4. Çevrimiçi oyun ve çok kişilik oyun için Minecraft: Java Edition sahibi bir Microsoft hesabıyla giriş yapın. Çevrimdışı profiller hesap olmadan da çalışır.

Depo ve sürüm paketleri Mojang veya Microsoft'a ait özel oyun varlıklarını içermez. Her şey cihaz tarafından doğrudan resmî servislerden indirilir.

## Çok kişilik oyun

- **Yerel ağ dünyaları:** Tek oyunculu bir dünya açın ve yerel ağınızda paylaşın.
- **Çevrimiçi sunucular:** Masaüstü istemcisiyle aynı hesap ve sürüm akışıyla sunucu ekleyip katılın.
- **Doğrudan odalar:** Tek oyunculu bir dünyada duraklatma menüsünü açıp **Arkadaşlarla Oyna** seçeneğini seçin. Sunucu bir oda oluşturur ve altı haneli bir davet kodu paylaşır; onaylanan oyuncular eşler arası (P2P) bağlanır. İki tarafta da uyumlu oyun sürümü ve gerekli modlar bulunmalıdır. Sıkı NAT veya operatör ağları arkasında doğrudan bağlantı kurulamayabilir; ağ değiştirmek veya başka birinin oda kurmasını istemek genellikle çözüm olur. Yalnızca tanıdığınız oyuncuları onaylayın ve onaylanan oyuncuların ağ adresinizi görebileceğini unutmayın.

Ayrıntılar için [docs/direct-multiplayer.md](docs/direct-multiplayer.md) dosyasına bakın.

## Nasıl çalışır

KTAN Launcher belirli bir Horizon üst kaynak sürümünü sabitler, NCLR iOS ve dokunmatik yamalarını uygular ve Horizon'ı arm64 statik kütüphanesi olarak derler. İnce bir C ABI, motoru UIKit başlatıcı kabuğuna bağlar; Java Edition istemci mantığı, dünya benzetimi, ağ iletişimi ve işleme motor tarafından yapılır.

Oyun dosyaları doğrudan cihaz tarafından indirilir. Ne depo ne de CI çıktıları Mojang varlıkları, oyun JAR'ları, kaynak dizinleri, dokular veya sesler içerir.

### Cihazda Rust kaynak zinciri

KTAN Launcher, yazarlar tarafından taşınıp birleştirilen bir Rust dışa aktarma ve birleştirme zinciri içerir. Horizon için gereken veri tablolarını oyuncunun kendi `client.jar` dosyasından üretir; önceden üretilmiş `ship.hzr3` dosyasına veya bilgisayarda hazırlık aracına gerek kalmaz:

1. Mojang'ın resmî sürüm listesinden geçerli sürümün `client.jar` ve kaynak dizinini oku.
2. `hzr-export` cihazda JAR bayt kodunu ve Minecraft veri dosyalarını okur.
3. Bloklar, eşyalar, komutlar, çarpışma, yaratıklar, işleme, yapılar, yaratıcı mod ve daha fazlasını kapsayan 38 veri tablosu grubu üretir.
4. `hzr-device` tabloları yerel kaynak dizininde birleştirir.
5. `horizon-resources.json` ve hazırlama işaretini yazar. Tüm kaynak dosyalar ve üretilen veriler cihazda kalır.

## Kaynaktan derleme

macOS, Xcode ve Rust araç zinciri gerekir. Ayrıntılı derleme, imzalama ve telif notları [docs/project-notes.md](docs/project-notes.md) dosyasındadır.

```bash
rustup target add aarch64-apple-ios wasm32-unknown-unknown
HORIZON_DIR="$PWD/.local/horizon" bash scripts/prepare-horizon.sh
HORIZON_DIR="$PWD/.local/horizon" PROFILE=release bash scripts/build-launcher.sh
```

Çıktılar `dist/` klasörüne yazılır; yanında commit numarası, kaynak özetleri ve çalışma alanı durumunu içeren bir manifest oluşturulur. Depodaki [`.github/workflows/ios-build.yml`](.github/workflows/ios-build.yml) iş akışı `main` dalına yapılan her gönderimde IPA'yı derler ve doğrular; derleme başarılı olunca bir GitHub sürümü yayınlar.

`ios/build.sh` için isteğe bağlı imzalama değişkenleri:

- `KTAN_SIGNING_PROFILE`: `com.ktan.launcher` için Apple sağlama profili yolu
- `KTAN_SIGNING_IDENTITY`: Bu profildeki imzalama sertifikasının SHA-1 parmak izi

Bu değişkenler yoksa derleme geçici (ad-hoc) imza kullanır; böylece IPA bir yükleme aracıyla yeniden imzalanabilir.

### Proje düzeni

| Yol | İçerik |
| --- | --- |
| `ios/` | UIKit başlatıcı kabuğu, SwiftUI sayfaları, giriş yönetimi ve uygulama simgeleri |
| `port/` | iOS Horizon sandığı, `hzr-p2p`, `hzr-export` ve cihaz tarafı Rust sandıkları ile winit çatalı |
| `patches/` | `scripts/prepare-horizon.sh` tarafından uygulanan sabit NCLR motor yamaları |
| `scripts/` | Hazırlama, derleme, doğrulama ve paketleme betikleri |
| `assets/` | Başlatıcı görselleri, dokunmatik sprite'ları, imleç görselleri ve README medyası |
| `docs/` | Mühendislik notları, çok kişilik oyun ayrıntıları ve taşıma belgeleri |

## Notlar ve lisans

KTAN Launcher, Mojang Studios veya Microsoft ile bağlantılı değildir ve onlar tarafından onaylanmamıştır. Minecraft, Mojang ve Xbox ilgili sahiplerinin ticari markalarıdır. Telif notları, kaynak dağıtım kuralları, derleme ayrıntıları ve TouchController bağlantı noktası için [docs/project-notes.md](docs/project-notes.md) dosyasına bakın.

Proje [LGPL-3.0](LICENSE) lisansıyla yayımlanır. Üçüncü taraf bileşenler kendi lisanslarını ve telif bildirimlerini korur.

## Katkıda bulunanlar

**ZRXMAXLNX & 可心** — NCLR'nin özgün yazarları. KTAN Launcher; Türkçe ve İngilizce yerelleştirme, KTAN markalaması ve genişletilmiş dokunmatik sistem ekleyen bir çatallamadır.

Horizon, Starling, winit, TouchController ve tüm katkıcılara teşekkürler.
