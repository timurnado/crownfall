# Towerward'ı iPhone'a TestFlight ile yükleme

Derleme Codemagic'in Mac makinesinde olur; senin bilgisayarında Mac gerekmez. İş akışı: `codemagic.yaml` → `ios-testflight`.

## Bir kez yapılacaklar

1. **Bundle ID:** developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → **+** → App IDs → App → Description: `Towerward`, Bundle ID (Explicit): `com.timurnado.towerward` → Register.
2. **Uygulama kaydı:** appstoreconnect.apple.com → Apps → **+** → New App → Platform iOS, Name `Towerward`, dil Türkçe veya İngilizce, Bundle ID: `com.timurnado.towerward`, SKU: `towerward` → Create.
3. **Team ID:** developer.apple.com → Account → Membership details → **Team ID** (10 karakter). Bunu bir yere not et.
4. **Codemagic'e depo:** codemagic.io → Apps → Add application → GitHub → `timurnado/crownfall` → proje türü: **Other** (codemagic.yaml kullanılır).
5. **Team ID:** `codemagic.yaml` içinde `APPLE_TEAM_ID` olarak yazılı (`XU7S46R64P`); Codemagic'te ayrıca değişken gerekmez.
6. **App Store Connect bağlantısı:** Kalan için kurulan `Kalan App Store Connect` entegrasyonu takımda varsa yeniden kullanılır. Adı farklıysa `codemagic.yaml` içindeki `app_store_connect:` satırını o adla değiştir.
7. **İmza profili:** developer.apple.com → Profiles → **+** → Distribution: **App Store Connect** → App ID: `com.timurnado.towerward` → Kalan'da kullanılan **Apple Distribution** sertifikasını seç → ad: `Towerward App Store` → Generate.
8. **Profili Codemagic'e al:** Codemagic → Team settings → Code signing identities → **iOS provisioning profiles** → **Fetch profiles** → `Towerward App Store`'u seç → referans adını değiştirmeden kaydet. Aynı sayfadaki **iOS certificates** sekmesinde Kalan'ın dağıtım sertifikası zaten görünüyor olmalı.

## Her derlemede

1. Codemagic → Towerward → **Start new build** → workflow: `iOS → TestFlight` → branch `main`.
2. Yaklaşık 15–25 dakika sürer. Sırasıyla: Godot ve iOS şablonları kurulur, testler çalışır, Xcode projesi üretilir, imzalanır, `.ipa` App Store Connect'e yüklenir.
3. Apple işlemeyi bitirince (5–30 dakika) App Store Connect → Towerward → **TestFlight** → Internal Testing → kendini test kullanıcısı olarak ekle.
4. iPhone'a **TestFlight** uygulamasını kur, davetle Towerward'ı yükle.

## Bilinmesi gerekenler

- Xcode projesine kadar olan kısım Linux'ta Godot 4.7.2 ve iOS şablonuyla denendi (2026-11-17): proje, simgeler ve Info.plist doğru üretiliyor. İmzalama ve IPA derlemesi yalnızca Mac'te (Codemagic) yapılabilir.
- Codemagic tam testleri çalıştırmaz (orada yaklaşık 17 dakika sürüyordu); her betiğin derlendiğini kontrol eder. Tam testler geliştirme makinelerinde çalışır.
- Uygulama simgesi `icon.png` (1024 px, saydamlıksız); Godot bütün boyutları ondan üretir. Godot 4.7 iOS dışa aktarımı simgesiz çalışmıyor.
- Derleme numarası Codemagic'in kendi sayacından (`PROJECT_BUILD_NUMBER`) alınır, her derlemede artar.
- Yalnızca iPhone hedeflenir (iPad yok), en düşük iOS 16.
- Şifreleme beyanını (`ITSAppUsesNonExemptEncryption = false`) Godot kendisi ekler; TestFlight her derlemede bu soruyu sormaz.
