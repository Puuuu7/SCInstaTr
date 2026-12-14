# SCInstaTr
[SCInsta](https://github.com/SoCuul/SCInsta) tabanlı, arayüzü Türkçe olan ve Regram benzeri ek özellikler taşıyan bir iOS Instagram eklentisi (tweak).\
`SCInsta v1.1.1 tabanı` | `Instagram 418.2.0 için hazırlandı`

> [!WARNING]
> Eklenen özelliklerin hiçbiri henüz gerçek cihazda denenmedi. Çoğu Instagram'ın gizli (private) sınıflarına
> bağlanır; bir Instagram sürümünde isimler değişirse ilgili özellik hata vermeden sessizce çalışmaz.
> Derleme sonucunu GitHub'daki **Actions** sekmesinde görürsün, sorun çıkarsa hata günlüğünü paylaş.
> Hangi hook'un çalışmadığını görmek için **SCInsta Ayarları → Tanılama** ekranını aç ve raporu paylaş.

---

# Kurulum
> [!IMPORTANT]
> Hangi cihaza kuracaksın?
> - Jailbreak'li / TrollStore cihaz → **Actions → "Build SCInsta tweak for Rootless"** çıktısındaki `.deb` dosyası
> - Normal iOS cihaz (Mac gerekmez) → **Actions → "Build and Package SCInsta" → Run workflow**,
>   çözülmüş (decrypted) Instagram IPA'sının doğrudan bağlantısını gir; çıkan IPA'yı Feather, SideStore ya da benzeriyle kur

`main` dalına her gönderimde rootless tweak otomatik derlenir (Actions açıksa). Actions'ı forkta ilk kez
**Actions** sekmesinden etkinleştirmen gerekir.

Ayarlara girmek için [aşağıdaki bölüme](#ayarları-açma) bak.

---

# Bu forkta eklenenler
Ayarların konumu: **SCInsta Ayarları → "Kasa, sınırlar ve yedek"**, **"Otomatik kayıt, sohbet kilidi, analiz"** ve
**"Feature Flags (deneysel)"**.

### Medya kasası ve kayıt
- **Medya kasası**: "İndirilenleri kasaya kaydet" açıkken uzun basarak indirilen medya özel kasaya gider. Face ID / şifre ile açılır; ızgara, önizleme, paylaş, sil.
- **Hikâye otomatik kaydı**: Ekranda gerçekten izlediğin hikâyeler (yaklaşık 2 sn görününce) kasaya kopyalanır. Aynı medya iki kez kaydedilmez.
- **Tek seferlik mesaj kaydı**: Açıp izlediğin tek seferlik / tekrar izlenebilir DM fotoğraf ve videoları kasaya kopyalanır.
- **Profil fotoğrafını büyüt**: Profil fotoğrafına basılı tut; yüksek çözünürlüklü tam ekran görüntüleyici açılır (yakınlaştırma, paylaş, kasaya kaydet).

### Gizlilik
- **Sohbet kilidi**: Kilitli sohbet Face ID / şifre olmadan açılmaz; listede bulanık görünür ya da gizlenir; uygulamadan çıkınca kilit yeniden devreye girer. Anahtarlar ve yönetici ayarlarda. Bir sohbeti kilitlemek için sohbetin içinde **üç parmakla yaklaşık 1,2 sn basılı tut** (sohbette görünen düğme yok); aynı hareket Mesajlar ekranında yöneticiyi açar.
- **Silinen mesaj günlüğü**: Karşı tarafın geri aldığı düz metin mesajları yerel listede tutar.
- **Sahte konum**: Instagram'a gerçek konum yerine seçtiğin koordinatları verir.

### Takip ve analiz
- **Profile Analyzer**: Seni geri takip etmeyenler, takip etmediklerin, önceki analize göre yeni ve ayrılan takipçiler. Yalnızca butona basınca çalışır.

### Araçlar
- **Reels süre sınırı**: Ana Reels sekmesinde geçen süreyi sayar; günlük sınır dolunca tam ekran uyarı. Bugün ve son 7 gün özeti.
- **Ayar yedekleme**: Tüm ayarları JSON dosyası olarak dışa/içe aktarır.
- **Depolama**: Kasa, günlük ve önbellek boyutlarını gösterir; önbelleği temizler.
- **Feature Flags (deneysel)**: Instagram'ın deney ve yapılandırma yanıtlarını yalnızca bu cihazda değiştirir. Gözlemle, ara, deneyi adıyla zorla açık / kapalı yap; sayısal parametreleri kimliğiyle değiştir. Üst üste üç kararsız açılışta tüm ayarlar otomatik silinir ve özellik kapanır.
- **Tanılama**: Her hook için sınıfın ve yöntemin kurulu Instagram sürümünde var olup olmadığını gösterir; Swift'e taşınmış sınıfları ayrıca işaretler. Rapor metin olarak paylaşılabilir. Instagram sürümü değişip sorun bulunursa açılışta bir kez bildirim çıkar.

Ayrıntılı notlar ve sınırlar için [OZELLIKLER.md](OZELLIKLER.md) dosyasına bak.

### Instagram'a istek gönderen özellikler
Eklentinin çoğu yalnızca cihazda çalışır. İkisi Instagram'ın mobil API'sine, senin oturumunla istek gönderir:

| Özellik | Ne zaman | İstek |
|---|---|---|
| Profile Analyzer | Yalnızca butona basınca | Takipçi ve takip edilen listeleri, sayfalar arası 2–4,5 sn bekleyerek |
| Profil fotoğrafını büyüt | Fotoğrafa basılı tutunca | Tek hesap sorgusu (yüksek çözünürlük için) |

Instagram bir sınır koyarsa (rate limit, checkpoint) bu ikisi 24 saat boyunca kapanır. Bu, hesabın kısıtlanma riskini
sıfırlamaz; özellikle büyük hesaplarda Profile Analyzer'ı seyrek kullan.

---

# SCInsta'dan gelen özellikler
### Genel
- Reklamları gizle, Meta AI'yi gizle
- Açıklamayı kopyala
- Son aramaları kaydetme
- Ayrıntılı (yerel) renk seçici
- Liquid glass düğmeleri, genç uygulama simgeleri
- Notlar: not tepsisini gizle, arkadaş haritasını gizle, not teması
- Dikkat dağıtıcılar: önerilen kullanıcılar, önerilen sohbetler, trend aramalar, keşfet ızgarası gizleme

### Akış
- Hikâye tepsisini gizle, akışın tamamını gizle
- Önerilen gönderi / hesap / reels / threads gizleme
- Video otomatik oynatmayı kapat

### Reels
- Dokunma kontrolleri, ilerleme çubuğunu her zaman göster
- Otomatik sesi açmayı kapat, yenilemeyi onayla
- Başlığı ve blend düğmesini gizle, kaydırmayı kapat
- Doom scrolling engeli (en fazla izlenebilir reels sayısı)

### Kaydetme
- Akış gönderilerini, reels'i ve hikâyeleri indir
- Profil fotoğrafını kaydet
- Uzun basma parmak sayısı ve süresi ayarı

### Hikâyeler ve mesajlar
- Silinen mesajları koru
- Mesajları elle görüldü işaretle
- Yazıyor durumunu kapat
- Doğrudan hikâyeleri sınırsız tekrar oynat
- Tek seferlik mesaj sınırlarını kaldır
- Ekran görüntüsü algılamayı kapat, hikâye görüldü bilgisini kapat
- Instants oluşturmayı kapat

### Gezinme
- Sekme sırası ve sekmeler arası kaydırma
- Sekmeleri gizle (akış, keşfet, reels, oluştur)

### İşlem onayları
- Beğeni (gönderi, hikâye, reels), takip, yeniden paylaşma, arama, sesli mesaj, takip istekleri, kaybolan mesaj modu,
  yorum gönderme, mesaj teması, çıkartma etkileşimi

### Optimizasyon
- Gereksiz önbellek klasörlerini otomatik temizler

---

# Ayarları açma

|                                             |                                             |
|:-------------------------------------------:|:-------------------------------------------:|
| <img src="https://i.imgur.com/uPMcugZ.png"> | <img src="https://i.imgur.com/ctIiL7i.png"> |

---

# Kaynaktan derleme
### Gerekenler
- Xcode + Komut Satırı Araçları
- [Homebrew](https://brew.sh/#install)
- [CMake](https://formulae.brew.sh/formula/cmake#default) (`brew install cmake`)
- [Theos](https://theos.dev/docs/installation)
- [cyan](https://github.com/asdfzxcvbn/pyzule-rw?tab=readme-ov-file#install-instructions) **\*yalnızca sideload için**
- [ipapatch](https://github.com/asdfzxcvbn/ipapatch/releases/latest) **\*yalnızca sideload için**

Mac'in yoksa bu adımları atla; yukarıdaki GitHub Actions akışları aynı işi senin yerine yapar.

### Hazırlık
1. Theos için iOS 16.2 çerçevelerini kur
   1. [iOS SDK'larını indir](https://github.com/xybp888/iOS-SDKs/archive/refs/heads/master.zip)
   2. Zip'i aç, `iPhoneOS16.2.sdk` klasörünü `~/theos/sdks` içine kopyala
2. Depoyu klonla: `git clone --recurse-submodules https://github.com/Puuuu7/SCInstaTr`
3. **Sideload için**: Çözülmüş bir Instagram IPA'sını güvenilir bir kaynaktan indir, adını `com.burbn.instagram.ipa` yap,
   proje klasörünün içinde `packages` adlı bir klasör oluşturup içine koy.

### Hook listesi
Hook ekledikten ya da kaldırdıktan sonra Tanılama ekranının listesini yenile (Theos kurulu olmalı):
```sh
$ python3 tools/gen_hook_manifest.py
```
GitHub Actions liste güncel değilse uyarı verir.

### Derleme betiği
```sh
$ chmod +x build.sh
$ ./build.sh <sideload/rootless/rootful>
```

---

# Katkı
Katkılar memnuniyetle karşılanır; çekme isteği (pull request) açabilirsin. Kodlamayı bilmiyorsan belgeleme düzeltmeleri de değerlidir.

# Emeği geçenler
- [@SoCuul](https://github.com/SoCuul) — eklentinin temeli olan [SCInsta](https://github.com/SoCuul/SCInsta)
- [@BandarHL](https://github.com/BandarHL) — SCInsta'nın dayandığı orijinal BHInstagram projesi
- [RyukGram](https://github.com/faroukbmiled/RyukGram) ve [Sparkle](https://github.com/efibalogh/sparkle-ig) — özellik fikirleri ve Instagram'ın iç yapısına dair bulgular; ilgili özellikler bu projelerden kod kopyalanmadan, bulgulara bakılarak yeniden yazıldı

# Lisans
GPL-3.0 (SCInsta ile aynı). [LICENSE](LICENSE) dosyasına bak.
