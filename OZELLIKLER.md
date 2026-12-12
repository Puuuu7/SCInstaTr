# SCInstaTr — SCInsta'ya eklenenler

SCInsta v1.1.1 üzerine, arayüzü Türkçe olan ek özellikler. Ayarlar:
**SCInsta Ayarları → "Kasa, sınırlar ve yedek"** ve
**"Otomatik kayıt, sohbet kilidi, analiz"**.

| Özellik | Açıklama |
|---|---|
| Medya kasası | "İndirilenleri kasaya kaydet" açıkken uzun basarak indirilen medya özel kasaya gider. Face ID / şifre ile açılır; ızgara, önizleme, paylaş, sil. |
| Reels süre sınırı | Ana Reels sekmesinde geçen süreyi sayar; günlük sınır dolunca tam ekran uyarı (5 dk ertele / kapat). Bugün ve son 7 gün özeti. |
| Silinen mesaj günlüğü | Karşı tarafın geri aldığı düz metin mesajları yerel listede tutar. |
| Ayar yedekleme | Tüm ayarları JSON dosyası olarak dışa/içe aktarır. |
| Sahte konum | Instagram'a gerçek konum yerine seçtiğin koordinatları verir. |
| Depolama | Kasa, günlük ve önbellek boyutlarını gösterir; önbelleği temizler. |
| Hikâye otomatik kaydı | Ekranda gerçekten izlediğin hikâyeler (yaklaşık 2 sn görününce) medya kasasına kopyalanır. Aynı medya iki kez kaydedilmez. |
| Tek seferlik mesaj kaydı | Açıp izlediğin tek seferlik / tekrar izlenebilir DM fotoğraf ve videoları kasaya kopyalanır. |
| Sohbet kilidi | Sohbetin içinde sağ üstteki kilit düğmesiyle kilitlersin. Kilitli sohbet Face ID / şifre olmadan açılmaz; listede bulanık görünür veya gizlenir. Uygulamadan çıkınca kilit yeniden devreye girer. |
| Profile Analyzer | Seni geri takip etmeyenler, takip etmediklerin, önceki analize göre yeni ve ayrılan takipçiler. Yalnızca butona basınca çalışır. |

## Önemli notlar

- Bu eklentiler cihazda denenmedi. Derleme sonucu GitHub Actions'ta (Actions sekmesi) görünür.
- Silinen mesaj günlüğü ve Reels sayacı Instagram'ın gizli sınıflarına bağlanır; Instagram sürümünde
  isimler değişirse ilgili özellik sessizce çalışmaz.
- Kasa ve günlük dosyaları Instagram'ın kendi klasöründe durur (Documents). Instagram silinirse gider.
- Hikâye ve tek seferlik mesaj kaydı da Instagram'ın gizli sınıflarına bağlanır (hikâye görünümleri,
  `IGDirectVisualMessageViewerController`). Medya adresi okunamazsa sessizce bir şey kaydedilmez.
- Sohbet kilidi `IGDirectThreadViewController` ve gelen kutusu satırları (`IGDirectInboxThreadSectionController`)
  üzerinden çalışır. Kilit sohbet kimliğiyle tanınır. Listede satırı tamamen gizleme (satır yüksekliğini küçültür)
  en riskli kısımdır; sorun çıkarsa "Kilitli sohbetleri listeden gizle" seçeneğini kapat, bulanık görünüm yeterlidir.
  Uygulama değiştiricideki önizleme gizlenmez.
- Profile Analyzer, Instagram uygulamasının kendi takipçi listesi çağrısını (`friendships/<id>/followers` ve
  `following`) senin oturumunla yapar. Sayfalar arası 2–4,5 sn, her 10 sayfada ek 10 sn bekler; her liste en fazla
  10.000 hesap; iki analiz arası en az 15 dk; Instagram sınır koyarsa 24 saat kapanır. Arka planda hiçbir şey
  çalışmaz. Yine de bu istekler hesabın kısıtlanma riskini sıfırlamaz; büyük hesaplarda dikkatli kullan.
  Anlık görüntüler `Documents/SCInstaAnalyzer` içinde tutulur (en fazla 6).
- Lisans: GPL-3.0 (SCInsta ile aynı).
