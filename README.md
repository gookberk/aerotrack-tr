# AeroTrack TR

Kendi kullanımın için, Mac olmadan ve para vermeden kurulabilen özgün bir native iOS uçuş takip uygulaması.
Flighty'den ilhamla benzer ihtiyaçlara cevap verir; adı, logosu, varlıkları ve kodu özgündür, Flighty ile bağlantısı yoktur.

Varsayılan rota: **ESB (Ankara Esenboğa) → STR (Stuttgart)**. Uçuş eklerken bu rota hazır gelir, tek dokunuşla ters çevrilebilir.
Havalimanı seçicide arama yapılabilen, gömülü ve çevrimdışı çalışan kapsamlı liste vardır.

## Özellikler

- SwiftUI, iOS 17+, koyu modern tasarım, Türkçe arayüz, erişilebilirlik etiketleri
- Uçuş ekleme/düzenleme: uçuş no, ADS-B callsign, tarih/saatler, kalkış/varış, terminal/kapı, varış terminal/kapı, bagaj bandı, koltuk, PNR notu, gelen uçak, gecikme, uçak tipi/tescil, favori, not
- Uçuş listesi, arama ve arama geçmişi, favoriler, geçmiş uçuşlar
- Detay ekranı: geri sayım, ilerleme, MapKit harita ve rota çizgisi, mesafe
- Canlı uçak konumu: ücretsiz ADS-B kaynakları **adsb.lol** ve **airplanes.live** (callsign sorgusu); hız, irtifa, heading, tescil, tip. OpenSky için ICAO24 sorgu fonksiyonu da kodda vardır.
- Kapı/terminal/gecikme: elle girilebilir; istersen Ayarlar'a kendi **ücretsiz AviationStack API anahtarını** girersin, uygulama bilgi almayı dener. Anahtar yoksa uygulama yine çalışır.
- Gelen uçak alanı ve şeffaf, basit gecikme tahmini (kayıtlı gecikme + 45 dk dönüş tamponu)
- Aktarma uyarısı: aynı havalimanından devam eden uçuş varsa süre ve dar aktarma uyarısı
- Havalimanı hava durumu: **Open-Meteo** (ücretsiz, anahtarsız)
- Yerel bildirimler: kalkıştan 3 saat ve 45 dakika önce (push sunucusu yok)
- Uçuş paylaşma metni (ShareLink)
- Takvimden uçuş adayı bulma: izin akışı ile, otomatik ekleme yok; adayları sen onaylarsın
- Özet/istatistik: toplam uçuş, havalimanı sayısı, toplam mesafe, gecikmeli/favori uçuş
- Birim dönüşümleri: metrik / imperial
- **Live Activities + Dynamic Island**: compact, minimal, expanded ve kilit ekranı sunumları
- **Ana ekran widget'ı** (küçük/orta) ve **kilit ekranı widget'ları** (circular, rectangular, inline)

## App Group ve widget sınırı (dürüst not)

Ücretsiz Apple ID ile imzalama kısıtları nedeniyle uygulama **App Group kullanmaz**.
Live Activity verisi ActivityKit attributes/content state ile taşındığı için otomatik çalışır.

Ana ekran widget'ı ise ana uygulamanın verisini App Group olmadan otomatik okuyamaz.
Bu yüzden widget **yapılandırılabilir** tasarlandı: widget'ı ana ekrana ekledikten sonra
basılı tutup "Widget'ı Düzenle" ile uçuş no, ESB/STR gibi rota, kapı, terminal, durum ve
kalkış saatini kendin girersin. Widget bu bilgileri gösterir; uygulama içi uçuşlarla
otomatik senkronize olmaz. Bu, ücretsiz imzalamanın güvenli yoludur.

## Veri kaynakları ve sınırları

Hiçbir ücretli API/servis zorunlu değildir.

- **adsb.lol / airplanes.live**: topluluk ADS-B ağları, anahtar gerekmez. Kapsama ve tazelik garanti edilmez; uçak yerdeyken veya kapsama dışındayken konum görünmeyebilir. Uygulama veri yoksa sahte konum göstermez, boş durum yazar.
- **Open-Meteo**: ücretsiz hava durumu, anahtar gerekmez.
- **AviationStack (isteğe bağlı)**: kendi ücretsiz anahtarınla kapı/terminal/gecikme denenir. Ücretsiz kota sınırlıdır, kapı bilgisi her uçuşta bulunmayabilir; bilgi gelmezse alan boş kalır, sahte veri üretilmez.
- **Havalimanı listesi**: `AeroTrack/airports.json`, açık veri kümesi **airportsdata** (PyPI) kullanılarak üretildi; IATA kodu, şehir, ülke, koordinat ve IANA saat dilimi içerir, gömülü ve çevrimdışı çalışır. Kaynak: https://pypi.org/project/airportsdata/ — veri kümesinin kökeni mwgg/Airports ve OurAirports açık verisidir. Liste zamanla eskileyebilir.

## Proje yapısı

```
ucus-takip-ios/
├── project.yml                  # XcodeGen proje tanımı
├── AeroTrack/
│   ├── AeroTrackApp.swift
│   ├── Models.swift             # FlightRecord, AirportCatalog
│   ├── FlightStore.swift        # yerel saklama (UserDefaults)
│   ├── Services.swift           # ADS-B + AviationStack
│   ├── Extras.swift             # Open-Meteo, takvim, birimler, paylaşım
│   ├── Notifications.swift      # yerel bildirim + Live Activity yöneticisi
│   ├── Views.swift              # liste, detay, form, seçici, özet, ayarlar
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
6. Uygulamayı aç, uçuşunu ekle (ESB → STR hazır gelir), detaydan **Live Activity başlat**'a bas.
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
- Uçuş verilerin telefonda yerel saklanır; AviationStack anahtarın da cihazda tutulur, kimseye gönderilmez.

- Derleme GitHub Actions ile imzasız IPA olarak üretilir.
