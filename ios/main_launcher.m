#import <UIKit/UIKit.h>
#import "NCLRLocalization.h"
#import <Security/Security.h>
#import <stdlib.h>

// The Rust side of the launcher: route3's device ABI (download, assemble, auth)
// and the engine entry point. These symbols come from libhorizon_ios.a.
extern const char *horizon_ios_check_resources(const char *resources);
extern const char *horizon_ios_assemble(const char *bundle, const char *client_jar,
                                        const char *index, const char *store,
                                        const char *out);
extern const char *horizon_ios_fetch(const char *version, const char *jar_dir,
                                     const char *store_dir);
extern const char *horizon_ios_auth_start(const char *client_id);
extern const char *horizon_ios_auth_poll(const char *client_id, const char *device_code);
extern const char *horizon_ios_auth_minecraft(const char *microsoft_token);
extern const char *horizon_ios_forget_downloads(const char *jar_dir, const char *store_dir);
extern int horizon_ios_run(const char *resources, const char *game_dir);
extern void horizon_ios_free_string(char *value);

static NSString *const kNCLRService = @"dev.zrxmaxlnx.nclr";
static NSString *const kNCLRAccount = @"minecraft-access-token";
static NSString *const kNCLRLaunchKey = @"NCLRLaunchEngine";
static NSString *const kNCLRClientKey = @"NCLRMicrosoftClientID";

// Set in main() before UIApplicationMain. The scene delegate must create the
// launcher window on the first phase, but leave window creation to winit on the
// engine phase. A UIWindow not attached to a UIWindowScene never appears on
// iOS 13+, which is a black screen with no crash report.
static BOOL NCLREngineLaunch = NO;

// Convert an owned C string returned by libhorizon_ios.a into an NSString and
// release the Rust allocation (one fresh CString per call; the auth poll timer
// runs repeatedly and used to leak on every poll).
static NSString *NCLRStringConsume(const char *text) {
    if (text == NULL) return nil;
    NSString *value = [NSString stringWithUTF8String:text];
    horizon_ios_free_string((char *)text);
    return value;
}

static NSString *NCLRDocuments(void) {
    NSArray<NSString *> *paths =
        NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    return paths.firstObject ?: NSTemporaryDirectory();
}

static NSString *NCLRGameDirectory(void) {
    NSString *dir = NCLRDocuments();
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return dir;
}

static NSString *NCLRResourcesDirectory(void) {
    return [NCLRGameDirectory() stringByAppendingPathComponent:@"horizon-client/26.3"];
}

static NSString *NCLRKeychainRead(void) {
    NSDictionary *query = @{
        (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService : kNCLRService,
        (__bridge id)kSecAttrAccount : kNCLRAccount,
        (__bridge id)kSecReturnData : @YES,
        (__bridge id)kSecMatchLimit : (__bridge id)kSecMatchLimitOne,
    };
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status != errSecSuccess || result == NULL) {
        return nil;
    }
    NSData *data = (__bridge_transfer NSData *)result;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

static void NCLRKeychainWrite(NSString *value) {
    if (value.length == 0) {
        NSDictionary *query = @{
            (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService : kNCLRService,
            (__bridge id)kSecAttrAccount : kNCLRAccount,
        };
        SecItemDelete((__bridge CFDictionaryRef)query);
        return;
    }
    NSData *data = [value dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *query = @{
        (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService : kNCLRService,
        (__bridge id)kSecAttrAccount : kNCLRAccount,
    };
    NSDictionary *update = @{(__bridge id)kSecValueData : data};
    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query,
                                    (__bridge CFDictionaryRef)update);
    if (status == errSecItemNotFound) {
        NSMutableDictionary *add = [query mutableCopy];
        add[(__bridge id)kSecValueData] = data;
        add[(__bridge id)kSecAttrAccessible] =
            (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
        SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    }
}

static UIColor *NCLRColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

@interface NCLRLauncherController : UIViewController
@property (nonatomic, copy) NSString *clientId;
@property (nonatomic, copy) NSString *mcToken;
@property (nonatomic, copy) NSString *deviceCode;
@property (nonatomic, copy) NSString *userCode;
@property (nonatomic, assign) NSInteger pollInterval;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL resourcesReady;
@property (nonatomic, strong) UILabel *accountStatus;
@property (nonatomic, strong) UILabel *accountDetail;
@property (nonatomic, strong) UILabel *resourceStatus;
@property (nonatomic, strong) UILabel *logLabel;
@property (nonatomic, strong) UIProgressView *progress;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIButton *loginButton;
@property (nonatomic, strong) UIButton *prepareButton;
@property (nonatomic, strong) UIButton *playButton;
@end

@implementation NCLRLauncherController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.clientId = [[NSUserDefaults standardUserDefaults] stringForKey:kNCLRClientKey] ?: @"";
    self.mcToken = NCLRKeychainRead();
    self.pollInterval = 5;
    [self buildInterface];
    [self refreshInterface];
    [self checkResources];
}

- (void)dealloc {
    [self.pollTimer invalidate];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    for (CALayer *layer in self.view.layer.sublayers) {
        if ([layer isKindOfClass:[CAGradientLayer class]]) {
            layer.frame = self.view.bounds;
        }
    }
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.textColor = color;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.numberOfLines = 0;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    return label;
}

- (UIView *)card {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.055];
    card.layer.cornerRadius = 18.0;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.08].CGColor;
    return card;
}

- (UIButton *)button:(NSString *)title action:(SEL)action primary:(BOOL)primary {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    button.layer.cornerRadius = 12.0;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button.heightAnchor constraintEqualToConstant:46.0].active = YES;
    if (primary) {
        [button setTitleColor:NCLRColor(0.03, 0.16, 0.10, 1.0) forState:UIControlStateNormal];
        button.backgroundColor = NCLRColor(0.55, 1.0, 0.78, 1.0);
    } else {
        [button setTitleColor:NCLRColor(0.82, 0.88, 0.94, 1.0) forState:UIControlStateNormal];
        button.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.075];
        button.layer.borderWidth = 1.0;
        button.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    }
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)buildInterface {
    self.view.backgroundColor = NCLRColor(0.027, 0.043, 0.065, 1.0);
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[
        (__bridge id)NCLRColor(0.04, 0.10, 0.11, 1.0).CGColor,
        (__bridge id)NCLRColor(0.027, 0.043, 0.065, 1.0).CGColor,
        (__bridge id)NCLRColor(0.06, 0.04, 0.10, 1.0).CGColor,
    ];
    gradient.startPoint = CGPointMake(0.1, 0.0);
    gradient.endPoint = CGPointMake(0.9, 1.0);
    [self.view.layer insertSublayer:gradient atIndex:0];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    scroll.showsVerticalScrollIndicator = NO;
    [self.view addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:22.0],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-22.0],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:26.0],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24.0],
    ]];

    // Header
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *mark = [self label:@"N" size:30.0 weight:UIFontWeightHeavy color:NCLRColor(0.55, 1.0, 0.78, 1.0)];
    mark.textAlignment = NSTextAlignmentCenter;
    mark.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.055];
    mark.layer.cornerRadius = 14.0;
    mark.layer.masksToBounds = YES;
    mark.layer.borderWidth = 1.0;
    mark.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;
    mark.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:mark];
    UILabel *title = [self label:@"NCLR" size:32.0 weight:UIFontWeightBold color:NCLRColor(0.93, 0.96, 1.0, 1.0)];
    UILabel *subtitle = [self label:@"MINECRAFT: JAVA EDITION · RUST" size:10.0 weight:UIFontWeightSemibold color:NCLRColor(0.50, 0.62, 0.72, 1.0)];
    subtitle.attributedText = [[NSAttributedString alloc] initWithString:subtitle.text attributes:@{
        NSKernAttributeName : @1.4
    }];
    [header addSubview:title];
    [header addSubview:subtitle];
    UIButton *settings = [self button:NCLRT(@"ui.settings") action:@selector(settingsTapped) primary:NO];
    [header addSubview:settings];
    [NSLayoutConstraint activateConstraints:@[
        [mark.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [mark.topAnchor constraintEqualToAnchor:header.topAnchor],
        [mark.widthAnchor constraintEqualToConstant:58.0],
        [mark.heightAnchor constraintEqualToConstant:58.0],
        [title.leadingAnchor constraintEqualToAnchor:mark.trailingAnchor constant:14.0],
        [title.topAnchor constraintEqualToAnchor:mark.topAnchor constant:2.0],
        [subtitle.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:4.0],
        [settings.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [settings.centerYAnchor constraintEqualToAnchor:mark.centerYAnchor],
        [settings.widthAnchor constraintEqualToConstant:70.0],
        [settings.heightAnchor constraintEqualToConstant:34.0],
        [header.heightAnchor constraintGreaterThanOrEqualToConstant:58.0],
        [header.bottomAnchor constraintGreaterThanOrEqualToAnchor:mark.bottomAnchor],
        [header.bottomAnchor constraintGreaterThanOrEqualToAnchor:subtitle.bottomAnchor],
    ]];
    [stack addArrangedSubview:header];

    // Account
    UIView *account = [self card];
    UIStackView *accountStack = [[UIStackView alloc] init];
    accountStack.axis = UILayoutConstraintAxisVertical;
    accountStack.spacing = 8.0;
    accountStack.translatesAutoresizingMaskIntoConstraints = NO;
    [account addSubview:accountStack];
    [NSLayoutConstraint activateConstraints:@[
        [accountStack.leadingAnchor constraintEqualToAnchor:account.leadingAnchor constant:16.0],
        [accountStack.trailingAnchor constraintEqualToAnchor:account.trailingAnchor constant:-16.0],
        [accountStack.topAnchor constraintEqualToAnchor:account.topAnchor constant:14.0],
        [accountStack.bottomAnchor constraintEqualToAnchor:account.bottomAnchor constant:-14.0],
    ]];
    UILabel *accountEyebrow = [self label:NCLRT(@"ui.genuine.microsoft") size:9.0 weight:UIFontWeightBold color:NCLRColor(0.48, 0.58, 0.68, 1.0)];
    accountEyebrow.attributedText = [[NSAttributedString alloc] initWithString:accountEyebrow.text attributes:@{
        NSKernAttributeName : @1.6
    }];
    self.accountStatus = [self label:NCLRT(@"ui.not.signed.in") size:19.0 weight:UIFontWeightSemibold color:NCLRColor(0.92, 0.96, 1.0, 1.0)];
    self.accountDetail = [self label:@"" size:11.0 weight:UIFontWeightRegular color:NCLRColor(0.55, 0.64, 0.73, 1.0)];
    self.loginButton = [self button:NCLRT(@"ui.sign.in.with.microsoft") action:@selector(loginTapped) primary:YES];
    [accountStack addArrangedSubview:accountEyebrow];
    [accountStack addArrangedSubview:self.accountStatus];
    [accountStack addArrangedSubview:self.accountDetail];
    [accountStack addArrangedSubview:self.loginButton];
    [stack addArrangedSubview:account];

    // Resources
    UIView *resources = [self card];
    UIStackView *resourceStack = [[UIStackView alloc] init];
    resourceStack.axis = UILayoutConstraintAxisVertical;
    resourceStack.spacing = 8.0;
    resourceStack.translatesAutoresizingMaskIntoConstraints = NO;
    [resources addSubview:resourceStack];
    [NSLayoutConstraint activateConstraints:@[
        [resourceStack.leadingAnchor constraintEqualToAnchor:resources.leadingAnchor constant:16.0],
        [resourceStack.trailingAnchor constraintEqualToAnchor:resources.trailingAnchor constant:-16.0],
        [resourceStack.topAnchor constraintEqualToAnchor:resources.topAnchor constant:14.0],
        [resourceStack.bottomAnchor constraintEqualToAnchor:resources.bottomAnchor constant:-14.0],
    ]];
    UILabel *resourceEyebrow = [self label:@"GAME RESOURCES" size:9.0 weight:UIFontWeightBold color:NCLRColor(0.48, 0.58, 0.68, 1.0)];
    resourceEyebrow.attributedText = [[NSAttributedString alloc] initWithString:resourceEyebrow.text attributes:@{
        NSKernAttributeName : @1.6
    }];
    self.resourceStatus = [self label:NCLRT(@"ui.checking.26.3") size:19.0 weight:UIFontWeightSemibold color:NCLRColor(0.92, 0.96, 1.0, 1.0)];
    UILabel *resourceDetail = [self label:NCLRT(@"ui.downloads.are.only.made.through") size:11.0 weight:UIFontWeightRegular color:NCLRColor(0.55, 0.64, 0.73, 1.0)];
    self.progress = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progress.translatesAutoresizingMaskIntoConstraints = NO;
    self.progress.progressTintColor = NCLRColor(0.55, 1.0, 0.78, 1.0);
    self.progress.trackTintColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    self.progress.progress = 0.0;
    self.prepareButton = [self button:NCLRT(@"ui.download.and.prepare.26.3") action:@selector(prepareTapped) primary:NO];
    [resourceStack addArrangedSubview:resourceEyebrow];
    [resourceStack addArrangedSubview:self.resourceStatus];
    [resourceStack addArrangedSubview:resourceDetail];
    [resourceStack addArrangedSubview:self.progress];
    [resourceStack addArrangedSubview:self.prepareButton];
    [stack addArrangedSubview:resources];

    // Play
    UIView *playCard = [self card];
    UIStackView *playStack = [[UIStackView alloc] init];
    playStack.axis = UILayoutConstraintAxisVertical;
    playStack.spacing = 10.0;
    playStack.translatesAutoresizingMaskIntoConstraints = NO;
    [playCard addSubview:playStack];
    [NSLayoutConstraint activateConstraints:@[
        [playStack.leadingAnchor constraintEqualToAnchor:playCard.leadingAnchor constant:16.0],
        [playStack.trailingAnchor constraintEqualToAnchor:playCard.trailingAnchor constant:-16.0],
        [playStack.topAnchor constraintEqualToAnchor:playCard.topAnchor constant:14.0],
        [playStack.bottomAnchor constraintEqualToAnchor:playCard.bottomAnchor constant:-14.0],
    ]];
    self.playButton = [self button:NCLRT(@"ui.start.game.2") action:@selector(playTapped) primary:YES];
    self.playButton.titleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
    [self.playButton.heightAnchor constraintEqualToConstant:54.0].active = YES;
    UILabel *playHint = [self label:NCLRT(@"ui.once.the.resources.are.ready") size:10.0 weight:UIFontWeightRegular color:NCLRColor(0.48, 0.57, 0.66, 1.0)];
    [playStack addArrangedSubview:self.playButton];
    [playStack addArrangedSubview:playHint];
    [stack addArrangedSubview:playCard];

    // Log + footer
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = NCLRColor(0.55, 1.0, 0.78, 1.0);
    self.spinner.hidesWhenStopped = YES;
    [stack addArrangedSubview:self.spinner];

    self.logLabel = [self label:@"" size:10.0 weight:UIFontWeightRegular color:NCLRColor(0.48, 0.57, 0.66, 1.0)];
    self.logLabel.font = [UIFont monospacedSystemFontOfSize:10.0 weight:UIFontWeightRegular];
    [stack addArrangedSubview:self.logLabel];

    UILabel *footer = [self label:NCLRT(@"ui.by.zrxmaxlnx.and.kexin.ktan") size:9.0 weight:UIFontWeightRegular color:NCLRColor(0.33, 0.40, 0.48, 1.0)];
    footer.textAlignment = NSTextAlignmentCenter;
    [stack addArrangedSubview:footer];
}

- (void)refreshInterface {
    BOOL loggedIn = self.mcToken.length > 0;
    self.accountStatus.text = loggedIn ? NCLRT(@"ui.signed.in.to.microsoft") : NCLRT(@"ui.not.signed.in");
    self.accountDetail.text = self.clientId.length > 0
        ? [NSString stringWithFormat:NCLRT(@"ui.azure.client.id.configured"), [self.clientId substringToIndex:MIN((NSUInteger)8, self.clientId.length)]]
        : NCLRT(@"ui.you.need.to.configure.your");
    [self.loginButton setTitle:(loggedIn ? NCLRT(@"ui.switch.log.in.again") : NCLRT(@"ui.sign.in.with.microsoft")) forState:UIControlStateNormal];
    self.loginButton.enabled = !self.busy;

    self.resourceStatus.text = self.resourcesReady ? NCLRT(@"ui.26.3.ready") : NCLRT(@"ui.26.3.not.ready");
    [self.prepareButton setTitle:(self.resourcesReady ? NCLRT(@"ui.re.inspection.re.preparation") : NCLRT(@"ui.download.and.prepare.26.3")) forState:UIControlStateNormal];
    self.prepareButton.enabled = !self.busy && loggedIn;
    self.playButton.enabled = self.resourcesReady && !self.busy;
    self.playButton.alpha = self.playButton.enabled ? 1.0 : 0.45;
    self.loginButton.alpha = self.loginButton.enabled ? 1.0 : 0.45;
    self.prepareButton.alpha = self.prepareButton.enabled ? 1.0 : 0.45;
    if (self.busy) {
        [self.spinner startAnimating];
    } else {
        [self.spinner stopAnimating];
    }
}

- (void)setBusy:(BOOL)busy log:(NSString *)log {
    self.busy = busy;
    if (log.length > 0) {
        self.logLabel.text = log;
    }
    [self refreshInterface];
}

- (void)showAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.ok") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)checkResources {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *resources = NCLRResourcesDirectory();
        const char *failure = horizon_ios_check_resources(resources.UTF8String);
        NSString *message = NCLRStringConsume(failure);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.resourcesReady = (message == nil);
            self.resourceStatus.text = self.resourcesReady ? NCLRT(@"ui.26.3.ready") : NCLRT(@"ui.26.3.not.ready");
            self.logLabel.text = self.resourcesReady ? NCLRT(@"ui.resource.check.passed") : (message ?: NCLRT(@"ui.resources.are.not.ready"));
            [self refreshInterface];
        });
    });
}

- (void)promptForClientID {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Microsoft Client ID"
                                                                   message:NCLRT(@"ui.enter.your.own.azure.application")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"00000000-0000-0000-0000-000000000000";
        textField.text = self.clientId;
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.save") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *value = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        self.clientId = value ?: @"";
        [[NSUserDefaults standardUserDefaults] setObject:self.clientId forKey:kNCLRClientKey];
        [self refreshInterface];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)settingsTapped {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:NCLRT(@"ui.ktan.launcher.settings")
                                                                   message:NCLRT(@"ui.the.login.app.id.is")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.configure.client.id") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self promptForClientID];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.log.out") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        self.mcToken = nil;
        NCLRKeychainWrite(nil);
        [self refreshInterface];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.cancel") style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds),
                                                                 CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)loginTapped {
    if (self.busy) {
        return;
    }
    if (self.clientId.length == 0) {
        [self promptForClientID];
        return;
    }
    [self setBusy:YES log:NCLRT(@"ui.requesting.a.device.code.from")];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        const char *answer = horizon_ios_auth_start(self.clientId.UTF8String);
        NSString *text = NCLRStringConsume(answer);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleAuthStart:text];
        });
    });
}

- (void)handleAuthStart:(NSString *)text {
    NSArray<NSString *> *lines = [text componentsSeparatedByString:@"\n"];
    if (lines.count < 5 || ![lines[0] isEqualToString:@"ok"]) {
        [self setBusy:NO log:nil];
        [self showAlert:NCLRT(@"ui.sign.in.failed") message:(lines.count > 1 ? lines[1] : NCLRT(@"ui.unable.to.start.microsoft.login"))];
        return;
    }
    self.deviceCode = lines[1];
    self.userCode = lines[2];
    NSString *uri = lines[3];
    self.pollInterval = MAX(3, lines[4].integerValue);
    [self setBusy:NO log:[NSString stringWithFormat:NCLRT(@"ui.enter.the.code.in.the"), self.userCode]];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:NCLRT(@"ui.log.in.via.browser")
                                                                   message:[NSString stringWithFormat:NCLRT(@"ui.open.the.microsoft.login.page"), self.userCode]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.copy.code") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [UIPasteboard generalPasteboard].string = self.userCode;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.open.browser") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSURL *url = [NSURL URLWithString:uri];
        if (url != nil) {
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        }
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.start.waiting") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self startPolling];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)startPolling {
    [self.pollTimer invalidate];
    self.pollTimer = [NSTimer timerWithTimeInterval:self.pollInterval target:self selector:@selector(pollTapped) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.pollTimer forMode:NSRunLoopCommonModes];
    [self pollTapped];
}

- (void)pollTapped {
    if (self.deviceCode.length == 0) {
        [self.pollTimer invalidate];
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        const char *answer = horizon_ios_auth_poll(self.clientId.UTF8String, self.deviceCode.UTF8String);
        NSString *text = NCLRStringConsume(answer);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handlePoll:text];
        });
    });
}

- (void)handlePoll:(NSString *)text {
    NSArray<NSString *> *lines = [text componentsSeparatedByString:@"\n"];
    NSString *status = lines.firstObject ?: @"error";
    if ([status isEqualToString:@"pending"]) {
        self.logLabel.text = NCLRT(@"ui.waiting.for.confirmation.from.microsoft");
        return;
    }
    if ([status isEqualToString:@"slow_down"]) {
        self.pollInterval += 5;
        [self.pollTimer invalidate];
        [self startPolling];
        return;
    }
    if ([status isEqualToString:@"token"] && lines.count > 1) {
        [self.pollTimer invalidate];
        self.logLabel.text = NCLRT(@"ui.microsoft.token.received.exchanging.for");
        NSString *microsoftToken = lines[1];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            const char *minecraft = horizon_ios_auth_minecraft(microsoftToken.UTF8String);
            NSString *answer = NCLRStringConsume(minecraft);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self handleMinecraftAuth:answer];
            });
        });
        return;
    }
    [self.pollTimer invalidate];
    self.deviceCode = nil;
    self.logLabel.text = NCLRT(@"ui.login.not.completed");
    [self showAlert:NCLRT(@"ui.sign.in.failed") message:(lines.count > 1 ? lines[1] : status)];
}

- (void)handleMinecraftAuth:(NSString *)text {
    NSArray<NSString *> *lines = [text componentsSeparatedByString:@"\n"];
    if (lines.count > 1 && [lines[0] isEqualToString:@"token"]) {
        self.mcToken = lines[1];
        NCLRKeychainWrite(self.mcToken);
        self.logLabel.text = NCLRT(@"ui.already.logged.in.next.you");
        [self refreshInterface];
        return;
    }
    self.logLabel.text = NCLRT(@"ui.minecraft.login.failed");
    [self showAlert:NCLRT(@"ui.sign.in.failed") message:(lines.count > 1 ? lines[1] : NCLRT(@"ui.unable.to.exchange.for.minecraft"))];
}

- (void)prepareTapped {
    if (self.busy) {
        return;
    }
    if (self.mcToken.length == 0) {
        [self showAlert:NCLRT(@"ui.genuine.account.required") message:NCLRT(@"ui.before.downloading.log.in.with")];
        return;
    }
    NSString *ship = [[NSBundle mainBundle] pathForResource:@"ship" ofType:@"hzr3"];
    if (ship.length == 0) {
        [self showAlert:NCLRT(@"ui.missing.first.run.package") message:NCLRT(@"ui.this.ipa.does.not.have")];
        return;
    }
    [self setBusy:YES log:NCLRT(@"ui.downloading.26.3.from.mojang")];
    self.progress.progress = 0.05;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        setenv("HORIZON_ACCESS_TOKEN", self.mcToken.UTF8String, 1);
        NSString *game = NCLRGameDirectory();
        NSString *resources = NCLRResourcesDirectory();
        NSString *jarDir = [game stringByAppendingPathComponent:@"mc"];
        NSString *assetsDir = [game stringByAppendingPathComponent:@"assets"];
        NSString *jar = [jarDir stringByAppendingPathComponent:@"client.jar"];
        NSString *index = [assetsDir stringByAppendingPathComponent:@"indexes/34.json"];
        NSString *store = [assetsDir stringByAppendingPathComponent:@"objects"];

        const char *fetchFailure = horizon_ios_fetch("26.3", jarDir.UTF8String, assetsDir.UTF8String);
        NSString *fetchMessage = NCLRStringConsume(fetchFailure);
        if (fetchMessage != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self finishPrepareWithError:[NSString stringWithFormat:NCLRT(@"ui.download.failed"), fetchMessage]];
            });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progress.progress = 0.55;
            self.logLabel.text = NCLRT(@"ui.download.complete.assembling.resources.on");
        });

        const char *assembleFailure = horizon_ios_assemble(ship.UTF8String, jar.UTF8String,
                                                           index.UTF8String, store.UTF8String,
                                                           resources.UTF8String);
        NSString *assembleMessage = NCLRStringConsume(assembleFailure);
        if (assembleMessage == nil) {
            char *forget = (char *)horizon_ios_forget_downloads(jarDir.UTF8String, assetsDir.UTF8String);
            horizon_ios_free_string(forget);
        }
        const char *checkFailure = horizon_ios_check_resources(resources.UTF8String);
        NSString *checkMessage = NCLRStringConsume(checkFailure);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (assembleMessage != nil) {
                [self finishPrepareWithError:[NSString stringWithFormat:NCLRT(@"ui.assembly.failed"), assembleMessage]];
            } else if (checkMessage != nil) {
                [self finishPrepareWithError:[NSString stringWithFormat:NCLRT(@"ui.check.failed"), checkMessage]];
            } else {
                self.progress.progress = 1.0;
                self.resourcesReady = YES;
                [self setBusy:NO log:NCLRT(@"ui.26.3.prepared.click.start")];
            }
        });
    });
}

- (void)finishPrepareWithError:(NSString *)message {
    self.progress.progress = 0.0;
    [self setBusy:NO log:message];
    [self showAlert:NCLRT(@"ui.resource.preparation.failed") message:message];
}

- (void)playTapped {
    if (!self.resourcesReady) {
        [self showAlert:NCLRT(@"ui.no.resources.prepared.yet") message:NCLRT(@"ui.download.and.prepare.26.3.2")];
        return;
    }
    if (self.mcToken.length == 0) {
        [self showAlert:NCLRT(@"ui.genuine.account.required") message:NCLRT(@"ui.log.in.to.your.microsoft")];
        return;
    }
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kNCLRLaunchKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:NCLRT(@"ui.resources.are.ready")
                                                                   message:NCLRT(@"ui.the.single.process.life.cycle")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.exit.ktan.launcher") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        exit(0);
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.later") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

@interface NCLRSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation NCLRSceneDelegate

- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)connectionOptions {
    // Engine phase: winit creates its own window and attaches it when this
    // scene connects. Creating a second window here would cover the game.
    if (NCLREngineLaunch) {
        return;
    }
    if (![scene isKindOfClass:[UIWindowScene class]]) {
        return;
    }
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];
    self.window.rootViewController = [[NCLRLauncherController alloc] init];
    [self.window makeKeyAndVisible];
}

@end

@interface NCLRAppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation NCLRAppDelegate
- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        if ([defaults boolForKey:kNCLRLaunchKey]) {
            [defaults setBool:NO forKey:kNCLRLaunchKey];
            [defaults synchronize];
            NSString *game = NCLRGameDirectory();
            NSString *resources = NCLRResourcesDirectory();
            const char *failure = horizon_ios_check_resources(resources.UTF8String);
            if (failure == NULL) {
                NCLREngineLaunch = YES;
                NSString *token = NCLRKeychainRead();
                if (token.length > 0) {
                    setenv("HORIZON_ACCESS_TOKEN", token.UTF8String, 1);
                }
                setenv("HORIZON_HOME", game.UTF8String, 1);
                setenv("HORIZON_NO_AUDIO", "1", 1);
                setenv("HORIZON_NO_DISCORD", "1", 1);
                return horizon_ios_run(resources.UTF8String, game.UTF8String);
            }
            horizon_ios_free_string((char *)failure);
        }
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([NCLRAppDelegate class]));
    }
}
