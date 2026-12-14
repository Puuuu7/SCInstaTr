#import "TweakSettings.h"
#import "../Features/Vault/SCIVault.h"
#import "../Features/Reels/SCIReelsUsage.h"
#import "../Features/StoriesAndMessages/SCIDeletedLog.h"
#import "SCISettingsBackup.h"
#import "SCIStorageInfo.h"
#import "../Features/General/SCIFakeLocation.h"
#import "../Features/StoriesAndMessages/SCIAutoSave.h"
#import "../Features/StoriesAndMessages/SCILockedChats.h"
#import "../Features/Insights/SCIProfileAnalyzer.h"
#import "../Features/Experimental/SCIFeatureFlags.h"
#import "../Features/Diagnostics/SCIHookHealthViewController.h"

@implementation SCITweakSettings

// MARK: - Sections

///
/// This returns an array of sections, with each section consisting of a dictionary
///
/// `"title"`: The section title (leave blank for no title)
///
/// `"rows"`: An array of **SCISetting** classes, potentially containing a "navigationCellWithTitle" initializer to allow for nested setting pages.
///
/// `"footer`: The section footer (leave blank for no footer)

+ (NSArray *)sections {
    return @[
        @{
            @"header": @"",
            @"rows": @[
                [SCISetting linkCellWithTitle:@"Bağış yap" subtitle:@"Bu eklentinin geliştirilmesini desteklemek için bağış yapabilirsin!" icon:[SCISymbol symbolWithName:@"heart.circle.fill" color:[UIColor systemPinkColor] size:20.0] url:@"https://ko-fi.com/SoCuul"]
            ]
        },
        @{
            @"header": @"",
            @"rows": @[
                [SCISetting navigationCellWithTitle:@"Genel"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"gear"]
                                        navSections:@[@{
                                            @"header": @"",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Reklamları gizle" subtitle:@"Instagram'daki tüm reklamları kaldırır" defaultsKey:@"hide_ads"],
                                                [SCISetting switchCellWithTitle:@"Meta AI'ı gizle" subtitle:@"Uygulamadaki Meta AI düğmelerini ve özelliklerini gizler" defaultsKey:@"hide_meta_ai"],
                                                [SCISetting switchCellWithTitle:@"Açıklamayı kopyala" subtitle:@"Açıklama metinlerine uzun basarak kopyalamayı sağlar" defaultsKey:@"copy_description"],
                                                [SCISetting switchCellWithTitle:@"Son aramaları kaydetme" subtitle:@"Arama çubukları son aramalarını artık kaydetmez" defaultsKey:@"no_recent_searches"],
                                                [SCISetting switchCellWithTitle:@"Ayrıntılı renk seçici kullan" subtitle:@"Hikâyelerde damlalık aracına uzun basarak yazı rengini daha hassas ayarla" defaultsKey:@"detailed_color_picker"],
                                                [SCISetting switchCellWithTitle:@"Liquid glass düğmelerini etkinleştir" subtitle:@"Uygulamada deneysel liquid glass düğmelerini açar" defaultsKey:@"liquid_glass_buttons" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Liquid glass yüzeylerini etkinleştir" subtitle:@"Menüler gibi diğer öğelerde de liquid glass görünümünü açar" defaultsKey:@"liquid_glass_surfaces" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Genç uygulama simgelerini etkinleştir" subtitle:@"Açıkken Instagram logosuna basılı tutarak uygulama simgesini değiştirebilirsin" defaultsKey:@"teen_app_icons" requiresRestart:YES]
                                            ]
                                        },
                                        @{
                                            @"header": @"Notlar",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Not tepsisini gizle" subtitle:@"Mesaj kutusundaki not tepsisini gizler" defaultsKey:@"hide_notes_tray"],
                                                [SCISetting switchCellWithTitle:@"Arkadaş haritasını gizle" subtitle:@"Not tepsisindeki arkadaş haritası simgesini gizler" defaultsKey:@"hide_friends_map"],
                                                [SCISetting switchCellWithTitle:@"Not temalarını etkinleştir" subtitle:@"Not tema seçicisini kullanmanı sağlar" defaultsKey:@"enable_notes_customization"],
                                                [SCISetting switchCellWithTitle:@"Özel not temaları" subtitle:@"Özel emoji ile arka plan ve yazı rengi seçme imkânı verir" defaultsKey:@"custom_note_themes"],
                                            ]
                                        },
                                        @{
                                            @"header": @"Odak / dikkat dağıtıcılar",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Önerilen kullanıcı yok" subtitle:@"Akışın dışında, takip etmen için önerilen tüm kullanıcıları gizler" defaultsKey:@"no_suggested_users"],
                                                [SCISetting switchCellWithTitle:@"Önerilen sohbet yok" subtitle:@"Mesajlardaki önerilen yayın kanallarını gizler" defaultsKey:@"no_suggested_chats"],
                                                [SCISetting switchCellWithTitle:@"Keşfet gönderi ızgarasını gizle" subtitle:@"Keşfet/arama sekmesindeki önerilen gönderi ızgarasını gizler" defaultsKey:@"hide_explore_grid"],
                                                [SCISetting switchCellWithTitle:@"Gündemdeki aramaları gizle" subtitle:@"Keşfet arama çubuğunun altındaki gündem aramalarını gizler" defaultsKey:@"hide_trending_searches"],
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Akış"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"rectangle.stack"]
                                        navSections:@[@{
                                            @"header": @"",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Hikâye çubuğunu gizle" subtitle:@"Üstteki ve akışındaki hikâye çubuğunu gizler" defaultsKey:@"hide_stories_tray"],
                                                [SCISetting switchCellWithTitle:@"Tüm akışı gizle" subtitle:@"Gönderiler dahil ana akıştaki tüm içeriği kaldırır" defaultsKey:@"hide_entire_feed"],
                                                [SCISetting switchCellWithTitle:@"Önerilen gönderi yok" subtitle:@"Akışından önerilen gönderileri kaldırır" defaultsKey:@"no_suggested_post"],
                                                [SCISetting switchCellWithTitle:@"\"Senin için önerilen\" yok" subtitle:@"Takip etmen için önerilen hesapları gizler" defaultsKey:@"no_suggested_account"],
                                                [SCISetting switchCellWithTitle:@"Önerilen reels yok" subtitle:@"İzlemen için önerilen reels'leri gizler" defaultsKey:@"no_suggested_reels"],
                                                [SCISetting switchCellWithTitle:@"Önerilen Threads gönderisi yok" subtitle:@"Önerilen Threads gönderilerini gizler" defaultsKey:@"no_suggested_threads"],
                                                [SCISetting switchCellWithTitle:@"Videoların otomatik oynamasını kapat" subtitle:@"Akıştaki videoların kendiliğinden oynamasını engeller" defaultsKey:@"disable_feed_autoplay"]
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Reels"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"film.stack"]
                                        navSections:@[@{
                                            @"header": @"",
                                            @"rows": @[
                                                [SCISetting menuCellWithTitle:@"Dokunma kontrolleri" subtitle:@"Bir reel'e dokunduğunda ne olacağını belirler" menu:[self menus][@"reels_tap_control"]],
                                                [SCISetting switchCellWithTitle:@"İlerleme çubuğunu her zaman göster" subtitle:@"İlerleme çubuğunu her reel'de gösterir" defaultsKey:@"reels_show_scrubber"],
                                                [SCISetting switchCellWithTitle:@"Reels sesinin otomatik açılmasını kapat" subtitle:@"Ses veya sessiz düğmesine basılınca reels'in sesinin açılmasını engeller" defaultsKey:@"disable_auto_unmuting_reels" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Reels yenilemeyi onayla" subtitle:@"Reels'i yenilerken onay sorar" defaultsKey:@"refresh_reel_confirm"],
                                            ]
                                        },
                                        @{
                                            @"header": @"Gizleme",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Reels başlığını gizle" subtitle:@"Reels izlerken üstteki gezinme çubuğunu gizler" defaultsKey:@"hide_reels_header"],
                                                [SCISetting switchCellWithTitle:@"Reels Blend düğmesini gizle" subtitle:@"Mesajlardaki Reels Blend düğmesini gizler" defaultsKey:@"hide_reels_blend"]
                                            ]
                                        },
                                        @{
                                            @"header": @"Sınırlar",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Reels kaydırmayı kapat" subtitle:@"Reels'in sonraki videoya kaydırılmasını engeller" defaultsKey:@"disable_scrolling_reels" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Sonsuz kaydırmayı engelle" subtitle:@"Aynı anda kaydırılabilecek reels sayısını sınırlar ve yenilemeyi engeller" defaultsKey:@"prevent_doom_scrolling"],
                                                [SCISetting stepperCellWithTitle:@"Sonsuz kaydırma sınırı" subtitle:@"Yalnızca %@ %@ yükler" defaultsKey:@"doom_scrolling_reel_count" min:1 max:100 step:1 label:@"reel" singularLabel:@"reel"]
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Kaydetme"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"tray.and.arrow.down"]
                                        navSections:@[@{
                                            @"header": @"",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Akış gönderilerini indir" subtitle:@"Ana sekmedeki gönderilere parmaklarınla uzun basarak indir" defaultsKey:@"dw_feed_posts"],
                                                [SCISetting switchCellWithTitle:@"Reels indir" subtitle:@"Bir reel'e parmaklarınla uzun basarak indir" defaultsKey:@"dw_reels"],
                                                [SCISetting switchCellWithTitle:@"Hikâyeleri indir" subtitle:@"Birinin hikâyesini izlerken parmaklarınla uzun basarak indir" defaultsKey:@"dw_story"],
                                                [SCISetting switchCellWithTitle:@"Profil fotoğrafını kaydet" subtitle:@"Profilde fotoğrafa dokunup büyüt, sonra basılı tutarak indir" defaultsKey:@"save_profile"]
                                            ]
                                        },
                                        @{
                                            @"header": @"Hareketleri özelleştir",
                                            @"rows": @[
                                                [SCISetting stepperCellWithTitle:@"Uzun basma parmak sayısı" subtitle:@"%@ %@ ile indirir" defaultsKey:@"dw_finger_count" min:1 max:5 step:1 label:@"parmak" singularLabel:@"parmak"],
                                                [SCISetting stepperCellWithTitle:@"Uzun basma süresi" subtitle:@"Parmaklarını %@ %@ basılı tut" defaultsKey:@"dw_finger_duration" min:0 max:10 step:0.25 label:@"sn" singularLabel:@"sn"]
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Hikâyeler ve mesajlar"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"rectangle.portrait.on.rectangle.portrait.angled"]
                                        navSections:@[@{
                                            @"header": @"Mesajlar",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Silinen mesajları koru" subtitle:@"Sohbetlerde silinen mesajları ekranda tutar" defaultsKey:@"keep_deleted_message"],
                                                [SCISetting switchCellWithTitle:@"Mesajları elle görüldü yap" subtitle:@"Sohbetlere, mesajları görüldü olarak işaretleyen bir düğme ekler" defaultsKey:@"remove_lastseen"],
                                                [SCISetting switchCellWithTitle:@"Yazıyor göstergesini kapat" subtitle:@"Mesaj yazarken karşı tarafa \"yazıyor\" göstergesinin gitmesini engeller" defaultsKey:@"disable_typing_status"],
                                            ]
                                        },
                                        @{
                                            @"header": @"Görsel mesajlar ve hikâyeler",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Görsel mesajları sınırsız tekrar oynat" subtitle:@"Görsel mesajları ve tek seferlik hikâyeleri sınırsız kez oynatır (resim-onay simgesiyle aç/kapat)" defaultsKey:@"unlimited_replay"],
                                                [SCISetting switchCellWithTitle:@"Tek seferlik görüntüleme sınırını kaldır" subtitle:@"Tek seferlik mesajları normal görsel mesaj gibi yapar (döngü ve duraklatma)" defaultsKey:@"disable_view_once_limitations"],
                                                [SCISetting switchCellWithTitle:@"Ekran görüntüsü algılamayı kapat" subtitle:@"Mesajlardaki görsel mesajlar için ekran görüntüsü engelini kaldırır" defaultsKey:@"remove_screenshot_alert"],
                                                [SCISetting switchCellWithTitle:@"Hikâye görüldü bilgisini kapat" subtitle:@"Birinin hikâyesine baktığında ona bildirim gitmesini engeller" defaultsKey:@"no_seen_receipt"],
                                                [SCISetting switchCellWithTitle:@"Instants oluşturmayı kapat" subtitle:@"Instants oluşturma ve gönderme özelliğini gizler" defaultsKey:@"disable_instants_creation" requiresRestart:YES]
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Gezinme"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"hand.draw.fill"]
                                        navSections:@[@{
                                            @"header": @"",
                                            @"rows": @[
                                                [SCISetting menuCellWithTitle:@"Simge sırası" subtitle:@"Alt gezinme çubuğundaki simgelerin sırası" menu:[self menus][@"nav_icon_ordering"]],
                                                [SCISetting menuCellWithTitle:@"Sekmeler arası kaydırma" subtitle:@"Sekmeler arasında kaydırarak geçmeni sağlar" menu:[self menus][@"swipe_nav_tabs"]],
                                            ]
                                        },
                                        @{
                                            @"header": @"Sekmeleri gizleme",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Akış sekmesini gizle" subtitle:@"Alt çubuktaki ana sayfa sekmesini gizler" defaultsKey:@"hide_feed_tab" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Keşfet sekmesini gizle" subtitle:@"Alt çubuktaki keşfet/arama sekmesini gizler" defaultsKey:@"hide_explore_tab" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Reels sekmesini gizle" subtitle:@"Alt çubuktaki reels sekmesini gizler" defaultsKey:@"hide_reels_tab" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Oluştur sekmesini gizle" subtitle:@"Alt çubuktaki oluştur sekmesini gizler" defaultsKey:@"hide_create_tab" requiresRestart:YES]
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"İşlem onayları"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"checkmark"]
                                        navSections:@[@{
                                            @"header": @"",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Beğeniyi onayla: Gönderi/Hikâye" subtitle:@"Gönderi veya hikâyede beğen düğmesine basınca onay sorar" defaultsKey:@"like_confirm"],
                                                [SCISetting switchCellWithTitle:@"Beğeniyi onayla: Reels" subtitle:@"Reels'te beğen düğmesine basınca onay sorar" defaultsKey:@"like_confirm_reels"]
                                            ]
                                        },
                                        @{
                                            @"header": @"",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Takibi onayla" subtitle:@"Takip et düğmesine basınca onay sorar" defaultsKey:@"follow_confirm"],
                                                [SCISetting switchCellWithTitle:@"Yeniden paylaşımı onayla" subtitle:@"Yeniden paylaş düğmesine basınca onay sorar" defaultsKey:@"repost_confirm"],
                                                [SCISetting switchCellWithTitle:@"Aramayı onayla" subtitle:@"Sesli/görüntülü arama düğmesine basınca onay sorar" defaultsKey:@"call_confirm"],
                                                [SCISetting switchCellWithTitle:@"Sesli mesajı onayla" subtitle:@"Sesli mesaj göndermeden önce onay sorar" defaultsKey:@"voice_message_confirm"],
                                                [SCISetting switchCellWithTitle:@"Takip isteklerini onayla" subtitle:@"Takip isteğini kabul veya reddederken onay sorar" defaultsKey:@"follow_request_confirm"],
                                                [SCISetting switchCellWithTitle:@"Sessiz mod (shh) onayı" subtitle:@"Kaybolan mesajları açıp kapatmadan önce onay sorar" defaultsKey:@"shh_mode_confirm"],
                                                [SCISetting switchCellWithTitle:@"Yorum göndermeyi onayla" subtitle:@"Yorum gönder düğmesine basınca onay sorar" defaultsKey:@"post_comment_confirm"],
                                                [SCISetting switchCellWithTitle:@"Tema değişimini onayla" subtitle:@"Sohbet temasını değiştirirken onay sorar" defaultsKey:@"change_direct_theme_confirm"],
                                                [SCISetting switchCellWithTitle:@"Çıkartma etkileşimini onayla" subtitle:@"Birinin hikâyesindeki çıkartmaya dokununca onay sorar" defaultsKey:@"sticker_interact_confirm"]
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Kasa, sınırlar ve yedek"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"lock.shield"]
                                        navSections:@[@{
                                            @"header": @"Medya kasası",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"İndirilenleri kasaya kaydet" subtitle:@"Uzun basarak indirilenler paylaşım menüsü yerine özel kasaya gider" defaultsKey:@"vault_save_downloads"],
                                                [SCISetting switchCellWithTitle:@"Face ID / şifre iste" subtitle:@"Kasayı açmadan önce kilit açma ister" defaultsKey:@"vault_require_auth"],
                                                [SCISetting buttonCellWithTitle:@"Kasayı aç" subtitle:@"" icon:[SCISymbol symbolWithName:@"lock.open"] action:^(void) { [SCIVault openFromCurrentController]; }]
                                            ],
                                            @"footer": @"Dosyalar Instagram'ın kendi uygulama depolamasında tutulur. Instagram'ı silip yeniden kurarsan kasa da silinir; saklamak istediklerini dışa aktar."
                                        },
                                        @{
                                            @"header": @"Reels süre sınırı",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Günlük Reels sınırı" subtitle:@"Bugün yeterince Reels izlediğinde engelleyici bir ekran gösterir" defaultsKey:@"reels_time_limit"],
                                                [SCISetting stepperCellWithTitle:@"Günlük sınır" subtitle:@"Günde %@ %@" defaultsKey:@"reels_time_limit_minutes" min:5 max:240 step:5 label:@"dakika" singularLabel:@"dakika"],
                                                [SCISetting buttonCellWithTitle:@"Kullanımı gör" subtitle:@"Bugün ve son 7 gün" icon:[SCISymbol symbolWithName:@"chart.bar"] action:^(void) { [SCIReelsUsage presentSummaryAlert]; }]
                                            ],
                                            @"footer": @"Yalnızca ana Reels sekmesinde geçen süre ve yalnızca Instagram açıkken sayılır."
                                        },
                                        @{
                                            @"header": @"Silinen mesajlar",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Silinen mesajları günlüğe kaydet" subtitle:@"Geri alınan mesajların metnini yerel bir listede tutar" defaultsKey:@"deleted_msg_log"],
                                                [SCISetting navigationCellWithTitle:@"Silinen mesaj günlüğü" subtitle:@"" icon:[SCISymbol symbolWithName:@"text.bubble"] viewController:[SCIDeletedLogViewController new]]
                                            ],
                                            @"footer": @"Yalnızca Instagram açıkken gelen düz metin mesajlar kurtarılabilir. Günlük sadece bu cihazda saklanır."
                                        },
                                        @{
                                            @"header": @"Yedek",
                                            @"rows": @[
                                                [SCISetting buttonCellWithTitle:@"Ayarları dışa aktar" subtitle:@"Tüm SCInsta ayarlarını dosya olarak kaydet" icon:[SCISymbol symbolWithName:@"square.and.arrow.up"] action:^(void) { [SCISettingsBackup exportSettings]; }],
                                                [SCISetting buttonCellWithTitle:@"Ayarları içe aktar" subtitle:@"Ayarları yedek dosyasından geri yükle" icon:[SCISymbol symbolWithName:@"square.and.arrow.down"] action:^(void) { [SCISettingsBackup importSettings]; }]
                                            ]
                                        },
                                        @{
                                            @"header": @"Sahte konum",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Sahte konumu kullan" subtitle:@"Instagram'a gerçek konumun yerine seçtiğin koordinatları verir" defaultsKey:@"fake_location"],
                                                [SCISetting buttonCellWithTitle:@"Koordinatları ayarla" subtitle:@"Enlem ve boylam gir" icon:[SCISymbol symbolWithName:@"location"] action:^(void) { [SCIFakeLocation presentEditor]; }]
                                            ],
                                            @"footer": @"Yalnızca Instagram'ın gördüğü konum değişir. Konum etiketi ve yakındaki yerler bu koordinatlara göre çalışır."
                                        },
                                        @{
                                            @"header": @"Depolama",
                                            @"rows": @[
                                                [SCISetting buttonCellWithTitle:@"Depolama kullanımı" subtitle:@"Kasa, günlük ve önbellek boyutları" icon:[SCISymbol symbolWithName:@"internaldrive"] action:^(void) { [SCIStorageInfo presentSummaryAlert]; }]
                                            ]
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Otomatik kayıt, sohbet kilidi, analiz"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"eye.slash"]
                                        navSections:@[@{
                                            @"header": @"Otomatik kayıt",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Hikâyeleri otomatik kaydet" subtitle:@"İzlediğin hikâyeler medya kasasına kopyalanır" defaultsKey:@"autosave_stories"],
                                                [SCISetting switchCellWithTitle:@"Tek seferlik mesajları otomatik kaydet" subtitle:@"Açıp izlediğin tek seferlik ve tekrar izlenebilir DM fotoğraf ve videoları kasaya kopyalanır" defaultsKey:@"autosave_view_once"],
                                                [SCISetting buttonCellWithTitle:@"Kayıt geçmişini sıfırla" subtitle:@"Daha önce kaydedilenler tekrar izlenirse yeniden kaydedilir" icon:[SCISymbol symbolWithName:@"arrow.counterclockwise"] action:^(void) {
                                                    [SCIAutoSave resetHistory];
                                                    [SCIUtils showSuccessHUDWithDescription:@"Geçmiş sıfırlandı"];
                                                }]
                                            ],
                                            @"footer": @"Kayıtlar \"Kasa, sınırlar ve yedek\" sayfasındaki medya kasasına düşer. Yalnızca ekranda gerçekten gördüğün medya kaydedilir, Instagram'a ek istek gönderilmez. Başka birinin tek seferlik mesajını saklamadan önce onun gizliliğini düşün."
                                        },
                                        @{
                                            @"header": @"Sohbet kilidi",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Sohbet kilidini kullan" subtitle:@"Kilitli sohbetler Face ID / şifre olmadan açılmaz" defaultsKey:@"chat_lock"],
                                                [SCISetting switchCellWithTitle:@"Kilitli sohbetleri listeden gizle" subtitle:@"Kapalıyken satırlar bulanık görünür" defaultsKey:@"chat_lock_hide_rows"],
                                                [SCISetting buttonCellWithTitle:@"Kilitli sohbetleri yönet" subtitle:@"Listeyi gör, kilidi kaldır" icon:[SCISymbol symbolWithName:@"lock"] action:^(void) { [SCILockedChats presentManager]; }],
                                                [SCISetting buttonCellWithTitle:@"Kilitli sohbetleri göster" subtitle:@"Kimliğini doğrulayınca Instagram'dan çıkana kadar listede görünür" icon:[SCISymbol symbolWithName:@"eye"] action:^(void) { [SCILockedChats revealForThisSession]; }]
                                            ],
                                            @"footer": @"Bir sohbeti kilitlemek için sohbetin içinde üç parmakla yaklaşık 1 sn basılı tut (sohbette görünen bir düğme yoktur). Aynı hareket Mesajlar ekranında yöneticiyi açar. Sohbet kimliğiyle tanınır, yani ad değişse de kilit kalır. Instagram'ın iç yapısına bağlıdır; bir güncellemeden sonra çalışmayabilir. Kilit yalnızca bu cihazda geçerlidir ve uygulama değiştiricideki önizlemeyi gizlemez."
                                        },
                                        @{
                                            @"header": @"Profil",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Profil fotoğrafını büyüt" subtitle:@"Profil fotoğrafına basılı tut: tam ekran, yakınlaştırma, paylaş, kasaya kaydet. Açıkken aynı hareketteki hızlı kaydetme yerine bu açılır" defaultsKey:@"zoom_profile_photo"]
                                            ],
                                            @"footer": @"Yüksek çözünürlük için fotoğrafa basılı tuttuğun anda Instagram'a tek bir hesap sorgusu gönderilir."
                                        },
                                        @{
                                            @"header": @"Profile Analyzer",
                                            @"rows": @[
                                                [SCISetting buttonCellWithTitle:@"Analizi başlat" subtitle:@"Seni geri takip etmeyenler, yeni takipçiler, takibi bırakanlar" icon:[SCISymbol symbolWithName:@"person.2"] action:^(void) { [SCIProfileAnalyzer startAnalysisFromCurrentController]; }],
                                                [SCISetting buttonCellWithTitle:@"Son raporu aç" subtitle:@"Instagram'a istek göndermeden son analizi göster" icon:[SCISymbol symbolWithName:@"doc.text.magnifyingglass"] action:^(void) { [SCIProfileAnalyzer openLastReport]; }],
                                                [SCISetting buttonCellWithTitle:@"Analiz kayıtlarını sil" subtitle:@"Cihazdaki tüm anlık görüntüleri siler" icon:[SCISymbol symbolWithName:@"trash"] action:^(void) {
                                                    [SCIUtils showConfirmation:^(void) { [SCIProfileAnalyzer deleteStoredSnapshots]; } title:@"Analiz kayıtları silinsin mi?"];
                                                }]
                                            ],
                                            @"footer": @"Yalnızca butona basınca çalışır, arka planda hiçbir şey yapmaz. Listeler yavaş aralıklarla çekilir ve Instagram sınır koyarsa analiz 24 saat kapanır. Yine de her ek istek hesabının kısıtlanma riskini biraz artırır. Önceki analiz olmadan yeni ve ayrılan takipçiler gösterilemez."
                                        }]
                ],
                [SCISetting navigationCellWithTitle:@"Feature Flags (deneysel)"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"flag"]
                                        navSections:@[@{
                                            @"header": @"Feature Flags",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Feature Flags'i etkinleştir" subtitle:@"Instagram'ın deney ve yapılandırma yanıtlarını bu cihazda değiştirmeye izin verir" defaultsKey:@"ff_enabled" requiresRestart:YES],
                                                [SCISetting buttonCellWithTitle:@"Düzenleyiciyi aç" subtitle:@"Gözlemle, ara, zorla açık / kapalı yap" icon:[SCISymbol symbolWithName:@"slider.horizontal.3"] action:^(void) { [SCIFeatureFlagsViewController present]; }]
                                            ],
                                            @"footer": @"Yalnızca bu cihazda, Instagram'a hiçbir şey göndermeden uygulamanın aldığı yanıtı değiştirir. Hesabına ek bir risk getirmez ama yanlış bir ayar uygulamanın çökmesine ya da bozuk görünmesine yol açabilir. Üst üste üç kararsız açılışta tüm ayarlar otomatik silinir ve özellik kapanır. Adını bilmediğin bir şeyi değiştirme."
                                        }]
                ]
            ]
        },
        @{
            @"header": @"",
            @"rows": @[
                // [SCISetting navigationCellWithTitle:@"Experimental"
                //                            subtitle:@""
                //                                icon:[SCISymbol symbolWithName:@"testtube.2"]
                //                         navSections:@[@{
                //                             @"header": @"Warning",
                //                             @"footer": @"These features are unstable and cause the Instagram app to crash unexpectedly.\n\nUse at your own risk!"
                //                         },
                //                         @{
                //                             @"header": @"",
                //                             @"rows": @[

                //                             ]
                //                         }
                //                         ]
                // ],
                [SCISetting buttonCellWithTitle:@"Tanılama"
                                       subtitle:@"Hook'ların bu Instagram sürümünde çalışıp çalışmadığını gösterir"
                                           icon:[SCISymbol symbolWithName:@"stethoscope"]
                                         action:^(void) { [SCIHookHealthViewController present]; }
                ],
                [SCISetting navigationCellWithTitle:@"Hata ayıklama"
                                           subtitle:@""
                                               icon:[SCISymbol symbolWithName:@"ladybug"]
                                        navSections:@[@{
                                            @"header": @"FLEX",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"FLEX hareketini etkinleştir" subtitle:@"Ekranda 5 parmakla basılı tutarak FLEX gezginini açar" defaultsKey:@"flex_instagram"],
                                                [SCISetting switchCellWithTitle:@"Uygulama açılırken FLEX'i aç" subtitle:@"Uygulama açılırken FLEX gezginini otomatik açar" defaultsKey:@"flex_app_launch"],
                                                [SCISetting switchCellWithTitle:@"Uygulama öne gelince FLEX'i aç" subtitle:@"Uygulama öne gelince FLEX gezginini otomatik açar" defaultsKey:@"flex_app_start"]
                                            ]
                                        },
                                        @{
                                            @"header": @"SCInsta",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Ayarlara hızlı erişimi etkinleştir" subtitle:@"Ana sayfa sekmesine basılı tutarak SCInsta ayarlarını açar" defaultsKey:@"settings_shortcut" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Swift sınıf eşlemesini kapat" subtitle:@"Yeni Instagram sürümlerinde Swift'e taşınmış sınıflara bağlanmayı durdurur. Bir güncellemeden sonra çökme olursa açmayı dene" defaultsKey:@"disable_swift_class_aliases" requiresRestart:YES],
                                                [SCISetting switchCellWithTitle:@"Uygulama açılırken ayarları göster" subtitle:@"Uygulama açılırken SCInsta ayarlarını otomatik açar" defaultsKey:@"tweak_settings_app_launch"],
                                                [SCISetting buttonCellWithTitle:@"Karşılama durumunu sıfırla"
                                                                           subtitle:@""
                                                                               icon:nil
                                                                             action:^(void) { [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"SCInstaFirstRun"]; [SCIUtils showRestartConfirmation];}
                                                ],
                                            ]
                                        },
                                        @{
                                            @"header": @"Instagram",
                                            @"rows": @[
                                                [SCISetting switchCellWithTitle:@"Güvenli modu kapat" subtitle:@"Art arda çökmelerden sonra Instagram'ın ayarları sıfırlamasını engeller (riski sana ait)" defaultsKey:@"disable_safe_mode"]
                                            ]
                                        },
                                        @{
                                            @"header": @"_ Example",
                                            @"rows": @[
                                                [SCISetting staticCellWithTitle:@"Static Cell" subtitle:@"" icon:[SCISymbol symbolWithName:@"tablecells"]],
                                                [SCISetting switchCellWithTitle:@"Switch Cell" subtitle:@"Tap the switch" defaultsKey:@"test_switch_cell"],
                                                [SCISetting switchCellWithTitle:@"Switch Cell (Restart)" subtitle:@"Tap the switch" defaultsKey:@"test_switch_cell_restart" requiresRestart:YES],
                                                [SCISetting stepperCellWithTitle:@"Stepper cell" subtitle:@"I have %@%@" defaultsKey:@"test_stepper_cell" min:-10 max:1000 step:5.5 label:@"$" singularLabel:@"$"],
                                                [SCISetting linkCellWithTitle:@"Link Cell" subtitle:@"Using icon" icon:[SCISymbol symbolWithName:@"link" color:[UIColor systemTealColor] size:20.0] url:@"https://google.com"],
                                                [SCISetting linkCellWithTitle:@"Link Cell" subtitle:@"Using image" imageUrl:@"https://i.imgur.com/c9CbytZ.png" url:@"https://google.com"],
                                                [SCISetting buttonCellWithTitle:@"Button Cell"
                                                                           subtitle:@""
                                                                               icon:[SCISymbol symbolWithName:@"oval.inset.filled"]
                                                                             action:^(void) { [SCIUtils showConfirmation:^(void){}]; }
                                                ],
                                                [SCISetting menuCellWithTitle:@"Menu Cell" subtitle:@"Change the value on the right" menu:[self menus][@"test"]],
                                                [SCISetting navigationCellWithTitle:@"Navigation Cell"
                                                                           subtitle:@""
                                                                               icon:[SCISymbol symbolWithName:@"rectangle.stack"]
                                                                        navSections:@[@{
                                                                            @"header": @"",
                                                                            @"rows": @[]
                                                                        }]
                                                ]
                                            ],
                                            @"footer": @"_ Example"
                                        }
                                        ]
                ]
            ]
        },
        @{
            @"header": @"Emeği geçenler",
            @"rows": @[
                [SCISetting linkCellWithTitle:@"Geliştirici" subtitle:@"SoCuul" imageUrl:@"https://i.imgur.com/c9CbytZ.png" url:@"https://socuul.dev"],
                [SCISetting linkCellWithTitle:@"Kaynak kodu" subtitle:@"Eklentinin kaynak kodunu GitHub'da görüntüle" imageUrl:@"https://i.imgur.com/BBUNzeP.png" url:@"https://github.com/SoCuul/SCInsta"]
            ],
            @"footer": [NSString stringWithFormat:@"SCInsta %@\n\nInstagram v%@", SCIVersionString, [SCIUtils IGVersionString]]
        }
    ];
}


// MARK: - Title

///
/// This is the title displayed on the initial settings page view controller
///

+ (NSString *)title {
    return @"SCInsta Ayarları";
}


// MARK: - Menus

///
/// This returns a dictionary where each key corresponds to a certain menu that can be displayed.
/// Each "propertyList"  item is an NSDictionary containing the following items:
///
/// `"defaultsKey"`: The key to save the selected value under in NSUserDefaults
///
/// `"value"`: A unique string corresponding to the menu item which is selected
///
/// `"requiresRestart"`: (optional) Causes a popup to appear detailing you have to restart to use these features
///

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"

+ (NSDictionary *)menus {
    return @{
        @"reels_tap_control": [UIMenu menuWithChildren:@[
            [UICommand commandWithTitle:@"Varsayılan"
                                    image:nil
                                    action:@selector(menuChanged:)
                            propertyList:@{
                                @"defaultsKey": @"reels_tap_control",
                                @"value": @"default",
                                @"requiresRestart": @YES
                            }
            ],
            [UIMenu menuWithTitle:@""
                            image:nil
                        identifier:nil
                            options:UIMenuOptionsDisplayInline
                            children:@[
                                [UICommand commandWithTitle:@"Duraklat/Oynat"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"reels_tap_control",
                                                    @"value": @"pause",
                                                    @"requiresRestart": @YES
                                                }
                                ],
                                [UICommand commandWithTitle:@"Sessize al/Sesi aç"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"reels_tap_control",
                                                    @"value": @"mute",
                                                    @"requiresRestart": @YES
                                                }
                                ]
                            ]
            ]
        ]],

        @"nav_icon_ordering": [UIMenu menuWithChildren:@[
            [UICommand commandWithTitle:@"Varsayılan"
                                    image:nil
                                    action:@selector(menuChanged:)
                            propertyList:@{
                                @"defaultsKey": @"nav_icon_ordering",
                                @"value": @"default",
                                @"requiresRestart": @YES
                            }
            ],
            [UIMenu menuWithTitle:@""
                            image:nil
                        identifier:nil
                            options:UIMenuOptionsDisplayInline
                            children:@[
                                [UICommand commandWithTitle:@"Klasik"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"nav_icon_ordering",
                                                    @"value": @"classic",
                                                    @"requiresRestart": @YES
                                                }
                                ],
                                [UICommand commandWithTitle:@"Standart"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"nav_icon_ordering",
                                                    @"value": @"standard",
                                                    @"requiresRestart": @YES
                                                }
                                ],
                                [UICommand commandWithTitle:@"Alternatif"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"nav_icon_ordering",
                                                    @"value": @"alternate",
                                                    @"requiresRestart": @YES
                                                }
                                ]
                            ]
            ]
        ]],
        @"swipe_nav_tabs": [UIMenu menuWithChildren:@[
            [UICommand commandWithTitle:@"Varsayılan"
                                    image:nil
                                    action:@selector(menuChanged:)
                            propertyList:@{
                                @"defaultsKey": @"swipe_nav_tabs",
                                @"value": @"default",
                                @"requiresRestart": @YES
                            }
            ],
            [UIMenu menuWithTitle:@""
                            image:nil
                        identifier:nil
                            options:UIMenuOptionsDisplayInline
                            children:@[
                                [UICommand commandWithTitle:@"Açık"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"swipe_nav_tabs",
                                                    @"value": @"enabled",
                                                    @"requiresRestart": @YES
                                                }
                                ],
                                [UICommand commandWithTitle:@"Kapalı"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"swipe_nav_tabs",
                                                    @"value": @"disabled",
                                                    @"requiresRestart": @YES
                                                }
                                ]
                            ]
            ]
        ]],

        @"test": [UIMenu menuWithChildren:@[
            [UIMenu menuWithTitle:@""
                            image:nil
                        identifier:nil
                            options:UIMenuOptionsDisplayInline
                            children:@[
                                [UICommand commandWithTitle:@"ABC"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"test_menu_cell",
                                                    @"value": @"abc"
                                                }
                                ],
                                [UICommand commandWithTitle:@"123"
                                                        image:nil
                                                        action:@selector(menuChanged:)
                                                propertyList:@{
                                                    @"defaultsKey": @"test_menu_cell",
                                                    @"value": @"123"
                                                }
                                ]
                            ]
            ],
            [UICommand commandWithTitle:@"Yeniden başlatma gerekir"
                                  image:nil
                                 action:@selector(menuChanged:)
                           propertyList:@{
                               @"defaultsKey": @"test_menu_cell",
                               @"value": @"requires_restart",
                               @"requiresRestart": @YES
                           }
            ],
        ]]
    };
}

#pragma clang diagnostic pop

@end
