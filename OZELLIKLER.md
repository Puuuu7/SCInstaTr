# SCInstaTr — SCInsta'ya eklenenler

SCInsta v1.1.1 üzerine, arayüzü Türkçe olan ek özellikler. Ayarlar:
**SCInsta Ayarları → "Kasa, sınırlar ve yedek"**.

| Özellik | Açıklama |
|---|---|
| Medya kasası | "İndirilenleri kasaya kaydet" açıkken uzun basarak indirilen medya özel kasaya gider. Face ID / şifre ile açılır; ızgara, önizleme, paylaş, sil. |
| Reels süre sınırı | Ana Reels sekmesinde geçen süreyi sayar; günlük sınır dolunca tam ekran uyarı (5 dk ertele / kapat). Bugün ve son 7 gün özeti. |
| Silinen mesaj günlüğü | Karşı tarafın geri aldığı düz metin mesajları yerel listede tutar. |
| Ayar yedekleme | Tüm ayarları JSON dosyası olarak dışa/içe aktarır. |
| Sahte konum | Instagram'a gerçek konum yerine seçtiğin koordinatları verir. |
| Depolama | Kasa, günlük ve önbellek boyutlarını gösterir; önbelleği temizler. |

## Önemli notlar

- Bu eklentiler cihazda denenmedi. Derleme sonucu GitHub Actions'ta (Actions sekmesi) görünür.
- Silinen mesaj günlüğü ve Reels sayacı Instagram'ın gizli sınıflarına bağlanır; Instagram sürümünde
  isimler değişirse ilgili özellik sessizce çalışmaz.
- Kasa ve günlük dosyaları Instagram'ın kendi klasöründe durur (Documents). Instagram silinirse gider.
- Lisans: GPL-3.0 (SCInsta ile aynı).
