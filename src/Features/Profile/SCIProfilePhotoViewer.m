#import "SCIProfilePhotoViewer.h"
#import "SCIAPIClient.h"
#import "../SCIRuntimeHelpers.h"
#import "../Vault/SCIVault.h"
#import "../../Utils.h"
#import "../../InstagramHeaders.h"

@interface SCIProfilePhotoViewer ()
@property (nonatomic, copy) NSURL *thumbnailURL;
@property (nonatomic, copy, nullable) NSString *userPK;
@property (nonatomic, copy, nullable) NSString *username;

@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *infoLabel;
@property (nonatomic, strong) UIButton *shareButton;
@property (nonatomic, strong) UIButton *vaultButton;

@property (nonatomic, copy, nullable) NSData *imageData;
@property (nonatomic, copy, nullable) NSString *fileExtension;
@property (nonatomic) BOOL highResolutionLoaded;
@end

@implementation SCIProfilePhotoViewer

+ (void)presentWithThumbnailURL:(NSURL *)thumbnailURL userPK:(NSString *)userPK username:(NSString *)username {
    if (!thumbnailURL) return;

    SCIProfilePhotoViewer *viewer = [[SCIProfilePhotoViewer alloc] init];
    viewer.thumbnailURL = thumbnailURL;
    viewer.userPK = userPK;
    viewer.username = username;
    viewer.modalPresentationStyle = UIModalPresentationFullScreen;
    viewer.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;

    [topMostController() presentViewController:viewer animated:YES completion:nil];
}

// MARK: - Layout

- (UIButton *)pillButtonWithTitle:(NSString *)title symbol:(NSString *)symbol action:(SEL)action {
    UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
    configuration.title = title;
    configuration.image = [UIImage systemImageNamed:symbol];
    configuration.imagePadding = 6;
    configuration.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    configuration.baseBackgroundColor = [UIColor colorWithWhite:1.0 alpha:0.18];
    configuration.baseForegroundColor = [UIColor whiteColor];

    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    button.enabled = NO;
    return button;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor blackColor];

    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.delegate = self;
    self.scrollView.minimumZoomScale = 1.0;
    self.scrollView.maximumZoomScale = 5.0;
    self.scrollView.showsHorizontalScrollIndicator = NO;
    self.scrollView.showsVerticalScrollIndicator = NO;
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.scrollView];

    self.imageView = [[UIImageView alloc] init];
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [self.scrollView addSubview:self.imageView];

    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    [self.scrollView addGestureRecognizer:doubleTap];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.color = [UIColor whiteColor];
    [self.view addSubview:self.spinner];

    // Top: close button and the name
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    close.tintColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    [close setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30] forImageInState:UIControlStateNormal];
    [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    UILabel *name = [[UILabel alloc] init];
    name.translatesAutoresizingMaskIntoConstraints = NO;
    name.text = self.username.length > 0 ? [@"@" stringByAppendingString:self.username] : @"";
    name.textColor = [UIColor whiteColor];
    name.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [self.view addSubview:name];

    // Bottom: resolution line and the two actions
    self.infoLabel = [[UILabel alloc] init];
    self.infoLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.infoLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.7];
    self.infoLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.infoLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:self.infoLabel];

    self.shareButton = [self pillButtonWithTitle:@"Paylaş" symbol:@"square.and.arrow.up" action:@selector(shareTapped:)];
    self.vaultButton = [self pillButtonWithTitle:@"Kasaya kaydet" symbol:@"lock.shield" action:@selector(vaultTapped)];

    UIStackView *actions = [[UIStackView alloc] initWithArrangedSubviews:@[self.shareButton, self.vaultButton]];
    actions.translatesAutoresizingMaskIntoConstraints = NO;
    actions.axis = UILayoutConstraintAxisHorizontal;
    actions.spacing = 12;
    [self.view addSubview:actions];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;

    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],

        [close.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [close.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [name.centerYAnchor constraintEqualToAnchor:close.centerYAnchor],
        [name.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],

        [actions.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [actions.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-20],
        [self.infoLabel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.infoLabel.bottomAnchor constraintEqualToAnchor:actions.topAnchor constant:-12],
    ]];

    [self.spinner startAnimating];
    [self loadThumbnail];
    [self loadHighResolution];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    // Keep the picture centred and fitted while the zoom is at its minimum
    if (self.scrollView.zoomScale <= 1.0) {
        self.imageView.frame = self.scrollView.bounds;
        self.scrollView.contentSize = self.scrollView.bounds.size;
    }
}

// MARK: - Loading

+ (NSURLSession *)session {
    static NSURLSession *session;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.timeoutIntervalForRequest = 20;
        session = [NSURLSession sessionWithConfiguration:configuration];
    });
    return session;
}

- (void)loadThumbnail {
    [self fetchImageFromURL:self.thumbnailURL highResolution:NO];
}

- (void)loadHighResolution {
    if (self.userPK.length == 0) return;

    NSString *path = [NSString stringWithFormat:@"users/%@/info/", self.userPK];

    __weak typeof(self) weakSelf = self;
    [SCIAPIClient getPath:path completion:^(NSInteger status, NSDictionary *json) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf || status != 200) return;

        NSDictionary *user = [json[@"user"] isKindOfClass:[NSDictionary class]] ? json[@"user"] : nil;
        NSURL *url = [strongSelf bestPictureURLFromUser:user];

        if (url) {
            [strongSelf fetchImageFromURL:url highResolution:YES];
        }
        else {
            [strongSelf finishLoadingWithNote:nil];
        }
    }];
}

- (NSURL *)bestPictureURLFromUser:(NSDictionary *)user {
    if (!user) return nil;

    NSString *best = nil;

    NSDictionary *info = [user[@"hd_profile_pic_url_info"] isKindOfClass:[NSDictionary class]] ? user[@"hd_profile_pic_url_info"] : nil;
    if ([info[@"url"] isKindOfClass:[NSString class]]) best = info[@"url"];

    // The versions list can hold a larger one
    NSArray *versions = [user[@"hd_profile_pic_versions"] isKindOfClass:[NSArray class]] ? user[@"hd_profile_pic_versions"] : nil;
    double bestWidth = [info[@"width"] doubleValue];

    for (id version in versions) {
        if (![version isKindOfClass:[NSDictionary class]]) continue;

        double width = [version[@"width"] doubleValue];
        NSString *candidate = [version[@"url"] isKindOfClass:[NSString class]] ? version[@"url"] : nil;

        if (candidate && width > bestWidth) {
            best = candidate;
            bestWidth = width;
        }
    }

    if (!best && [user[@"profile_pic_url"] isKindOfClass:[NSString class]]) best = user[@"profile_pic_url"];

    return best ? [NSURL URLWithString:best] : nil;
}

- (void)fetchImageFromURL:(NSURL *)url highResolution:(BOOL)highResolution {
    __weak typeof(self) weakSelf = self;

    [[[SCIProfilePhotoViewer session] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        UIImage *image = (status == 200 && data.length > 0) ? [UIImage imageWithData:data] : nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;

            if (!image) {
                if (highResolution) [strongSelf finishLoadingWithNote:@"Yüksek çözünürlük alınamadı"];
                else if (!strongSelf.imageData) [strongSelf finishLoadingWithNote:@"Fotoğraf yüklenemedi"];
                return;
            }

            // A late small picture must never replace the large one
            if (!highResolution && strongSelf.highResolutionLoaded) return;

            strongSelf.imageData = data;
            strongSelf.fileExtension = [strongSelf extensionForURL:url];
            strongSelf.imageView.image = image;
            strongSelf.highResolutionLoaded = highResolution;

            NSString *size = [NSString stringWithFormat:@"%.0f × %.0f", image.size.width * image.scale, image.size.height * image.scale];
            [strongSelf finishLoadingWithNote:(highResolution ? [NSString stringWithFormat:@"Yüksek çözünürlük · %@", size] : [NSString stringWithFormat:@"Küçük sürüm · %@", size])];
        });
    }] resume];
}

- (NSString *)extensionForURL:(NSURL *)url {
    NSString *extension = url.path.pathExtension.lowercaseString;
    NSSet *known = [NSSet setWithArray:@[@"jpg", @"jpeg", @"png", @"webp", @"heic"]];
    return [known containsObject:extension] ? extension : @"jpg";
}

- (void)finishLoadingWithNote:(NSString *)note {
    if (self.imageData) {
        [self.spinner stopAnimating];
        self.shareButton.enabled = YES;
        self.vaultButton.enabled = YES;
    }
    else if (note) {
        [self.spinner stopAnimating];
    }

    if (note) self.infoLabel.text = note;
}

// MARK: - Zoom

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.imageView;
}

- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    // Centre the picture while it is smaller than the screen
    CGSize bounds = scrollView.bounds.size;
    CGSize content = scrollView.contentSize;

    CGFloat horizontal = MAX((bounds.width - content.width) / 2, 0);
    CGFloat vertical = MAX((bounds.height - content.height) / 2, 0);
    scrollView.contentInset = UIEdgeInsetsMake(vertical, horizontal, vertical, horizontal);
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)tap {
    if (self.scrollView.zoomScale > 1.0) {
        [self.scrollView setZoomScale:1.0 animated:YES];
        return;
    }

    CGPoint point = [tap locationInView:self.imageView];
    CGFloat scale = 2.5;
    CGSize size = CGSizeMake(self.scrollView.bounds.size.width / scale, self.scrollView.bounds.size.height / scale);

    [self.scrollView zoomToRect:CGRectMake(point.x - size.width / 2, point.y - size.height / 2, size.width, size.height) animated:YES];
}

// MARK: - Actions

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

// Writes the picture to a temporary file with a readable name
- (NSURL *)temporaryFileURL {
    if (!self.imageData) return nil;

    NSString *base = self.username.length > 0 ? self.username : @"profil";
    NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
    [allowed addCharactersInString:@"._-"];

    NSString *safeBase = [[[base componentsSeparatedByCharactersInSet:[allowed invertedSet]] componentsJoinedByString:@""] copy];
    if (safeBase.length == 0) safeBase = @"profil";

    NSString *name = [NSString stringWithFormat:@"%@-%.0f.%@", safeBase, [[NSDate date] timeIntervalSince1970], self.fileExtension ?: @"jpg"];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];

    return [self.imageData writeToURL:url options:NSDataWritingAtomic error:nil] ? url : nil;
}

- (void)shareTapped:(UIButton *)sender {
    NSURL *file = [self temporaryFileURL];
    if (!file) return;

    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
    sheet.popoverPresentationController.sourceView = sender;
    sheet.popoverPresentationController.sourceRect = sender.bounds;

    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)vaultTapped {
    NSURL *file = [self temporaryFileURL];
    if (!file) return;

    NSError *error = nil;
    NSURL *stored = [SCIVault addFileAtURL:file error:&error];

    if (stored) {
        [SCIUtils showSuccessHUDWithDescription:@"Kasaya kaydedildi"];
    }
    else {
        [SCIUtils showErrorHUDWithDescription:@"Kasaya kaydedilemedi"];
    }
}

@end
