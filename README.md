# AeroTrack TR

Kendi kullanımın için, Mac olmadan ve para vermeden kurulabilen özgün bir native iOS uçuş takip uygulaması.
Flighty'den ilhamla benzer ihtiyaçlara cevap verir; adı, logosu, varlıkları ve kodu özgündür, Flighty ile bağlantısı yoktur.

## Nasıl kullanılır?

1. Uygulamayı aç: kalkış **ESB**, varış **STR**, gün **Bugün** seçili gelir.
2. İstersen havalimanlarına dokunup değiştir, ortadaki düğmeyle rotayı ters çevir.
3. **Bugün / Yarın** seç ya da takvim simgesinden istediğin günü seç.
4. O rota ve günün gerçek uçuşları listelenir; birine dokun.
5. Detayda **Takip et**'e bas: uçuş kaydedilir, hatırlatma planlanır,
   Live Activity / Dynamic Island başlar.

Elle uçuş yazma yoktur; yalnızca gerçek kaynaktan gelen uçuşlar takip edilebilir.

## Özellikler

- SwiftUI, iOS 17+, koyu sakin tasarım, büyük tipografi, Türkçe arayüz
- Rota + gün uçuş arama: Flightradar24 havalimanı programı (ücretsiz, anahtarsız)
- Uçuş kartları: saatler (yerel), havayolu, süre, durum, kapı/terminal, gecikme
- Detay: geri sayım, tahmini saatler, bagaj, uçak tipi/tescil
- Harita: büyük daire rota yayı, havalimanı pinleri, mesafe/süre çipleri,
  canlı uçak varsa yönüne dönük uçak simgesi
- Canlı uçak konumu: adsb.lol / airplanes.live (ücretsiz ADS-B, anahtarsız)
- Havalimanı hava durumu: Open-Meteo (ücretsiz, anahtarsız)
- Yerel bildirimler: kalkıştan 3 saat ve 45 dakika önce
- **Live Activities + Dynamic Island**, ana ekran ve kilit ekranı widget'ları
- Gömülü, çevrimdışı aranabilir havalimanı listesi

Doğrulama kriterleri ve özellik haritası: [VERIFICATION.md](VERIFICATION.md)

## App Group ve widget sınırı (dürüst not)

Ücretsiz Apple ID ile imzalama kısıtları nedeniyle uygulama **App Group kullanmaz**.
Live Activity verisi ActivityKit attributes/content state ile taşındığı için otomatik çalışır.

Ana ekran widget'ı ise ana uygulamanın verisini App Group olmadan otomatik okuyamaz.
Bu yüzden widget **yapılandırılabilir** tasarlandı: widget'ı ana ekrana ekledikten sonra
basılı tutup "Widget'ı Düzenle" ile uçuş no, ESB/STR gibi rota, kapı, terminal, durum ve
kalkış saatini kendin girersin. Widget bu bilgileri gösterir; uygulama içi uçuşlarla
otomatik senkronize olmaz. Bu, ücretsiz imzalamanın güvenli yoludur.

## Proje yapısı

```
ucus-takip-ios/
├── project.yml                  # XcodeGen proje tanımı
├── AeroTrack/
│   ├── AeroTrackApp.swift
│   ├── Models.swift             # FlightRecord, AirportCatalog
│   ├── FlightStore.swift        # yerel saklama (UserDefaults)
│   ├── Services.swift           # uçuş arama + ADS-B
│   ├── Extras.swift             # Open-Meteo, birimler, paylaşım
│   ├── Notifications.swift      # yerel bildirim + Live Activity yöneticisi
│   ├── Views.swift              # arama, detay, harita, takip, seçici, ayarlar
│   ├── airports.json            # gömülü havalimanı listesi
│   ├── Info.plist               # NSSupportsLiveActivities dahil
│   └── Assets.xcassets/         # ikon + accent color
├── AeroTrackWidgets/
│   ├── AeroTrackWidgets.swift   # Home/Lock Screen widget + Live Activity
│   └── Info.plist
├── Shared/
│   └── FlightActivityAttributes.swift
└── .github/workflows/
    └── ios-unsigned-ipa.yml     # macOS runner'da imzasız IPA
```

## IPA üretme (GitHub Actions)

Bu proje Linux ortamında yazıldı; **iOS SDK ile burada derlenmedi ve derlendiği iddia edilmez.**
Derleme, bulut macOS makinesinde yapılır:

1. Bu klasörü bir GitHub reposuna yükle (public repo macOS dakikaları açısından avantajlıdır).
2. GitHub'da **Actions** sekmesine git, **iOS Unsigned IPA (Sideloadly)** workflow'unu çalıştır
   (veya `main` dalına push et).
3. Workflow XcodeGen kurar, projeyi üretir, `CODE_SIGNING_ALLOWED=NO` ile imzasız derler,
   `.app` dosyasını `Payload/` içine koyup **AeroTrack-unsigned.ipa** artifact'ı yükler.
4. Artifact'ı indirip zip'i aç, içindeki `.ipa` dosyasını Surface'a al.

Derleme hatası çıkarsa Actions logundaki ilk Swift hatasını gönder; düzeltip yeniden çalıştırırız.

## Sideloadly ile Surface'tan kurulum

1. Surface'ta Sideloadly'yi aç, iPhone'u USB ile bağla (ilk kurulumda "Bu bilgisayara güven" de).
2. `AeroTrack-unsigned.ipa` dosyasını Sideloadly penceresine sürükle.
3. Apple ID'ni girip **Start**'a bas; iki faktör kodu istenirse iPhone'dan onayla.
   - **Önemli:** App extension'ları kaldırma seçeneğini işaretleme. Widget ve Live Activity extension'ı olmadan çalışmaz.
4. iPhone'da **Ayarlar > Genel > VPN ve Cihaz Yönetimi** bölümünden Apple ID profiline güven.
5. Gerekirse **Ayarlar > Gizlilik ve Güvenlik > Geliştirici Modu**'nu açıp telefonu yeniden başlat.
6. Uygulamayı aç, ESB → STR uçuşlarından birini seçip **Takip et**'e bas.
7. Ana ekran widget'ı için boş alana basılı tut > **+** > AeroTrack > boyutu seç; sonra widget'a basılı tutup bilgileri düzenle.

### 7 gün yenileme

Ücretsiz Apple ID ile imzalanan uygulama **7 gün** geçerlidir. Süre dolmadan Surface'ta
Sideloadly ile yenile (otomatik yenileme açıksa Surface açık ve aynı ağda olmalı).
Aynı anda en fazla 3 sideload uygulaması sınırı ve haftalık App ID sınırları Apple'ın
ücretsiz hesap kurallarıdır; widget extension'ı da App ID kullanır.

## Notlar

- Push bildirimi sunucusu yoktur; kapı değişimi gibi anlık olaylar uygulama açılıp
  yenilendiğinde görülür. Yerel hatırlatmalar telefonda planlanır.
- Live Activity en fazla yaklaşık 8 saat aktif kalır (Apple sınırı); uzun beklemelerde yeniden başlatman gerekebilir.
- Uçuş verilerin telefonda yerel saklanır.

- Derleme GitHub Actions ile imzasız IPA olarak üretilir.
