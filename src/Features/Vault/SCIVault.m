#import <LocalAuthentication/LocalAuthentication.h>
#import <AVFoundation/AVFoundation.h>

#import "SCIVault.h"
#import "../../Utils.h"
#import "../../InstagramHeaders.h"

// MARK: - Storage + auth

@implementation SCIVault

+ (NSURL *)directory {
    static NSURL *dir;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURL *docs = [[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
        dir = [docs URLByAppendingPathComponent:@"SCInstaVault" isDirectory:YES];

        NSError *error;
        [[NSFileManager defaultManager] createDirectoryAtURL:dir
                                 withIntermediateDirectories:YES
                                                  attributes:@{ NSFileProtectionKey: NSFileProtectionComplete }
                                                       error:&error];
        if (error) NSLog(@"[SCInsta] Vault: could not create directory: %@", error);
    });
    return dir;
}

+ (NSURL *)addFileAtURL:(NSURL *)sourceURL error:(NSError **)error {
    NSString *ext = sourceURL.pathExtension.length ? sourceURL.pathExtension : @"jpg";

    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];

    // Timestamp keeps the vault sorted by save time, short UUID suffix avoids collisions
    NSString *name = [NSString stringWithFormat:@"%@-%@.%@", [formatter stringFromDate:[NSDate date]], [[NSUUID UUID].UUIDString substringToIndex:6], ext];
    NSURL *destination = [[self directory] URLByAppendingPathComponent:name];

    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *moveError;
    if (![fm moveItemAtURL:sourceURL toURL:destination error:&moveError]) {
        // Fall back to copy (e.g. if the source is on another volume)
        if (![fm copyItemAtURL:sourceURL toURL:destination error:&moveError]) {
            if (error) *error = moveError;
            return nil;
        }
    }

    [fm setAttributes:@{ NSFileProtectionKey: NSFileProtectionComplete } ofItemAtPath:destination.path error:nil];
    return destination;
}

+ (NSArray<NSURL *> *)items {
    NSArray<NSURL *> *urls = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:[self directory]
                                                           includingPropertiesForKeys:@[NSURLCreationDateKey]
                                                                              options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                                error:nil];
    // File names start with a timestamp, so a reverse name sort is newest first
    return [urls sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        return [b.lastPathComponent compare:a.lastPathComponent];
    }];
}

+ (BOOL)removeItemAtURL:(NSURL *)url {
    return [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
}

+ (void)removeAll {
    for (NSURL *url in [self items]) [self removeItemAtURL:url];
}

+ (BOOL)isVideoURL:(NSURL *)url {
    NSString *ext = url.pathExtension.lowercaseString;
    return [@[@"mp4", @"mov", @"m4v"] containsObject:ext];
}

+ (void)authenticateThen:(void (^)(void))granted {
    if (![SCIUtils getBoolPref:@"vault_require_auth"]) {
        granted();
        return;
    }

    LAContext *context = [[LAContext alloc] init];
    NSError *policyError;

    // Biometrics with device-passcode fallback
    if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&policyError]) {
        NSLog(@"[SCInsta] Vault: authentication unavailable: %@", policyError);
        [SCIUtils showErrorHUDWithDescription:@"Kasayı kullanmak için cihaz şifresi belirle veya \"Face ID / şifre iste\" ayarını kapat"];
        return;
    }

    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
            localizedReason:@"SCInsta medya kasanın kilidini aç"
                      reply:^(BOOL success, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (success) {
                granted();
            }
            else if (error.code != LAErrorUserCancel && error.code != LAErrorSystemCancel && error.code != LAErrorAppCancel) {
                [SCIUtils showErrorHUDWithDescription:@"Doğrulama başarısız"];
            }
        });
    }];
}

+ (void)openFromCurrentController {
    [self authenticateThen:^{
        UIViewController *top = topMostController();
        SCIVaultViewController *vault = [[SCIVaultViewController alloc] init];

        if (top.navigationController) {
            [top.navigationController pushViewController:vault animated:YES];
        }
        else {
            [top presentViewController:[[UINavigationController alloc] initWithRootViewController:vault] animated:YES completion:nil];
        }
    }];
}

@end


// MARK: - Grid cell

@interface SCIVaultCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIImageView *videoBadge;
@property (nonatomic, copy) NSString *representedPath;
@end

@implementation SCIVaultCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor secondarySystemBackgroundColor];
        self.contentView.clipsToBounds = YES;

        self.imageView = [[UIImageView alloc] initWithFrame:self.contentView.bounds];
        self.imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.imageView.contentMode = UIViewContentModeScaleAspectFill;
        self.imageView.clipsToBounds = YES;
        [self.contentView addSubview:self.imageView];

        self.videoBadge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.circle.fill"]];
        self.videoBadge.tintColor = [UIColor whiteColor];
        self.videoBadge.frame = CGRectMake(6, 6, 22, 22);
        self.videoBadge.hidden = YES;
        [self.contentView addSubview:self.videoBadge];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.imageView.image = nil;
    self.videoBadge.hidden = YES;
    self.representedPath = nil;
}

@end


// MARK: - Vault view controller

@interface SCIVaultViewController ()
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, copy) NSArray<NSURL *> *items;
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *thumbCache;
@end

@implementation SCIVaultViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Medya Kasası";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.thumbCache = [[NSCache alloc] init];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 2;
    layout.minimumLineSpacing = 2;

    self.collectionView = [[UICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:layout];
    self.collectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.collectionView.backgroundColor = [UIColor systemBackgroundColor];
    self.collectionView.dataSource = self;
    self.collectionView.delegate = self;
    [self.collectionView registerClass:[SCIVaultCell class] forCellWithReuseIdentifier:@"cell"];
    [self.view addSubview:self.collectionView];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 32, 0)];
    self.emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textColor = [UIColor secondaryLabelColor];
    self.emptyLabel.text = @"Kasa boş.\n\nKasa ayarlarında \"İndirilenleri kasaya kaydet\"i aç, sonra bir gönderi, reel veya hikâyeye uzun basarak buraya indir.";
    [self.view addSubview:self.emptyLabel];

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Tümünü sil"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(deleteAllTapped)];
    [self reload];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];

    UICollectionViewFlowLayout *layout = (UICollectionViewFlowLayout *)self.collectionView.collectionViewLayout;
    CGFloat columns = 3;
    CGFloat side = floor((self.collectionView.bounds.size.width - (columns - 1) * layout.minimumInteritemSpacing) / columns);
    if (side > 0 && layout.itemSize.width != side) {
        layout.itemSize = CGSizeMake(side, side);
        [layout invalidateLayout];
    }
}

- (void)reload {
    self.items = [SCIVault items];
    self.emptyLabel.hidden = self.items.count > 0;
    self.navigationItem.rightBarButtonItem.enabled = self.items.count > 0;
    [self.collectionView reloadData];
}

- (void)deleteAllTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Kasadaki her şey silinsin mi?"
                                                                   message:@"Bu işlem geri alınamaz."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"İptal" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tümünü sil" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SCIVault removeAll];
        [self reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

// MARK: Thumbnails

- (void)loadThumbnailForURL:(NSURL *)url intoCell:(SCIVaultCell *)cell {
    NSString *path = url.path;
    UIImage *cached = [self.thumbCache objectForKey:path];
    if (cached) {
        cell.imageView.image = cached;
        return;
    }

    BOOL isVideo = [SCIVault isVideoURL:url];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *thumb = nil;

        if (isVideo) {
            AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:[AVURLAsset URLAssetWithURL:url options:nil]];
            generator.appliesPreferredTrackTransform = YES;
            generator.maximumSize = CGSizeMake(400, 400);
            CGImageRef cgImage = [generator copyCGImageAtTime:CMTimeMake(0, 1) actualTime:NULL error:NULL];
            if (cgImage) {
                thumb = [UIImage imageWithCGImage:cgImage];
                CGImageRelease(cgImage);
            }
        }
        else {
            UIImage *full = [UIImage imageWithContentsOfFile:path];
            if (full) {
                CGFloat target = 400.0;
                CGFloat scale = MIN(1.0, target / MAX(full.size.width, full.size.height));
                CGSize size = CGSizeMake(full.size.width * scale, full.size.height * scale);

                UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
                format.scale = 1.0;
                thumb = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                    [full drawInRect:CGRectMake(0, 0, size.width, size.height)];
                }];
            }
        }

        if (!thumb) return;
        [self.thumbCache setObject:thumb forKey:path];

        dispatch_async(dispatch_get_main_queue(), ^{
            if ([cell.representedPath isEqualToString:path]) {
                cell.imageView.image = thumb;
            }
        });
    });
}

// MARK: UICollectionViewDataSource

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.items.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    SCIVaultCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"cell" forIndexPath:indexPath];
    NSURL *url = self.items[indexPath.item];

    cell.representedPath = url.path;
    cell.videoBadge.hidden = ![SCIVault isVideoURL:url];
    [self loadThumbnailForURL:url intoCell:cell];

    return cell;
}

// MARK: UICollectionViewDelegate

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    QLPreviewController *preview = [[QLPreviewController alloc] init];
    preview.dataSource = self;
    preview.currentPreviewItemIndex = indexPath.item;
    [self presentViewController:preview animated:YES completion:nil];
}

- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)collectionView
    contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)indexPath
                                         point:(CGPoint)point
{
    NSURL *url = self.items[indexPath.item];

    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        UIAction *shareAction = [UIAction actionWithTitle:@"Paylaş / Fotoğraflara kaydet" image:[UIImage systemImageNamed:@"square.and.arrow.up"] identifier:nil handler:^(UIAction *action) {
            [SCIUtils showShareVC:url];
        }];

        UIAction *deleteAction = [UIAction actionWithTitle:@"Sil" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *action) {
            [SCIVault removeItemAtURL:url];
            [self reload];
        }];
        deleteAction.attributes = UIMenuElementAttributesDestructive;

        return [UIMenu menuWithChildren:@[shareAction, deleteAction]];
    }];
}

// MARK: QLPreviewControllerDataSource

- (NSInteger)numberOfPreviewItemsInPreviewController:(QLPreviewController *)controller {
    return self.items.count;
}

- (id<QLPreviewItem>)previewController:(QLPreviewController *)controller previewItemAtIndex:(NSInteger)index {
    return self.items[index];
}

@end
