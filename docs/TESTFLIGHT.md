# Towerward'ı iPhone'a TestFlight ile yükleme

Derleme Codemagic'in Mac makinesinde olur; senin bilgisayarında Mac gerekmez. İş akışı: `codemagic.yaml` → `ios-testflight`.

## Bir kez yapılacaklar

1. **Bundle ID:** developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → **+** → App IDs → App → Description: `Towerward`, Bundle ID (Explicit): `com.timurnado.towerward` → Register.
2. **Uygulama kaydı:** appstoreconnect.apple.com → Apps → **+** → New App → Platform iOS, Name `Towerward`, dil Türkçe veya İngilizce, Bundle ID: `com.timurnado.towerward`, SKU: `towerward` → Create.
3. **Team ID:** developer.apple.com → Account → Membership details → **Team ID** (10 karakter). Bunu bir yere not et.
4. **Codemagic'e depo:** codemagic.io → Apps → Add application → GitHub → `timurnado/crownfall` → proje türü: **Other** (codemagic.yaml kullanılır).
5. **Değişken grubu:** Codemagic → uygulama → Environment variables → grup adı `towerward`, değişken `APPLE_TEAM_ID` = 3. adımdaki Team ID. Gizli olması gerekmez.
6. **App Store Connect bağlantısı:** Kalan için kurulan `Kalan App Store Connect` entegrasyonu takımda varsa yeniden kullanılır. Adı farklıysa `codemagic.yaml` içindeki `app_store_connect:` satırını o adla değiştir.
7. **İmza:** Codemagic → Team settings → Code signing identities → iOS certificates: Kalan'da kullanılan dağıtım sertifikası zaten varsa yeter; profil, `ios_signing` ile otomatik alınır.

## Her derlemede

1. Codemagic → Towerward → **Start new build** → workflow: `iOS → TestFlight` → branch `main`.
2. Yaklaşık 15–25 dakika sürer. Sırasıyla: Godot ve iOS şablonları kurulur, testler çalışır, Xcode projesi üretilir, imzalanır, `.ipa` App Store Connect'e yüklenir.
3. Apple işlemeyi bitirince (5–30 dakika) App Store Connect → Towerward → **TestFlight** → Internal Testing → kendini test kullanıcısı olarak ekle.
4. iPhone'a **TestFlight** uygulamasını kur, davetle Towerward'ı yükle.

## Bilinmesi gerekenler

- İlk derleme hiç denenmedi: bu dosyalar Linux'ta hazırlandı; iOS dışa aktarım ayarı Godot tarafından geçerli bulundu ama iOS şablonu ve Mac olmadığı için tam dışa aktarma burada yapılamadı. İlk derlemede hata çıkarsa Codemagic günlüğünü (log) bana gönder.
- Uygulama simgesi henüz yok, Godot'nun varsayılan simgesi kullanılır. TestFlight için sorun değil; mağazaya çıkmadan önce simge gerekir.
- Derleme numarası Codemagic'in kendi sayacından (`PROJECT_BUILD_NUMBER`) alınır, her derlemede artar.
- Yalnızca iPhone hedeflenir (iPad yok), en düşük iOS 16.
