#import "SCIHookHealthViewController.h"
#import "SCIHookHealth.h"
#import "../../Utils.h"

// Turkish names for source folders
static NSString *SCIFeatureTitleForFile(NSString *file) {
    NSString *folder = file.pathComponents.count > 1 ? file.pathComponents.firstObject : @"";
    NSDictionary<NSString *, NSString *> *titles = @{
        @"": @"Çekirdek",
        @"Confirm": @"İşlem onayları",
        @"Experimental": @"Deneysel",
        @"Feed": @"Akış",
        @"General": @"Genel",
        @"Insights": @"Analiz",
        @"Media": @"Medya indirme",
        @"Profile": @"Profil",
        @"Reels": @"Reels",
        @"StoriesAndMessages": @"Hikâyeler ve mesajlar",
        @"Vault": @"Kasa",
        @"Settings": @"Ayarlar",
        @"Diagnostics": @"Tanılama",
    };
    NSString *title = titles[folder] ?: folder;
    return [NSString stringWithFormat:@"%@ · %@", title, file.lastPathComponent];
}

@interface SCIHookHealthViewController ()
@property (nonatomic, strong) SCIHookHealthReport *report;
@property (nonatomic, assign) BOOL showAll;
@property (nonatomic, copy) NSArray<NSString *> *sectionFiles;
@property (nonatomic, copy) NSDictionary<NSString *, NSArray<SCIHookCheck *> *> *checksByFile;
@end

@implementation SCIHookHealthViewController

+ (void)present {
    UIViewController *top = topMostController();
    SCIHookHealthViewController *controller = [[SCIHookHealthViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];

    if (top.navigationController) {
        [top.navigationController pushViewController:controller animated:YES];
    }
    else {
        [top presentViewController:[[UINavigationController alloc] initWithRootViewController:controller] animated:YES completion:nil];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Tanılama";

    UIBarButtonItem *share = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(shareReport)];
    UIBarButtonItem *refresh = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reload)];
    self.navigationItem.rightBarButtonItems = @[share, refresh];

    UISegmentedControl *filter = [[UISegmentedControl alloc] initWithItems:@[@"Sorunlar", @"Tümü"]];
    filter.selectedSegmentIndex = 0;
    [filter addTarget:self action:@selector(filterChanged:) forControlEvents:UIControlEventValueChanged];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 52)];
    filter.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:filter];
    [NSLayoutConstraint activateConstraints:@[
        [filter.leadingAnchor constraintEqualToAnchor:header.layoutMarginsGuide.leadingAnchor],
        [filter.trailingAnchor constraintEqualToAnchor:header.layoutMarginsGuide.trailingAnchor],
        [filter.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
    ]];
    self.tableView.tableHeaderView = header;

    [self reload];
}

- (void)reload {
    self.report = [SCIHookHealth runChecks];
    [self rebuildSections];
}

- (void)filterChanged:(UISegmentedControl *)sender {
    self.showAll = sender.selectedSegmentIndex == 1;
    [self rebuildSections];
}

- (void)rebuildSections {
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<SCIHookCheck *> *> *byFile = [NSMutableDictionary dictionary];

    for (SCIHookCheck *check in self.report.checks) {
        if (!self.showAll && check.status == SCIHookStatusOK) continue;

        NSMutableArray *list = byFile[check.file];
        if (!list) {
            list = [NSMutableArray array];
            byFile[check.file] = list;
            [files addObject:check.file];
        }
        [list addObject:check];
    }

    self.sectionFiles = files;
    self.checksByFile = byFile;
    [self.tableView reloadData];
}

- (void)shareReport {
    [SCIUtils showShareVC:[self.report plainTextReport]];
}

// MARK: - Table

// Section 0 is the summary, then one section per source file
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1 + (self.sectionFiles.count ?: 1);
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 4;
    if (self.sectionFiles.count == 0) return 1;
    return self.checksByFile[self.sectionFiles[section - 1]].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Özet";
    if (self.sectionFiles.count == 0) return nil;
    return SCIFeatureTitleForFile(self.sectionFiles[section - 1]);
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != 0) return nil;
    return @"Her hook için sınıfın ve yöntemin bu Instagram sürümünde var olup olmadığına bakılır. \"Çalışıyor\" hook'un "
           @"takıldığını gösterir, özelliğin doğru davrandığını garanti etmez. \"Swift adıyla\" yazanlar, Instagram'ın yeni bir "
           @"Swift adına taşıdığı ve eklentinin o adla bağladığı sınıflardır. Satıra dokununca kopyalanır, raporu paylaşmak için sağ üstteki düğmeyi kullan.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        BOOL tested = [self.report.instagramVersion isEqualToString:SCITestedInstagramVersion];

        switch (indexPath.row) {
            case 0:
                cell.textLabel.text = @"Instagram sürümü";
                cell.detailTextLabel.text = tested
                    ? self.report.instagramVersion
                    : [NSString stringWithFormat:@"%@ (test: %@)", self.report.instagramVersion, SCITestedInstagramVersion];
                cell.detailTextLabel.textColor = tested ? [UIColor secondaryLabelColor] : [UIColor systemOrangeColor];
                break;
            case 1:
                cell.textLabel.text = @"Çalışıyor";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)self.report.okCount, (unsigned long)self.report.checks.count];
                cell.imageView.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
                cell.imageView.tintColor = [UIColor systemGreenColor];
                break;
            case 2:
                cell.textLabel.text = @"Swift'e taşınmış";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)self.report.renamedCount];
                cell.imageView.image = [UIImage systemImageNamed:@"arrow.triangle.swap"];
                cell.imageView.tintColor = [UIColor systemOrangeColor];
                break;
            case 3:
                cell.textLabel.text = @"Bulunamadı";
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)self.report.missingCount];
                cell.imageView.image = [UIImage systemImageNamed:@"xmark.octagon.fill"];
                cell.imageView.tintColor = [UIColor systemRedColor];
                break;
        }
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    if (self.sectionFiles.count == 0) {
        cell.textLabel.text = @"Sorun bulunmadı";
        cell.detailTextLabel.text = @"Tüm hook'lar bu sürümde yerinde.";
        cell.imageView.image = [UIImage systemImageNamed:@"checkmark.seal.fill"];
        cell.imageView.tintColor = [UIColor systemGreenColor];
        return cell;
    }

    SCIHookCheck *check = self.checksByFile[self.sectionFiles[indexPath.section - 1]][indexPath.row];

    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.textLabel.text = check.displayName;
    cell.textLabel.font = [UIFont monospacedSystemFontOfSize:12.0 weight:UIFontWeightRegular];
    cell.textLabel.numberOfLines = 0;
    cell.textLabel.lineBreakMode = NSLineBreakByCharWrapping;
    cell.detailTextLabel.text = check.manual ? [check.statusText stringByAppendingString:@" · elle kurulan"] : check.statusText;
    cell.detailTextLabel.numberOfLines = 0;

    NSString *symbol;
    UIColor *color;
    switch (check.status) {
        case SCIHookStatusOK:            symbol = @"checkmark.circle.fill";          color = [UIColor systemGreenColor];  break;
        case SCIHookStatusRenamed:       symbol = @"arrow.triangle.swap";            color = [UIColor systemOrangeColor]; break;
        case SCIHookStatusMissingMethod: symbol = @"exclamationmark.triangle.fill";  color = [UIColor systemYellowColor]; break;
        case SCIHookStatusMissingClass:  symbol = @"xmark.octagon.fill";             color = [UIColor systemRedColor];    break;
    }
    cell.imageView.image = [UIImage systemImageNamed:symbol];
    cell.imageView.tintColor = color;

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0 || self.sectionFiles.count == 0) return;

    SCIHookCheck *check = self.checksByFile[self.sectionFiles[indexPath.section - 1]][indexPath.row];
    [UIPasteboard generalPasteboard].string = [NSString stringWithFormat:@"%@ -> %@ (%@)", check.displayName, check.statusText, check.file];
    [SCIUtils showSuccessHUDWithDescription:@"Kopyalandı"];
}

@end
