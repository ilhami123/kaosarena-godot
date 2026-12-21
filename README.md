# Kaos Arena (Godot)

3D, sunucu-otoriter, çok oyunculu parti dövüş oyunu. Yumrukla, fırlat, patlat!

**Motor:** Godot 4.7.2 · **Dil:** GDScript · **Oyuncu:** en çok 8

## Çalıştırma

1. [Godot 4.7.2](https://godotengine.org/download) sürümünü indir.
2. Bu depoyu klonla.
3. Godot'ta **Import** ile `project.godot` dosyasını seç. İlk açılışta varlıklar içe aktarılır.
4. **F5** ile oyunu başlat.

## Çok oyunculu

- Bir oyuncu **Oyun Kur** der (varsayılan port 7777, UDP).
- Diğerleri kuranın IP adresini ve portunu yazıp **Katıl** der. Aynı bilgisayarda adres `127.0.0.1`.
- Lobide herkes **Hazırım** deyince maç başlatılır.

## Tuşlar

| Eylem | Tuş |
|---|---|
| Hareket | WASD / yön tuşları |
| Zıpla | Boşluk |
| Koş | Shift |
| Yumruk | Sol tık |
| Tut | E |
| Bomba | Sağ tık |

## Klasörler

- `scenes/`: sahneler (arena, lobi, menü, karakterler)
- `scripts/`: oyun kodu
- `resources/`: ayar ve veri kaynakları
- `assets/`: modeller ve sesler
