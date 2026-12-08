# AeroTrack TR — Doğrulama Notu

Bu dosya, aynı hataların tekrarlanmaması için repo içinde tutulur.
Teslimden önce her madde kanıtla kontrol edilir; kanıt yoksa iş bitmiş sayılmaz.

## Kullanıcının asıl amacı

Havalimanında uygulamayı açıp kalkış (ESB), varış (STR) ve günü
(Bugün / Yarın / takvim) seçmek, önüne gerçek uçuşların gelmesi ve
birini tek dokunuşla takip etmek. Olay bu kadar basit olmalı.

## Kabul kriterleri

1. Uygulama ESB → STR ve Bugün seçili açılır; uçuşlar kendiliğinden yüklenir.
2. Kalkış/varış değiştirme ve rota ters çevirme sonuçları yeniler.
3. Bugün / Yarın / takvimden gün seçimi sonuçları yeniler.
4. Listelenen her uçuş gerçek kaynaktan gelir; olmayan uçuş elle
   yazılarak kaydedilemez (uygulamada elle uçuş ekleme yoktur).
5. Uçuşa dokununca detay açılır: saatler (yerel), kapı/terminal,
   durum, rota yayı + havalimanı işaretleri olan harita.
6. "Takip et" uçuşu kaydeder, hatırlatma planlar, Live Activity başlatır.
7. Yükleniyor, boş ve hata durumları tasarlanmıştır; hata durumunda
   "Tekrar dene" vardır, ham hata kodu tek başına gösterilmez.
8. Canlı uçak konumu yalnızca gerçek ADS-B verisiyle gösterilir;
   veri yoksa sahte konum çizilmez.
9. GitHub Actions derlemesi başarılıdır ve IPA artifact'ı üretilir.

## Özellik haritası

- `AeroTrack/Views.swift`
  - `SearchHomeView`: rota + gün seçimi, sonuç listesi, durum ekranları
  - `FlightDetailView`: detay, takip et/bırak, Live Activity, canlı konum
  - `RouteMapView`: büyük daire rota yayı, havalimanı pinleri,
    canlı uçak simgesi, mesafe/süre çipleri
  - `TrackedView`, `AirportPickerView`, `SettingsView`
- `AeroTrack/Services.swift`
  - `FlightSearchService`: Flightradar24 havalimanı programı
    (`api.flightradar24.com/common/v1/airport.json`, anahtarsız);
    ~36 saatlik pencere seçilen gün başına çapalanır, sayfalar gezilir,
    varış + yerel kalkış günü süzülür
  - `ADSBService`: adsb.lol → airplanes.live (anahtarsız)
  - `AirlineCodes`: IATA uçuş no → ICAO callsign (örn. VF → TKJ)
- `AeroTrack/FlightStore.swift`: takip edilenler (UserDefaults),
  aynı uçuş iki kez eklenmez
- `AeroTrack/Notifications.swift`: yerel hatırlatma + Live Activity
- `AeroTrackWidgets/`: widget + Live Activity/Dynamic Island
  (App Group yok; widget yapılandırılabilir, Live Activity otomatik)

## Veri kaynakları (hepsi ücretsiz, anahtarsız)

- Uçuş programı: Flightradar24 havalimanı panosu endpoint'i.
  Not: bazı veri merkezi IP'lerinden 403 dönebilir; telefonda normal
  ağda çalışması beklenir. Uygulama iki farklı istemci kimliğiyle dener,
  yine olmazsa hata ekranı + tekrar dene gösterir.
- Canlı konum: adsb.lol, airplanes.live (topluluk ADS-B).
- Hava durumu: Open-Meteo.
- Rota doğrulama referansı: adsbdb.com `callsign/TKJ533` → ESB → STR
  (anahtarsız; geliştirme sırasında doğrulandı).
- Havalimanları: gömülü `airports.json` (airportsdata açık verisi).

## Nasıl doğrulanır

1. Kaynak denetimi: `grep -rn "FlightFormView\|AviationStack" AeroTrack/`
   boş olmalı (elle uçuş ekleme ve anahtarlı servis yok).
2. Gerçek veri: adsbdb callsign sorgusu ve Flightradar24 program
   endpoint'i canlı cevap vermeli (tarayıcı/ağ izin verirse).
3. Derleme: `main` dalına push → GitHub Actions
   "iOS Unsigned IPA (Sideloadly)" çalışması yeşil olmalı,
   `AeroTrack-unsigned-ipa` artifact'ı üretilmeli.
4. Cihazda akış: ESB → STR Bugün listesi, Yarın, takvimden ileri gün,
   rota ters çevirme, uçuş detayı + harita, Takip et,
   Dynamic Island/kilit ekranı, Takip sekmesi.
5. Negatif test: uçuş olmayan rota/gün seç → dürüst boş durum;
   uçak yerdeyken canlı konum yenile → sahte konum yok.

## Bilinen sınırlar

- Flightradar24 programı resmi olmayan endpoint'tir; engellenirse
  uygulama hata ekranı gösterir, sahte uçuş üretmez.
- Kapı/terminal/bagaj her uçuşta bulunmayabilir; boşsa "—" gösterilir.
- Widget App Group olmadan otomatik senkronize olmaz.
- Ücretsiz Apple ID: 7 gün imza, aynı anda en fazla 3 sideload uygulama.
