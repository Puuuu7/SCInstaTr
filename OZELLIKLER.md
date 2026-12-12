# SCInstaTr — SCInsta'ya eklenenler

SCInsta v1.1.1 üzerine, arayüzü Türkçe olan ek özellikler. Ayarlar:
**SCInsta Ayarları → "Kasa, sınırlar ve yedek"**,
**"Otomatik kayıt ve analiz"** ve **"Feature Flags (deneysel)"**.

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
| Sohbet kilidi (gizli) | Ayarlarda ve sohbette görünen hiçbir düğmesi yok. Sohbetin içinde **üç parmakla yaklaşık 1,2 sn basılı tut**: kilitle / kilidi kaldır menüsü açılır. Mesajlar (gelen kutusu) ekranında aynı hareket kilitli sohbetler yöneticisini açar (Face ID / şifre ister). Kilitli sohbet Face ID / şifre olmadan açılmaz; listede bulanık görünür veya gizlenir. Uygulamadan çıkınca kilit yeniden devreye girer. |
| Feature Flags | Instagram'ın deney ve yapılandırma yanıtlarını yalnızca bu cihazda değiştirir. Gözlemle, ara, deneyi adıyla zorla açık / kapalı yap; sayısal parametreleri kimliğiyle değiştir. Ana şalter kapalıyken hiçbir şeye dokunmaz. |
| Geri takip göstergesi | Başkasının profili açılınca sayıların altına "Seni takip ediyor / etmiyor / sana istek gönderdi" yazar. Ayar: Otomatik kayıt ve analiz → Profil. |
| Profil fotoğrafını büyüt | Profil fotoğrafına basılı tutunca tam ekran görüntüleyici: önce küçük sürüm, ardından yüksek çözünürlük; yakınlaştır, paylaş, kasaya kaydet. Açıkken aynı hareketteki hızlı kaydetme yerine bu açılır. |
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
- Sohbet kilidi gizli hareketi sohbet ekranı ve gelen kutusu görünümlerine eklenir; hareket çalışmazsa
  (üç parmak başka bir şeyle çakışırsa) sohbeti açıp birkaç kez dene. Kilit yöneticisi yalnızca gelen kutusundan
  açılır; "Instagram'dan çıkana kadar göster" ve "satırları gizle" seçenekleri o ekranın içindedir.
- Feature Flags: `MetaLocalExperiment` (`groupName`, `peekGroupName`) ve `IGMobileConfigContextManager`
  (`getBool:`, `getInt64:` ve varsayılanlı biçimleri) hook'lanır; her biri sınıf, yöntem, argüman sayısı ve dönüş
  tipi doğrulanmadan takılmaz. Deney adı eşlemesi "içerir" biçimindedir (en az 8 karakter), parametreler yalnızca
  kimlikle değişir. Ana şalteri değiştirince uygulamayı yeniden başlat. Hata koruması: etkinken üst üste 3 açılış
  kararlı sayılmazsa (30 sn çalışmadan veya arka plana gitmeden kapanırsa) tüm ayarlar silinir ve özellik kapanır.
  Bu sayaç etkinleştirilmemişken çalışmaz. Geçersiz kılmalar ayar yedeğine girmez. Yanlış bir ayar uygulamanın
  çökmesine ya da bozuk görünmesine yol açabilir; adını bilmediğin bir şeyi değiştirme.
- Profile Analyzer, Instagram uygulamasının kendi takipçi listesi çağrısını (`friendships/<id>/followers` ve
  `following`) senin oturumunla yapar. Sayfalar arası 2–4,5 sn, her 10 sayfada ek 10 sn bekler; her liste en fazla
  10.000 hesap; iki analiz arası en az 15 dk; Instagram sınır koyarsa 24 saat kapanır. Arka planda hiçbir şey
  çalışmaz. Yine de bu istekler hesabın kısıtlanma riskini sıfırlamaz; büyük hesaplarda dikkatli kullan.
  Anlık görüntüler `Documents/SCInstaAnalyzer` içinde tutulur (en fazla 6).
- Geri takip göstergesi `IGProfileViewController` açılınca `friendships/show/<id>/` çağrısını tek sefer yapar, 15 dk
  hatırlar; kendi profilinde çalışmaz. Sayıların bulunduğu satır (`StatButtonContainerView`) bulunamazsa sonucu kısa bir
  bildirim olarak gösterir. Profil fotoğrafı görüntüleyici yüksek çözünürlük için `users/<id>/info/` çağrısını yalnızca
  fotoğrafa basılı tutunca yapar. Bu iki özellik de Profile Analyzer'ın 24 saatlik sınır duraklamasına uyar: Instagram
  sınır koyarsa üçü birden kapanır.
- Lisans: GPL-3.0 (SCInsta ile aynı).
