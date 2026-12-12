#import "SCIFeatureFlags.h"
#import "../../Utils.h"
#import "../../InstagramHeaders.h"

// Editor for Feature Flags.
//
// Sections (when not searching):
//   Kontrol        observation switch, binary scan, add by hand, reset
//   Aktif          the overrides that are set right now
//   Gözlenen       experiments and parameters the app asked for while observing
//   Taranan        experiment-like names found inside the app binaries
// Searching filters all of the lists at once.

static const NSUInteger kMaxScannedRows = 400;

@interface SCIFeatureFlagsViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;
@property (nonatomic, copy) NSArray<NSString *> *scanned;
@property (nonatomic, copy) NSString *filter;
@property (nonatomic, strong) NSTimer *refreshTimer;
@property (nonatomic) NSUInteger lastObservedCount;
@property (nonatomic) BOOL scanning;
@end

@implementation SCIFeatureFlagsViewController

+ (void)present {
    UIViewController *top = topMostController();
    SCIFeatureFlagsViewController *editor = [[SCIFeatureFlagsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];

    if (top.navigationController) {
        [top.navigationController pushViewController:editor animated:YES];
    }
    else {
        [top presentViewController:[[UINavigationController alloc] initWithRootViewController:editor] animated:YES completion:nil];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Feature Flags";
    self.filter = @"";
    self.scanned = @[];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Ad veya parametre kimliği ara";
    self.searchController.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(pulledToRefresh) forControlEvents:UIControlEventValueChanged];

    [self rebuild];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];

    // While observing, new names appear on their own
    self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(timerTick) userInfo:nil repeats:YES];
    [self rebuild];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];

    [self.refreshTimer invalidate];
    self.refreshTimer = nil;
}

- (void)pulledToRefresh {
    [self rebuild];
    [self.refreshControl endRefreshing];
}

- (void)timerTick {
    if (![SCIFeatureFlags observing]) return;
    if (self.presentedViewController) return;

    NSUInteger count = [SCIFeatureFlags observedExperiments].count + [SCIFeatureFlags observedParams].count;
    if (count != self.lastObservedCount) {
        [self rebuild];
    }
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    self.filter = [searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    [self rebuild];
}

// MARK: - Data

+ (NSString *)describeOverride:(SCIFlagOverride)override {
    switch (override) {
        case SCIFlagOverrideOn: return @"Zorla açık";
        case SCIFlagOverrideOff: return @"Zorla kapalı";
        default: return @"Varsayılan";
    }
}

- (BOOL)matches:(NSString *)text {
    return self.filter.length == 0 || [text.lowercaseString containsString:self.filter.lowercaseString];
}

- (void)rebuild {
    BOOL searching = self.filter.length > 0;
    NSMutableArray<NSDictionary *> *sections = [NSMutableArray array];

    // Control
    if (!searching) {
        NSString *footer = [SCIFeatureFlags isEnabled]
            ? @"Gözlem açıkken uygulama hangi deneyleri ve parametreleri sorduğunu burada listeler; bir şeyi gördükten sonra ona dokunup zorla açık / kapalı yapabilirsin. Değişiklikler uygulama yeniden başlatılınca tam etki eder."
            : @"Feature Flags şu an kapalı. Ayarlardan ana şalteri açıp Instagram'ı yeniden başlat; o zamana kadar bu sayfa hiçbir şeyi etkilemez.";

        [sections addObject:@{
            @"title": @"Kontrol",
            @"footer": footer,
            @"rows": @[
                @{@"k": @"observe"},
                @{@"k": @"scan"},
                @{@"k": @"addExperiment"},
                @{@"k": @"addParam"},
                @{@"k": @"reset"}
            ]
        }];
    }

    // Active overrides
    NSMutableArray<NSDictionary *> *active = [NSMutableArray array];

    NSDictionary<NSString *, NSNumber *> *experimentOverrides = [SCIFeatureFlags experimentOverrides];
    for (NSString *name in [experimentOverrides.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (![self matches:name]) continue;
        [active addObject:@{@"k": @"experiment", @"name": name, @"active": @YES}];
    }

    NSDictionary<NSString *, NSDictionary *> *paramOverrides = [SCIFeatureFlags paramOverrides];
    for (NSString *identifier in [paramOverrides.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (![self matches:identifier]) continue;
        [active addObject:@{@"k": @"param", @"id": identifier, @"active": @YES}];
    }

    if (active.count > 0) {
        [sections addObject:@{@"title": @"Aktif geçersiz kılmalar", @"rows": active}];
    }

    // Observed experiments
    NSMutableArray<NSDictionary *> *experimentRows = [NSMutableArray array];
    NSMutableSet<NSString *> *seenNames = [NSMutableSet set];

    NSArray<SCIFlagExperiment *> *observedExperiments = [SCIFeatureFlags observedExperiments];
    for (SCIFlagExperiment *experiment in observedExperiments) {
        [seenNames addObject:experiment.name];
        if (![self matches:experiment.name]) continue;
        [experimentRows addObject:@{@"k": @"experiment", @"name": experiment.name, @"group": experiment.group ?: @"—", @"hits": @(experiment.hits)}];
    }

    if (experimentRows.count > 0) {
        [sections addObject:@{@"title": [NSString stringWithFormat:@"Gözlenen deneyler (%lu)", (unsigned long)experimentRows.count], @"rows": experimentRows}];
    }

    // Observed parameters
    NSMutableArray<NSDictionary *> *paramRows = [NSMutableArray array];

    NSArray<SCIFlagParam *> *observedParams = [SCIFeatureFlags observedParams];
    for (SCIFlagParam *param in observedParams) {
        NSString *identifier = [NSString stringWithFormat:@"%llu", param.paramID];
        if (![self matches:identifier] && ![self matches:param.type]) continue;
        [paramRows addObject:@{@"k": @"param", @"id": identifier, @"type": param.type, @"default": param.defaultValue ?: @"", @"hits": @(param.hits)}];
    }

    // A long list is only worth showing when there is something to look at
    NSUInteger paramLimit = searching ? 300 : 150;
    NSUInteger paramTotal = paramRows.count;
    if (paramRows.count > paramLimit) {
        [paramRows removeObjectsInRange:NSMakeRange(paramLimit, paramRows.count - paramLimit)];
    }

    if (paramRows.count > 0) {
        NSString *title = paramTotal > paramRows.count
            ? [NSString stringWithFormat:@"Gözlenen parametreler (%lu / %lu)", (unsigned long)paramRows.count, (unsigned long)paramTotal]
            : [NSString stringWithFormat:@"Gözlenen parametreler (%lu)", (unsigned long)paramRows.count];

        [sections addObject:@{
            @"title": title,
            @"footer": @"Parametrelerin adı yoktur, yalnızca kimliği görünür. Sık okunanlar üstte. Bir parametreyi değiştirmeden önce neye yaradığını bilmen gerekir.",
            @"rows": paramRows
        }];
    }

    // Names from the binaries
    NSMutableArray<NSDictionary *> *scannedRows = [NSMutableArray array];
    NSUInteger scannedTotal = 0;

    for (NSString *name in self.scanned) {
        if ([seenNames containsObject:name]) continue;
        if (![self matches:name]) continue;

        scannedTotal++;
        if (scannedRows.count < kMaxScannedRows) {
            [scannedRows addObject:@{@"k": @"experiment", @"name": name, @"scanned": @YES}];
        }
    }

    if (scannedRows.count > 0) {
        NSString *title = scannedTotal > scannedRows.count
            ? [NSString stringWithFormat:@"Uygulamada bulunan adlar (%lu / %lu)", (unsigned long)scannedRows.count, (unsigned long)scannedTotal]
            : [NSString stringWithFormat:@"Uygulamada bulunan adlar (%lu)", (unsigned long)scannedRows.count];

        [sections addObject:@{
            @"title": title,
            @"footer": scannedTotal > scannedRows.count ? @"Hepsini görmek için arama yap." : @"Bu adların hepsi gerçek bir deneye ait olmayabilir; bir şey değişmezse varsayılana döndür.",
            @"rows": scannedRows
        }];
    }

    self.lastObservedCount = observedExperiments.count + observedParams.count;
    self.sections = sections;
    [self.tableView reloadData];
}

// MARK: - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.sections[section][@"rows"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section][@"title"];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.sections[section][@"footer"];
}

- (void)observeChanged:(UISwitch *)sender {
    [SCIFeatureFlags setObserving:sender.isOn];

    if (sender.isOn && ![SCIFeatureFlags isEnabled]) {
        [SCIUtils showErrorHUDWithDescription:@"Önce ayarlardan Feature Flags'i açıp uygulamayı yeniden başlat"];
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    NSString *kind = row[@"k"];

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.numberOfLines = 2;

    if ([kind isEqualToString:@"observe"]) {
        cell.textLabel.text = @"Gözlemle";
        cell.detailTextLabel.text = @"Uygulamanın sorduğu deney ve parametreleri kaydet";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = [SCIFeatureFlags observing];
        [toggle addTarget:self action:@selector(observeChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    }
    else if ([kind isEqualToString:@"scan"]) {
        cell.textLabel.text = self.scanning ? @"Taranıyor…" : @"Uygulamadaki adları tara";
        cell.detailTextLabel.text = self.scanned.count > 0 ? [NSString stringWithFormat:@"%lu ad bulundu", (unsigned long)self.scanned.count] : @"Instagram dosyalarında deney adlarını arar";
        cell.textLabel.textColor = self.view.tintColor;
    }
    else if ([kind isEqualToString:@"addExperiment"]) {
        cell.textLabel.text = @"Deney adı ekle";
        cell.detailTextLabel.text = @"Adın bir parçasını yaz; içeren tüm deneyleri etkiler";
        cell.textLabel.textColor = self.view.tintColor;
    }
    else if ([kind isEqualToString:@"addParam"]) {
        cell.textLabel.text = @"Parametre kimliği ekle";
        cell.detailTextLabel.text = @"Yalnızca doğru / yanlış değerler için";
        cell.textLabel.textColor = self.view.tintColor;
    }
    else if ([kind isEqualToString:@"reset"]) {
        cell.textLabel.text = @"Hepsini varsayılana döndür";
        cell.detailTextLabel.text = @"Tüm geçersiz kılmaları siler";
        cell.textLabel.textColor = [UIColor systemRedColor];
    }
    else if ([kind isEqualToString:@"experiment"]) {
        NSString *name = row[@"name"];
        SCIFlagOverride override = [SCIFeatureFlags overrideForExperiment:name];

        cell.textLabel.text = name;
        cell.textLabel.numberOfLines = 2;
        cell.textLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];

        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        if (override != SCIFlagOverrideDefault) [parts addObject:[SCIFeatureFlagsViewController describeOverride:override]];
        if (row[@"group"]) [parts addObject:[NSString stringWithFormat:@"grup: %@", row[@"group"]]];
        if (row[@"hits"]) [parts addObject:[NSString stringWithFormat:@"%@ okuma", row[@"hits"]]];
        if (parts.count == 0) [parts addObject:@"Varsayılan"];

        cell.detailTextLabel.text = [parts componentsJoinedByString:@" · "];
        if (override == SCIFlagOverrideOn) cell.detailTextLabel.textColor = [UIColor systemGreenColor];
        if (override == SCIFlagOverrideOff) cell.detailTextLabel.textColor = [UIColor systemOrangeColor];
    }
    else if ([kind isEqualToString:@"param"]) {
        unsigned long long paramID = strtoull([row[@"id"] UTF8String], NULL, 10);
        NSDictionary *override = [SCIFeatureFlags paramOverrideForParam:paramID];

        cell.textLabel.text = [NSString stringWithFormat:@"%llu", paramID];
        cell.textLabel.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];

        NSString *type = row[@"type"] ?: override[@"t"] ?: @"?";
        NSMutableArray<NSString *> *parts = [NSMutableArray array];

        if (override) {
            [parts addObject:[NSString stringWithFormat:@"Zorla: %@", [self displayValue:override[@"v"] type:override[@"t"]]]];
            cell.detailTextLabel.textColor = [UIColor systemGreenColor];
        }
        [parts addObject:type];
        if (row[@"default"]) [parts addObject:[NSString stringWithFormat:@"şimdiki: %@", row[@"default"]]];
        if (row[@"hits"]) [parts addObject:[NSString stringWithFormat:@"%@ okuma", row[@"hits"]]];

        cell.detailTextLabel.text = [parts componentsJoinedByString:@" · "];
    }

    return cell;
}

- (NSString *)displayValue:(NSNumber *)value type:(NSString *)type {
    if ([type isEqualToString:@"bool"]) return value.boolValue ? @"true" : @"false";
    return [NSString stringWithFormat:@"%lld", value.longLongValue];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    NSString *kind = row[@"k"];

    if ([kind isEqualToString:@"scan"]) {
        [self startScan];
    }
    else if ([kind isEqualToString:@"addExperiment"]) {
        [self promptForExperimentName];
    }
    else if ([kind isEqualToString:@"addParam"]) {
        [self promptForParamID];
    }
    else if ([kind isEqualToString:@"reset"]) {
        [self confirmReset];
    }
    else if ([kind isEqualToString:@"experiment"]) {
        [self chooseOverrideForExperiment:row[@"name"]];
    }
    else if ([kind isEqualToString:@"param"]) {
        unsigned long long paramID = strtoull([row[@"id"] UTF8String], NULL, 10);
        NSString *type = row[@"type"] ?: [SCIFeatureFlags paramOverrideForParam:paramID][@"t"] ?: @"bool";
        [self chooseOverrideForParam:paramID type:type];
    }
}

// Swipe to remove an active override
- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    return [row[@"active"] boolValue];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;

    NSDictionary *row = self.sections[indexPath.section][@"rows"][indexPath.row];

    if ([row[@"k"] isEqualToString:@"experiment"]) {
        [SCIFeatureFlags setOverride:SCIFlagOverrideDefault forExperiment:row[@"name"]];
    }
    else {
        [SCIFeatureFlags setParamOverrideType:nil value:nil forParam:strtoull([row[@"id"] UTF8String], NULL, 10)];
    }

    [self rebuild];
}

// MARK: - Actions

- (void)presentAlert:(UIAlertController *)alert {
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)chooseOverrideForExperiment:(NSString *)name {
    SCIFlagOverride current = [SCIFeatureFlags overrideForExperiment:name];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:name
                                                                   message:[NSString stringWithFormat:@"Şu an: %@\n\nAdı bu metni içeren tüm deneyler etkilenir.", [SCIFeatureFlagsViewController describeOverride:current]]
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addAction:[UIAlertAction actionWithTitle:@"Zorla açık" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [SCIFeatureFlags setOverride:SCIFlagOverrideOn forExperiment:name];
        [self rebuild];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Zorla kapalı" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [SCIFeatureFlags setOverride:SCIFlagOverrideOff forExperiment:name];
        [self rebuild];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Varsayılana döndür" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SCIFeatureFlags setOverride:SCIFlagOverrideDefault forExperiment:name];
        [self rebuild];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

    [self presentAlert:alert];
}

- (void)chooseOverrideForParam:(unsigned long long)paramID type:(NSString *)type {
    NSDictionary *current = [SCIFeatureFlags paramOverrideForParam:paramID];

    if ([type isEqualToString:@"int"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"%llu", paramID]
                                                                       message:@"Bu parametre için sabit bir sayı gir."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
            field.placeholder = @"Sayı";
            if (current) field.text = [self displayValue:current[@"v"] type:@"int"];
        }];

        [alert addAction:[UIAlertAction actionWithTitle:@"Ayarla" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (text.length == 0) return;

            [SCIFeatureFlags setParamOverrideType:@"int" value:@(text.longLongValue) forParam:paramID];
            [self rebuild];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Varsayılana döndür" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [SCIFeatureFlags setParamOverrideType:nil value:nil forParam:paramID];
            [self rebuild];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

        [self presentAlert:alert];
        return;
    }

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"%llu", paramID]
                                                                   message:(current ? [NSString stringWithFormat:@"Şu an zorlanan: %@", [self displayValue:current[@"v"] type:@"bool"]] : @"Şu an uygulamanın kendi değeri kullanılıyor.")
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addAction:[UIAlertAction actionWithTitle:@"true yap" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [SCIFeatureFlags setParamOverrideType:@"bool" value:@YES forParam:paramID];
        [self rebuild];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"false yap" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [SCIFeatureFlags setParamOverrideType:@"bool" value:@NO forParam:paramID];
        [self rebuild];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Varsayılana döndür" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SCIFeatureFlags setParamOverrideType:nil value:nil forParam:paramID];
        [self rebuild];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

    [self presentAlert:alert];
}

- (void)promptForExperimentName {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Deney adı"
                                                                   message:@"Adın bir parçasını yaz (büyük / küçük harf fark etmez). Adı bu metni içeren tüm deneyler etkilenir, bu yüzden mümkün olduğunca uzun yaz."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"ig_ios_...";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];

    void (^apply)(SCIFlagOverride) = ^(SCIFlagOverride override) {
        NSString *text = alert.textFields.firstObject.text;

        // A very short fragment would match half of the app
        if ([text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length < 8) {
            [SCIUtils showErrorHUDWithDescription:@"En az 8 karakter yaz"];
            return;
        }

        [SCIFeatureFlags setOverride:override forExperiment:text];
        [self rebuild];
    };

    [alert addAction:[UIAlertAction actionWithTitle:@"Zorla açık" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { apply(SCIFlagOverrideOn); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Zorla kapalı" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { apply(SCIFlagOverrideOff); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

    [self presentAlert:alert];
}

- (void)promptForParamID {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Parametre kimliği"
                                                                   message:@"Gözlenen listeden dokunmak daha güvenli. Elle girdiğin kimlik doğru / yanlış tipinde olmalı."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.placeholder = @"Kimlik (rakamlar)";
    }];

    void (^apply)(BOOL) = ^(BOOL value) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        unsigned long long paramID = strtoull(text.UTF8String, NULL, 10);

        if (paramID == 0) {
            [SCIUtils showErrorHUDWithDescription:@"Geçerli bir kimlik gir"];
            return;
        }

        [SCIFeatureFlags setParamOverrideType:@"bool" value:@(value) forParam:paramID];
        [self rebuild];
    };

    [alert addAction:[UIAlertAction actionWithTitle:@"true yap" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { apply(YES); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"false yap" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { apply(NO); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

    [self presentAlert:alert];
}

- (void)confirmReset {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Hepsi varsayılana dönsün mü?"
                                                                   message:@"Tüm zorla açık / kapalı ayarları silinir."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Sıfırla" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SCIFeatureFlags resetAll];
        [self rebuild];
        [SCIUtils showSuccessHUDWithDescription:@"Sıfırlandı"];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

    [self presentAlert:alert];
}

- (void)startScan {
    if (self.scanning) return;

    self.scanning = YES;
    [self rebuild];

    [SCIFeatureFlags scanNamesWithCompletion:^(NSArray<NSString *> *names) {
        self.scanning = NO;
        self.scanned = names;
        [self rebuild];

        if (names.count == 0) {
            [SCIUtils showErrorHUDWithDescription:@"Ad bulunamadı"];
        }
    }];
}

@end
