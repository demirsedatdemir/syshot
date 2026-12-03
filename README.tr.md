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
- Türkçe ve İngilizce.

## Kurulum

1. [Syshot.dmg](https://github.com/demirsedatdemir/syshot/releases/latest/download/Syshot.dmg) dosyasını indirin.
2. Açın ve **Syshot**'u **Applications** klasörüne sürükleyin.
3. Syshot'u Uygulamalar'dan açın.
4. macOS sorduğunda **Ekran Kaydı** iznini verin
   (Sistem Ayarları → Gizlilik ve Güvenlik → Ekran ve Sistem Sesi Kaydı), sonra Syshot'u yeniden açın.

macOS 13 veya üstü gerekir. Apple silicon ve Intel'de çalışır.

### "Syshot açılamıyor"

Sürümler henüz Apple tarafından onaylanmadığı (notarize edilmediği) için macOS ilk açılışı engeller.
**Sistem Ayarları → Gizlilik ve Güvenlik**'te **Yine de Aç**'a tıklayın ya da şunu çalıştırın:

```sh
xattr -dr com.apple.quarantine /Applications/Syshot.app
```

Aynı nedenle macOS her güncellemeden sonra Ekran Kaydı iznini yeniden sorar.

## Kullanım

| İşlem | Nasıl |
| --- | --- |
| Farenin olduğu ekranı çek | ⌘⇧3 ya da menüden **Bu Ekranı Çek** |
| Betikten çek | `open syshot://capture` |
| Girişte başlat | Menüden **Girişte Başlat** (varsayılan olarak açık) |
| Çık | Menüden **Syshot'tan Çık** |

## Nasıl çalışır

- Ekran farenin konumuna göre seçilir ve sistemin `screencapture` aracıyla çekilir.
- macOS'un kendi ⌘⇧3 kısayolu da çalışacağı için Syshot açıkken onu kapatır,
  kapanırken ayarınıza geri döndürür. Bunun için belgelenmemiş bir sistem
  çağrısı (`CGSSetSymbolicHotKeyEnabled`) kullanılır; yalnız o oturum için
  geçerlidir, ayarlarınıza dokunmaz. ⌘⇧4 ve ⌘⇧5 etkilenmez.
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
