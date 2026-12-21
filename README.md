# Kaos Arena

**Yumrukla. Fırlat. Patlat!**

Kaos Arena, arkadaşlarınla oynadığın 3D bir parti dövüş oyunu. Dev bir mantarın üstünde 2–8 kişi kapışır, **son ayakta kalan kazanır**. Rakibini yumruklayabilir, başının üstüne kaldırıp fırlatabilir, bombayla uçurabilir ya da mantardan aşağı atabilirsin. Karakterler fizikle hareket eder: ne kadar hızlı vurursan o kadar uzağa uçarlar.

![Ana menü](docs/images/menu.png)

| | |
|---|---|
| **Tür** | Çok oyunculu parti dövüş oyunu |
| **Oyuncu sayısı** | 2–8 kişi, herkes kendi bilgisayarında |
| **Bağlantı** | Yerel ağ ya da internet (bir oyuncu oyunu kurar) |
| **Kontrol** | Klavye + fare ya da oyun kolu |
| **Motor** | Godot 4.7.2, GDScript |

## Kimlerle oynayabilirim?

- **Aynı evdeki ya da aynı Wi-Fi'daki arkadaşlarınla:** en kolay yol. Biri oyunu kurar, diğerleri onun yerel IP adresini yazıp katılır.
- **İnternetten arkadaşlarınla:** oyunu kuran kişinin modeminde **UDP 7777** portunu yönlendirmesi gerekir. Diğerleri onun dış IP adresini yazar.
- **Tek başına:** maç en az 2 oyuncuyla başlar ve yapay zekâ rakip (bot) yoktur. Denemek için oyunu aynı bilgisayarda iki pencerede açabilirsin.

Otomatik eşleştirme ya da hazır sunucu yok. Oyunu arkadaşlarınla kendin kurarsın. Herkeste oyunun aynı sürümü olmalı.

## Kurulum

Hazır bir `.exe` yok, oyun Godot ile açılır:

1. [Godot 4.7.2](https://godotengine.org/download/archive/) sürümünü indir (standart sürüm, .NET değil).
2. Bu sayfada **Code → Download ZIP** ile projeyi indirip klasöre çıkar. Git kullanıyorsan:
   ```
   git clone https://github.com/ilhami123/kaosarena-godot.git
   ```
3. Godot'u aç, **Import** de ve `project.godot` dosyasını seç. İlk açılış dosyalar içe aktarıldığı için biraz sürebilir.
4. **F5** ile oyunu başlat.

## Maç nasıl başlar?

1. Ana menüde sağ alttaki oklarla karakterini seç.
2. Bir kişi **Oyun Kur** der.
3. Diğerleri kuran kişinin IP adresini ve portunu (`7777`) yazıp **Katıl** der. Aynı bilgisayardaki ikinci pencere için adres `127.0.0.1`.
4. Lobide herkes **Hazırım** der.
5. Oyunu kuran kişi **Maçı Başlat** der. 5'ten geri sayımın ardından dövüş başlar.

Maç bitince kazanan gösterilir ve herkes lobiye döner. Maç başladıktan sonra yeni oyuncu katılamaz.

> **IP adresimi nasıl bulurum?** Windows'ta komut satırına `ipconfig` yaz. Yerel ağ için "IPv4 Address" satırındaki adresi (ör. `192.168.1.25`) arkadaşına söyle. Bağlanamazsa Windows Güvenlik Duvarı'nın Godot'a izin verdiğini kontrol et.

![Lobi](docs/images/lobi.png)

## Nasıl kazanılır?

Hayatta kalan son oyuncu ol. Bir oyuncu iki şekilde elenir:

- **Canı biterse** (herkes 1000 canla başlar),
- **Mantardan aşağı düşerse**. Canının ne kadar olduğu fark etmez!

## Tuşlar

| Eylem | Klavye + fare | Oyun kolu (Xbox düzeni) |
|---|---|---|
| Hareket | WASD ya da yön tuşları | Sol çubuk |
| Koşma | Shift | Sol çubuğa bas |
| Zıplama | Boşluk | A |
| Yumruk | Sol tık | RT |
| Tut / fırlat | E | LT |
| Bomba yak / at | Sağ tık | X |

## Dövüş

- **Yumruk:** hasar, vuruş anındaki hıza bağlıdır. Koşarak ya da dönerek vurmak, durarak vurmaktan çok daha serttir. Sert bir vuruş rakibi yere serer.
- **Tut ve fırlat:** rakibinin önünde **E**'ye bas, onu başının üstüne kaldırırsın. Tekrar **E**'ye basınca fırlatırsın. Koşarken ya da dönerken fırlatırsan daha uzağa gider. Taşırken yavaşlarsın ve yumruk atamazsın.
- **Tutulduysan:** 1,5 saniye sonra **sol tık** ile taşıyanın kafasına vurup kurtulursun.
- **Fazla dönme!** Kendi etrafında yaklaşık iki tur dönersen dengeni kaybedip yere savrulursun.

## Bomba

- **Sağ tık** ile yakarsın, tekrar **sağ tık** ile atarsın.
- Yaktıktan **4 saniye** sonra, nerede olursa olsun patlar. **Elinde de patlayabilir!**
- Yerdeki bombayı **E** ile alıp sahibine geri atabilirsin.
- Aynı anda en çok 3 bomban olabilir.
- Patlamanın merkezine yakın olan 250, kenarında kalan 60 civarı hasar alır ve savrulur.

![Bomba patlaması](docs/images/bomba.png)

## Güç kutuları

Maç sırasında arenada kutular belirir. Almak için kutuya değmen yeterli. Alınmayan kutu 10 saniye sonra kaybolur.

| Kutu | Güç | Etkisi | Süre |
|---|---|---|---|
| 🟢 Yeşil | **Büyüme** | Büyür, daha sert vurur ve daha az savrulursun ama biraz yavaşlarsın. Yere düşersen biter. | 15 sn |
| 🟠 Turuncu | **Süper Yumruk** | Yumrukların çok daha fazla hasar verir ve rakibi kolayca yere serer. | 12 sn |
| 🔵 Mavi | **Kalkan** | 300 hasarı senin yerine emer. | 20 sn ya da kırılana kadar |
| 🟣 Mor **?** | **Sürpriz** | Yukarıdakilerden rastgele biri. | – |

![Güç kutuları, kalkan ve süper yumruk](docs/images/gucler.png)

## Karakterler

**Kaos Brawler**, **Kaos Fötr**, **Kaos Penguen** ve **Kaos Tilki**. Fark yalnızca görünüştedir, hepsi aynı güçtedir.

## Projenin durumu

Oyun geliştirme aşamasında bir prototip. Şimdilik tek arena var ve ayarlar menüsü henüz yok.

## Geliştiriciler için

Ağ yapısı **sunucu otoriterdir**: oyunu kuran bilgisayar can, isabet ve konum kararlarını verir, diğerleri yalnızca tuş girdisi gönderir. Fizik motoru Jolt, bağlantı ENet (UDP).

| Klasör | İçerik |
|---|---|
| `scenes/` | Arena, menü, lobi, karakter ve efekt sahneleri |
| `scripts/` | Oyun kodu |
| `resources/` | Denge değerleri: can, hız, hasar, bomba ve güçler |
| `assets/` | Modeller ve sesler |
| `docs/` | README görselleri |
