# Syshot

**Birden çok monitörü olanlar için ⌘⇧3.**

Birden çok ekranlı bir Mac'te ⌘⇧3 *her* ekranın resmini ayrı ayrı çeker.
Syshot yalnızca farenin bulunduğu ekranı çeker.

[English](README.md) · [Web sitesi](https://syshot.2d1ksoft.com)

## Özellikler

- **Tek ekran, tek dosya.** ⌘⇧3'e basınca yalnız farenin olduğu ekran çekilir.
- **Alıştığınız önizleme.** Çekilen ekranın sağ altında küçük bir önizleme çıkar:
  - dokunmazsanız resim birkaç saniye sonra kaydedilir,
  - tıklarsanız kaydedilir ve açılır,
  - bir uygulamaya ya da klasöre sürükleyip bırakırsanız resim yalnız oraya gider, *kaydedilmez*,
  - kaydırırsanız hemen kaydedilir.
- **macOS'un kaydettiği yere kaydeder.** Resimler ekran resmi klasörünüze gider (değiştirmediyseniz Masaüstü).
- **Ayak altında durmaz.** Menü çubuğunda bir ikon; Dock'ta görünmez, girişte kendiliğinden başlar.
- **Monitörün parlaklığı ve sesi klavyeden** (isteğe bağlı, Apple silicon). Menüden
  **Control Monitors with Keyboard**'u açınca klavyenin parlaklık ve ses tuşları harici
  monitörün kendi parlaklığını ve hoparlör sesini değiştirir; monitörün tuşlarına basmışsınız gibi.

## Kurulum

1. [Syshot.dmg](https://github.com/demirsedatdemir/syshot/releases/latest/download/Syshot.dmg) dosyasını indirin.
2. Açın ve **Syshot**'u **Applications** klasörüne sürükleyin.
3. Syshot'u Uygulamalar'dan açın.
4. macOS sorduğunda **Ekran Kaydı** iznini verin
   (Sistem Ayarları → Gizlilik ve Güvenlik → Ekran ve Sistem Sesi Kaydı), sonra Syshot'u yeniden açın.

macOS 13 veya üstü gerekir. Apple silicon ve Intel'de çalışır (monitör parlaklığı ve
ses denetimi için Apple silicon gerekir).

Sürümler Developer ID ile imzalanır ve Apple tarafından onaylanır (notarize), bu yüzden
güvenlik uyarısı olmadan açılır.

## Kullanım

| İşlem | Nasıl |
| --- | --- |
| Farenin olduğu ekranı çek | ⌘⇧3 ya da menüden **Capture This Screen** |
| Betikten çek | `open syshot://capture` |
| Monitörün parlaklığını değiştir | Fare o monitördeyken parlaklık tuşları |
| Monitörün sesini değiştir | Ses o monitörden çıkarken ses ve sessiz tuşları |
| Daha ince adımlar | Bu tuşlarla birlikte ⌥⇧ basılı tutun |
| Girişte başlat | Menüden **Launch at Login** (varsayılan olarak açık) |
| Çık | Menüden **Quit Syshot** |

## Nasıl çalışır

- Ekran farenin konumuna göre seçilir ve sistemin `screencapture` aracıyla çekilir.
- macOS'un kendi ⌘⇧3 kısayolu da çalışacağı için Syshot açıkken onu kapatır,
  kapanırken ayarınıza geri döndürür. Bunun için belgelenmemiş bir sistem
  çağrısı (`CGSSetSymbolicHotKeyEnabled`) kullanılır; yalnız o oturum için
  geçerlidir, ayarlarınıza dokunmaz. ⌘⇧4 ve ⌘⇧5 etkilenmez.
- **Control Monitors with Keyboard** siz menüden açana kadar kapalıdır.
  Parlaklık ve ses, monitörün kendi tuşlarının kullandığı DDC/CI kanalından,
  yalnız Apple silicon'da bulunan belgelenmemiş IOKit işlevleriyle ayarlanır.
  Tuşları macOS'tan önce yakalamak için **Erişilebilirlik** izni gerekir;
  Syshot bu izni özelliği açtığınızda ister. Parlaklık tuşlarını ayırt etmek
  için tuş basışlarının yalnız tuş koduna bakar; yazdıklarınızı okumaz,
  saklamaz, günlüğe yazmaz.
  - Parlaklık tuşları farenin bulunduğu monitörü ayarlar. Dahili ekranda ve
    Apple'ın kendi monitörlerinde tuşları her zamanki gibi macOS işler.
  - Ses tuşları yalnız ses, macOS'un sesini ayarlayamadığı bir monitörden
    (DisplayPort ve HDMI ses) çıkarken devralınır. Başka bir çıkışta (dahili
    hoparlör, kulaklık, AirPods) her zamanki gibi çalışır.
  - Monitörler düşük seste bile yüksek çaldığı için ses adımları alt uçta
    küçüktür: 0, 1, 2, 4, 6, 10, … 100. ⌥⇧ ile orada birer birer gider.
  - Sessiz tuşu monitörün sesini 0 yapar, bir dahaki basışta eski düzeye döndürür.
  - Birçok adaptör ve hub'ın (özellikle HDMI çıkışlarının) ve DisplayLink'in
    arkasındaki monitörler DDC'ye yanıt vermez. Bunlarda parlaklık tuşları
    görüntüyü ekranın gamma tablosuyla karartır: arka ışık değişmez, ekran
    resimleri etkilenmez, düzey hatırlanır. Menü her monitörü ve Syshot'un
    onda neyi ayarlayabildiğini gösterir.
- Günlük: `~/Library/Logs/syshot.log`

## Kaynaktan derleme

```sh
make install   # bu Mac için derle, /Applications'a kur, başlat
make dmg       # build/Syshot-<sürüm>.dmg
```

Ayrıntılar için [İngilizce README](README.md#build-from-source).

## Lisans

[MIT](LICENSE). Ekran seçme kodu [Better Shot](https://github.com/KartikLabhshetwar/better-shot)'tan
uyarlanmıştır (BSD 3-Clause), bkz. [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
