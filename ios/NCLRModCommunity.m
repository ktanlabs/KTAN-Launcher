#import "NCLRModCommunity.h"
#import "NCLRLocalization.h"
#include <stdbool.h>

typedef struct NCLRCommunityCore NCLRCommunityCore;
extern NCLRCommunityCore *nclr_community_open(const char *settings, char **error);
extern char *nclr_community_call(NCLRCommunityCore *core, const char *request);
extern char *nclr_community_link(const char *url);
extern bool nclr_community_asset_redirect(const char *start, const char *target);
extern char *nclr_community_validate_archive(const char *path);
extern void nclr_community_free(char *result);
extern char *horizon_ios_local_mod_info(const char *path);
extern char *horizon_ios_mod_target_versions(void);

typedef void (^NCLRCommunityResult)(NSDictionary *, NSString *);
typedef void (^NCLRCommunityTransferResult)(NSData *, NSString *);

static NSString *CommunityString(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static NSString *CommunityJSON(NSDictionary *value) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:value options:0 error:nil];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
}

static NSDictionary *CommunityResult(char *value) {
    if (!value) return nil;
    NSData *data = [NSData dataWithBytes:value length:strlen(value)];
    nclr_community_free(value);
    return [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
}

NSDictionary *NCLRCommunityLink(NSURL *url) {
    return CommunityResult(nclr_community_link(url.absoluteString.UTF8String));
}

@interface NCLRCommunityTransfer : NSObject <NSURLSessionDataDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, copy) NSString *original;
@property (nonatomic, strong) NSFileHandle *sink;
@property (nonatomic, strong) NSMutableData *body;
@property (nonatomic, assign) NSUInteger cap;
@property (nonatomic, assign) NSUInteger count;
@property (nonatomic, assign) NSUInteger redirects;
@property (nonatomic, assign) BOOL exact;
@property (nonatomic, copy) NSString *failure;
@property (nonatomic, copy) NCLRCommunityTransferResult completion;
+ (void)load:(NSString *)address limit:(NSUInteger)size exact:(BOOL)exact
        into:(NSURL *)file timeout:(NSTimeInterval)timeout completion:(NCLRCommunityTransferResult)completion;
@end

@implementation NCLRCommunityTransfer
+ (void)load:(NSString *)address limit:(NSUInteger)size exact:(BOOL)exact
        into:(NSURL *)file timeout:(NSTimeInterval)timeout completion:(NCLRCommunityTransferResult)completion {
    NSURL *url = [NSURL URLWithString:address ?: @""];
    if (![url.scheme isEqualToString:@"https"] || !url.host.length || !size) {
        completion(nil, NCLRT(@"ui.the.download.url.or.file"));
        return;
    }
    NCLRCommunityTransfer *transfer = [self new];
    transfer.original = address;
    transfer.cap = size;
    transfer.exact = exact;
    transfer.completion = completion;
    if (file) {
        NSError *error = nil;
        NSFileManager *files = NSFileManager.defaultManager;
        if (![files createFileAtPath:file.path contents:nil attributes:@{NSFilePosixPermissions: @0600}] ||
            !(transfer.sink = [NSFileHandle fileHandleForWritingToURL:file error:&error])) {
            completion(nil, error.localizedDescription ?: NCLRT(@"ui.unable.to.create.private.download"));
            return;
        }
    } else {
        transfer.body = [NSMutableData data];
    }
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    config.HTTPShouldSetCookies = NO;
    config.HTTPCookieStorage = nil;
    config.URLCredentialStorage = nil;
    config.URLCache = nil;
    config.timeoutIntervalForRequest = MIN(15, timeout);
    config.timeoutIntervalForResource = timeout;
    NSMutableURLRequest *request = [NSMutableURLRequest
        requestWithURL:url cachePolicy:config.requestCachePolicy timeoutInterval:MIN(15, timeout)];
    if (!exact && !file) [request setValue:@"no-cache" forHTTPHeaderField:@"Cache-Control"];
    [request setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
    NSString *version = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"1.0";
    [request setValue:[NSString stringWithFormat:@"KTAN Launcher/%@ (https://nclauncher.top; iOS native)", version]
       forHTTPHeaderField:@"User-Agent"];
    NSOperationQueue *delegateQueue = [NSOperationQueue new];
    delegateQueue.maxConcurrentOperationCount = 1;
    transfer.session = [NSURLSession sessionWithConfiguration:config delegate:transfer delegateQueue:delegateQueue];
    [[transfer.session dataTaskWithRequest:request] resume];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completionHandler {
    BOOL allowed = self.sink && ++self.redirects <= 3 &&
        nclr_community_asset_redirect(self.original.UTF8String, request.URL.absoluteString.UTF8String);
    if (!allowed) self.failure = NCLRT(@"ui.the.server.redirect.is.outside");
    completionHandler(allowed ? request : nil);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response
    completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (id)response : nil;
    if (http.statusCode != 200) {
        if (!self.failure) self.failure = [NSString stringWithFormat:NCLRT(@"ui.server.responded.with.http.ld"), (long)http.statusCode];
    } else if (response.expectedContentLength >= 0 &&
        ((uint64_t)response.expectedContentLength > self.cap ||
         (self.exact && (uint64_t)response.expectedContentLength != self.cap))) {
        self.failure = NCLRT(@"ui.the.response.size.does.not");
    }
    completionHandler(self.failure ? NSURLSessionResponseCancel : NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if (self.failure) return;
    if (data.length > self.cap - self.count) {
        self.failure = NCLRT(@"ui.the.download.exceeds.the.allowed");
    } else {
        self.count += data.length;
        if (self.sink) {
            NSError *error = nil;
            if (![self.sink writeData:data error:&error]) self.failure = error.localizedDescription ?: NCLRT(@"ui.unable.to.write.to.the");
        } else {
            [self.body appendData:data];
        }
    }
    if (self.failure) [task cancel];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    NSError *closeError = nil;
    [self.sink closeAndReturnError:&closeError];
    NSString *failure = self.failure ?: error.localizedDescription ?: closeError.localizedDescription;
    if (!failure && self.exact && self.count != self.cap) failure = NCLRT(@"ui.the.download.did.not.reach");
    self.completion(failure ? nil : self.body, failure);
    [session finishTasksAndInvalidate];
}
@end

@interface NCLRCommunityService : NSObject
@property (nonatomic, strong) dispatch_queue_t worker;
@property (nonatomic, copy) NSString *home;
@property (nonatomic, copy) NSString *platform;
@property (nonatomic, strong) NSURL *support;
@property (nonatomic, assign) NCLRCommunityCore *core;
@property (nonatomic, strong) NSMutableArray<NCLRCommunityResult> *refreshWaiters;
@property (nonatomic, assign) BOOL installing;
+ (instancetype)forHome:(NSString *)home;
- (void)send:(NSDictionary *)request completion:(NCLRCommunityResult)completion;
- (void)refresh:(NCLRCommunityResult)completion;
- (void)installStaged:(NSDictionary *)request willInstall:(dispatch_block_t)willInstall
           completion:(NCLRCommunityResult)completion;
- (void)install:(NSDictionary *)selection completion:(NCLRCommunityResult)completion;
@end

@implementation NCLRCommunityService
+ (instancetype)forHome:(NSString *)home {
    static NCLRCommunityService *service;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        service = [self new];
        service.home = home;
        service.platform = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"ipados" : @"ios";
        service.worker = dispatch_queue_create("dev.zrxmaxlnx.nclr.mods", DISPATCH_QUEUE_SERIAL);
    });
    return service;
}

- (NSDictionary *)invoke:(NSDictionary *)request {
    if (!self.core) {
        NSDictionary *bundle = NSBundle.mainBundle.infoDictionary;
        NSString *key = CommunityString(bundle[@"NCLRCommunityRegistryPublicKey"]);
        if (!key.length) return @{@"error": NCLRT(@"ui.the.registry.public.key.has")};
        NSURL *directory = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                               inDomains:NSUserDomainMask].firstObject;
        if (!directory) return @{@"error": NCLRT(@"ui.unable.to.access.the.app")};
        self.support = [directory URLByAppendingPathComponent:@"nclr-mod-community" isDirectory:YES];
        BOOL hasWasmStandardLibrary =
            [NSBundle.mainBundle URLForResource:@"horizon-wasm-std" withExtension:@"wasm"] != nil ||
            [NSFileManager.defaultManager fileExistsAtPath:[NSBundle.mainBundle.bundlePath
                stringByAppendingPathComponent:@"horizon-wasm-std/manifest.json"]];
        NSMutableDictionary *config = [@{
            @"publicKey": key, @"support": self.support.path, @"gameHome": self.home,
            @"platform": self.platform,
            @"nclrVersion": CommunityString(bundle[@"CFBundleShortVersionString"]) ?: @"",
            @"wasmStandardLibrary": [NSNumber numberWithBool:hasWasmStandardLibrary],
        } mutableCopy];
        NSString *root = CommunityString(bundle[@"NCLRCommunityRegistryRootURL"]);
        if (root.length) config[@"rootUrl"] = root;
        id minimum = bundle[@"NCLRCommunityMinimumRevision"];
        if (minimum) config[@"minimumRevision"] = minimum;
        char *failure = NULL;
        self.core = nclr_community_open(CommunityJSON(config).UTF8String, &failure);
        if (!self.core) return CommunityResult(failure) ?: @{@"error": NCLRT(@"ui.registry.center.initialization.failed")};
        NSURL *staging = [self.support URLByAppendingPathComponent:@"staging" isDirectory:YES];
        for (NSURL *item in [NSFileManager.defaultManager contentsOfDirectoryAtURL:staging
                    includingPropertiesForKeys:@[] options:NSDirectoryEnumerationSkipsHiddenFiles error:nil]) {
            if ([item.pathExtension isEqualToString:@"part"]) [NSFileManager.defaultManager removeItemAtURL:item error:nil];
        }
    }
    return CommunityResult(nclr_community_call(self.core, CommunityJSON(request).UTF8String))
        ?: @{@"error": NCLRT(@"ui.the.registry.center.client.returned")};
}

- (void)send:(NSDictionary *)request completion:(NCLRCommunityResult)completion {
    dispatch_async(self.worker, ^{
        NSDictionary *response = [self invoke:request];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(response[@"value"], response[@"error"]); });
    });
}

- (void)get:(NSString *)url size:(NSUInteger)size exact:(BOOL)exact into:(NSURL *)file
    timeout:(NSTimeInterval)timeout completion:(NCLRCommunityTransferResult)completion {
    [NCLRCommunityTransfer load:url limit:size exact:exact into:file timeout:timeout completion:^(NSData *body, NSString *error) {
        dispatch_async(self.worker, ^{ completion(body, error); });
    }];
}

- (void)getText:(NSString *)url size:(NSUInteger)size exact:(BOOL)exact
     completion:(void (^)(NSString *, NSString *))completion {
    [self get:url size:size exact:exact into:nil timeout:25 completion:^(NSData *data, NSString *error) {
        NSString *body = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
        completion(body, error ?: (body ? nil : NCLRT(@"ui.the.registry.center.response.is")));
    }];
}

- (void)finishRefresh:(NSDictionary *)response {
    NSArray<NCLRCommunityResult> *waiters = self.refreshWaiters;
    self.refreshWaiters = nil;
    for (NCLRCommunityResult waiter in waiters) waiter(response[@"value"], response[@"error"]);
}

- (void)refreshOnWorker:(NCLRCommunityResult)completion {
    if (self.refreshWaiters) {
        [self.refreshWaiters addObject:[completion copy]];
        return;
    }
    self.refreshWaiters = [NSMutableArray arrayWithObject:[completion copy]];
    NSDictionary *root = [self invoke:@{@"op": @"root"}];
    if (root[@"error"]) { [self finishRefresh:root]; return; }
    [self getText:root[@"value"][@"url"] size:[root[@"value"][@"limit"] unsignedIntegerValue] exact:NO
       completion:^(NSString *envelope, NSString *error) {
        if (error) { [self finishRefresh:@{@"error": error}]; return; }
        NSDictionary *targets = [self invoke:@{@"op": @"targets", @"envelope": envelope}];
        if (targets[@"error"]) { [self finishRefresh:targets]; return; }
        if ([targets[@"value"][@"unchanged"] boolValue]) { [self finishRefresh:targets]; return; }
        NSDictionary *catalog = targets[@"value"][@"catalog"];
        NSDictionary *revocations = targets[@"value"][@"revocations"];
        dispatch_group_t artifacts = dispatch_group_create();
        __block NSString *catalogBody;
        __block NSString *revocationsBody;
        __block NSString *failure;
        dispatch_group_enter(artifacts);
        [self getText:catalog[@"url"] size:[catalog[@"size"] unsignedIntegerValue] exact:YES
           completion:^(NSString *body, NSString *error) {
            catalogBody = body;
            failure = failure ?: error;
            dispatch_group_leave(artifacts);
        }];
        dispatch_group_enter(artifacts);
        [self getText:revocations[@"url"] size:[revocations[@"size"] unsignedIntegerValue] exact:YES
           completion:^(NSString *body, NSString *error) {
            revocationsBody = body;
            failure = failure ?: error;
            dispatch_group_leave(artifacts);
        }];
        dispatch_group_notify(artifacts, self.worker, ^{
            [self finishRefresh:failure ? @{@"error": failure} : [self invoke:@{
                @"op": @"accept", @"envelope": envelope, @"catalog": catalogBody, @"revocations": revocationsBody,
            }]];
        });
    }];
}

- (void)refresh:(NCLRCommunityResult)completion {
    dispatch_async(self.worker, ^{
        [self refreshOnWorker:^(NSDictionary *value, NSString *error) {
            NSString *failure = error ?: [self invoke:@{@"op": @"inventory"}][@"error"];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(failure ? nil : value, failure); });
        }];
    });
}

- (void)installStaged:(NSDictionary *)request willInstall:(dispatch_block_t)willInstall
           completion:(NCLRCommunityResult)completion {
    dispatch_async(self.worker, ^{
        [self refreshOnWorker:^(NSDictionary *unused, NSString *error) {
            if (!error) dispatch_async(dispatch_get_main_queue(), willInstall);
            NSDictionary *result = error ? @{@"error": error} : [self invoke:request];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(result[@"value"], result[@"error"]); });
        }];
    });
}

- (NSDictionary *)request:(NSString *)op selection:(NSDictionary *)selection staging:(NSURL *)stage {
    NSMutableDictionary *request = [selection mutableCopy];
    request[@"op"] = op;
    if (stage) request[@"staging"] = stage.path;
    return request;
}

- (void)downloadFrom:(NSArray<NSString *> *)urls index:(NSUInteger)index size:(NSUInteger)size
           selection:(NSDictionary *)selection deadline:(NSTimeInterval)deadline
           lastError:(NSString *)lastError completion:(NCLRCommunityResult)completion {
    NSTimeInterval remaining = deadline - NSProcessInfo.processInfo.systemUptime;
    if (index >= urls.count || remaining <= 0) {
        completion(nil, lastError ?: NCLRT(@"ui.there.are.currently.no.trusted"));
        return;
    }
    NSURL *staging = [self.support URLByAppendingPathComponent:@"staging" isDirectory:YES];
    NSURL *file = [staging URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"part"]];
    [self get:urls[index] size:size exact:YES into:file timeout:MIN(45, remaining) completion:^(NSData *unused, NSString *transportError) {
        NSString *failure = transportError;
        if (!failure) failure = [self invoke:[self request:@"verifyDownload" selection:selection staging:file]][@"error"];
        if (failure) {
            [NSFileManager.defaultManager removeItemAtURL:file error:nil];
            [self downloadFrom:urls index:index + 1 size:size selection:selection deadline:deadline
                      lastError:failure completion:completion];
            return;
        }
        // Start a new root check immediately before promoting the staged file.
        [self refreshOnWorker:^(NSDictionary *unused, NSString *error) {
            NSDictionary *installed = error ? @{@"error": error} :
                [self invoke:[self request:@"install" selection:selection staging:file]];
            [NSFileManager.defaultManager removeItemAtURL:file error:nil];
            completion(installed[@"value"], installed[@"error"]);
        }];
    }];
}

- (void)install:(NSDictionary *)selection completion:(NCLRCommunityResult)completion {
    dispatch_async(self.worker, ^{
        if (self.installing) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, NCLRT(@"ui.another.module.installation.is.in")); });
            return;
        }
        self.installing = YES;
        NCLRCommunityResult finish = ^(NSDictionary *value, NSString *error) {
            self.installing = NO;
            dispatch_async(dispatch_get_main_queue(), ^{ completion(value, error); });
        };
        [self refreshOnWorker:^(NSDictionary *unused, NSString *error) {
            NSString *failure = error ?: [self invoke:@{@"op": @"inventory"}][@"error"];
            if (failure) { finish(nil, failure); return; }
            NSDictionary *plan = [self invoke:[self request:@"plan" selection:selection staging:nil]];
            if (plan[@"error"]) { finish(nil, plan[@"error"]); return; }
            [self downloadFrom:plan[@"value"][@"urls"] index:0 size:[plan[@"value"][@"size"] unsignedIntegerValue]
                     selection:selection deadline:NSProcessInfo.processInfo.systemUptime + 100
                     lastError:nil completion:finish];
        }];
    });
}
@end

void NCLRCommunityCoreRequest(NSString *home, NSDictionary *request,
                              NCLRCommunityCompletion completion) {
    if (!completion) return;
    [[NCLRCommunityService forHome:home] send:request ?: @{} completion:completion];
}

void NCLRCommunityRefreshCatalog(NSString *home, NCLRCommunityCompletion completion) {
    if (!completion) return;
    [[NCLRCommunityService forHome:home] refresh:completion];
}

void NCLRCommunityInstallStaged(NSString *home, NSDictionary *request,
                                dispatch_block_t willInstall, NCLRCommunityCompletion completion) {
    if (!completion) return;
    NSMutableDictionary *install = [request mutableCopy];
    install[@"op"] = @"install";
    [[NCLRCommunityService forHome:home] installStaged:install willInstall:willInstall completion:completion];
}

NSDictionary *NCLRLocalModInfo(NSString *path) {
    return CommunityResult(horizon_ios_local_mod_info(path.fileSystemRepresentation));
}

NSDictionary *NCLRModTargetVersions(void) {
    return CommunityResult(horizon_ios_mod_target_versions()) ?: @{};
}

BOOL NCLRCommunityValidateResourceArchive(NSString *path, NSString **error) {
    if (path.length == 0) {
        if (error) *error = @"Resource archive path is empty.";
        return NO;
    }
    NSDictionary *result = CommunityResult(nclr_community_validate_archive(path.UTF8String));
    NSString *failure = CommunityString(result[@"error"]);
    if (failure) {
        if (error) *error = failure;
        return NO;
    }
    if (!result[@"value"]) {
        if (error) *error = @"Resource archive validation failed.";
        return NO;
    }
    return YES;
}

void NCLRCommunityRevocations(NSString *home, void (^completion)(NSArray<NSDictionary *> *)) {
    NCLRCommunityService *service = [NCLRCommunityService forHome:home];
    NCLRCommunityResult showWarnings = ^(NSDictionary *value, NSString *error) {
        if (value) completion(value[@"items"] ?: @[]);
    };
    [service send:@{@"op": @"inventory"} completion:^(NSDictionary *unused, NSString *inventoryError) {
        if (inventoryError) return;
        [service send:@{@"op": @"warnings"} completion:showWarnings];
        [service refresh:^(NSDictionary *unused, NSString *error) {
            if (!error) [service send:@{@"op": @"warnings"} completion:showWarnings];
        }];
    }];
}

static UITableViewCell *CommunityCell(NSString *title, NSString *detail, BOOL actionable) {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = title;
    content.secondaryText = detail;
    content.textProperties.numberOfLines = 0;
    content.secondaryTextProperties.numberOfLines = 0;
    cell.contentConfiguration = content;
    cell.accessoryType = actionable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.selectionStyle = actionable ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    return cell;
}

@interface NCLRCommunityProject : UITableViewController
@property (nonatomic, strong) NSDictionary *project;
@property (nonatomic, copy) NSString *requestedVersion;
@property (nonatomic, strong) NCLRCommunityService *service;
@property (nonatomic, copy) dispatch_block_t onChange;
@property (nonatomic, assign) BOOL installing;
@property (nonatomic, copy) NSString *status;
@end

@implementation NCLRCommunityProject
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeBottom; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.project[@"name"];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 58;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    NSString *requested = self.requestedVersion;
    self.requestedVersion = nil;
    if (!requested.length) return;
    NSArray *versions = self.project[@"versions"];
    NSUInteger row = [versions indexOfObjectPassingTest:^BOOL(NSDictionary *version, NSUInteger i, BOOL *stop) {
        return [version[@"version"] isEqual:requested];
    }];
    if (row != NSNotFound) {
        [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:1]
                            atScrollPosition:UITableViewScrollPositionTop animated:NO];
    } else {
        self.status = [NSString stringWithFormat:NCLRT(@"ui.the.registry.does.not.have"), requested];
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : [self.project[@"versions"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? NCLRT(@"ui.projects") : NCLRT(@"ui.versions");
}

- (BOOL)canInstall:(NSDictionary *)version {
    return !self.installing && [version[@"available"] boolValue] && [version[@"supportedDevice"] boolValue] &&
        ![version[@"version"] isEqual:CommunityString(self.project[@"installed"])];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)row {
    if (row.section == 0) {
        NSMutableArray *lines = [NSMutableArray arrayWithObject:self.project[@"summary"]];
        NSArray *authors = self.project[@"authors"];
        if (authors.count) [lines addObject:[authors componentsJoinedByString:@"、"]];
        if ([self.project[@"license"] length]) [lines addObject:self.project[@"license"]];
        NSString *installed = CommunityString(self.project[@"installed"]);
        if (installed.length) [lines addObject:[NCLRT(@"ui.installed.2") stringByAppendingString:installed]];
        NSString *description = CommunityString(self.project[@"description"]);
        if (description.length) [lines addObject:description];
        if (self.status.length) [lines addObject:self.status];
        return CommunityCell(self.project[@"name"], [lines componentsJoinedByString:@"\n\n"], NO);
    }
    NSDictionary *version = self.project[@"versions"][row.row];
    NSString *number = version[@"version"];
    NSString *size = [NSByteCountFormatter stringFromByteCount:[version[@"size"] longLongValue]
                                                   countStyle:NSByteCountFormatterCountStyleFile];
    NSString *state = nil;
    NSString *revocation = CommunityString(version[@"revocation"]);
    if (![version[@"available"] boolValue]) state = revocation ? [NCLRT(@"ui.withdrawn") stringByAppendingString:revocation] : NCLRT(@"ui.unavailable");
    else if (![version[@"supportedDevice"] boolValue]) state = NCLRT(@"ui.this.device.cannot.be.installed");
    else if ([number isEqual:CommunityString(self.project[@"installed"])]) state = NCLRT(@"ui.installed");
    else state = NCLRT(@"ui.installable");
    NSString *requirements = [NSString stringWithFormat:@"Minecraft %@ · API %@ · %@",
        [version[@"gameVersions"] componentsJoinedByString:@", "], version[@"apiVersion"],
        [version[@"platforms"] componentsJoinedByString:@", "]];
    NSMutableArray *detail = [NSMutableArray arrayWithArray:@[
        [NSString stringWithFormat:@"%@ · %@ · %@", version[@"channel"], size, state],
        requirements, version[@"publishedAt"],
    ]];
    if ([version[@"versionMismatch"] boolValue]) [detail addObject:NCLRT(@"ui.versions.do.not.match.and")];
    if ([version[@"changelog"] length]) [detail addObject:version[@"changelog"]];
    return CommunityCell(number, [detail componentsJoinedByString:@"\n"], [self canInstall:version]);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)row {
    [tableView deselectRowAtIndexPath:row animated:YES];
    if (row.section != 1) return;
    NSDictionary *version = self.project[@"versions"][row.row];
    if (![self canInstall:version]) return;
    NSString *installed = CommunityString(self.project[@"installed"]);
    NSString *size = [NSByteCountFormatter stringFromByteCount:[version[@"size"] longLongValue]
                                                   countStyle:NSByteCountFormatterCountStyleFile];
    NSString *capabilities = [version[@"capabilities"] componentsJoinedByString:@", "];
    NSString *message = [NSString stringWithFormat:
        NCLRT(@"ui.n.capability.statement.n.sha"),
        version[@"version"], size, capabilities.length ? capabilities : NCLRT(@"ui.none"), version[@"sha256"],
        installed.length ? NCLRT(@"ui.the.existing.version.will.only")
                         : NCLRT(@"ui.can.be.enabled.on.the")];
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:self.project[@"name"]
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.cancel") style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:installed ? NCLRT(@"ui.download.replace") : NCLRT(@"ui.download.and.install")
        style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [self installVersion:version installed:installed];
        }]];
    [self presentViewController:confirm animated:!UIAccessibilityIsReduceMotionEnabled() completion:nil];
}

- (void)installVersion:(NSDictionary *)version installed:(NSString *)installed {
    self.installing = YES;
    self.navigationController.modalInPresentation = YES;
    self.navigationItem.hidesBackButton = YES;
    self.navigationController.interactivePopGestureRecognizer.enabled = NO;
    self.status = NCLRT(@"ui.downloading.and.verifying.mod");
    self.navigationItem.prompt = self.status;
    [self.tableView reloadData];
    [self.service install:@{
        @"id": self.project[@"id"], @"version": version[@"version"], @"sha256": version[@"sha256"],
        @"installed": installed ?: (id)NSNull.null,
    } completion:^(NSDictionary *value, NSString *error) {
        self.installing = NO;
        self.navigationController.modalInPresentation = NO;
        self.navigationItem.hidesBackButton = NO;
        self.navigationController.interactivePopGestureRecognizer.enabled = YES;
        self.navigationItem.prompt = nil;
        if (error) {
            self.status = [NCLRT(@"ui.installation.was.unsuccessful.2") stringByAppendingString:error];
            [self.tableView reloadData];
            UIAlertController *failed = [UIAlertController alertControllerWithTitle:NCLRT(@"ui.installation.was.unsuccessful")
                message:error preferredStyle:UIAlertControllerStyleAlert];
            [failed addAction:[UIAlertAction actionWithTitle:NCLRT(@"ui.ok") style:UIAlertActionStyleDefault handler:nil]];
            if (self.view.window) [self presentViewController:failed animated:YES completion:nil];
            return;
        }
        self.status = [value[@"enabled"] boolValue] ? NCLRT(@"ui.installation.complete.the.module.has") : NCLRT(@"ui.installation.complete.can.be.enabled");
        [self.service send:@{@"op": @"project", @"id": self.project[@"id"]} completion:^(NSDictionary *project, NSString *unused) {
            if (project) self.project = project;
            [self.tableView reloadData];
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.status);
        }];
        if (self.onChange) self.onChange();
    }];
}
@end

@interface NCLRCommunityBrowser : UITableViewController <UISearchResultsUpdating>
@property (nonatomic, strong) NCLRCommunityService *service;
@property (nonatomic, strong) NSDictionary *route;
@property (nonatomic, copy) dispatch_block_t onChange;
@property (nonatomic, strong) NSDictionary *catalog;
@property (nonatomic, strong) NSArray<NSDictionary *> *items;
@property (nonatomic, copy) NSString *category;
@property (nonatomic, copy) NSString *status;
@property (nonatomic, assign) BOOL updating;
@property (nonatomic, assign) NSUInteger page;
@property (nonatomic, assign) NSUInteger querySerial;
@end

@implementation NCLRCommunityBrowser
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeBottom; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = NCLRT(@"ui.modding.community");
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56;
    self.definesPresentationContext = YES;
    UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:nil];
    search.searchResultsUpdater = self;
    search.obscuresBackgroundDuringPresentation = NO;
    search.searchBar.placeholder = NCLRT(@"ui.search.by.name.author.or");
    self.navigationItem.searchController = search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    self.refreshControl = [UIRefreshControl new];
    [self.refreshControl addTarget:self action:@selector(refreshRegistry) forControlEvents:UIControlEventValueChanged];
    [self updateFilterMenu];
    [self refreshRegistry];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.updating) [self loadPage:0];
}

- (void)close {
    [self dismissViewControllerAnimated:!UIAccessibilityIsReduceMotionEnabled() completion:nil];
}

- (void)updateFilterMenu {
    __weak typeof(self) weakSelf = self;
    UIAction *all = [UIAction actionWithTitle:NCLRT(@"ui.all.categories") image:nil identifier:nil handler:^(__unused UIAction *action) {
        weakSelf.category = nil;
        [weakSelf loadPage:0];
    }];
    all.state = self.category ? UIMenuElementStateOff : UIMenuElementStateOn;
    NSMutableArray<UIMenuElement *> *categories = [NSMutableArray arrayWithObject:all];
    for (NSDictionary *category in self.catalog[@"categories"]) {
        NSString *idValue = category[@"id"];
        NSString *name = CommunityString(category[@"nameZh"]) ?: category[@"name"];
        UIAction *filter = [UIAction actionWithTitle:name image:nil identifier:nil handler:^(__unused UIAction *action) {
            weakSelf.category = idValue;
            [weakSelf loadPage:0];
        }];
        filter.state = [idValue isEqual:self.category] ? UIMenuElementStateOn : UIMenuElementStateOff;
        [categories addObject:filter];
    }
    UIAction *refresh = [UIAction actionWithTitle:NCLRT(@"ui.refresh.registry.center") image:nil identifier:nil handler:^(__unused UIAction *action) {
        [weakSelf refreshRegistry];
    }];
    UIMenu *menu = [UIMenu menuWithTitle:NCLRT(@"ui.modding.community") children:@[
        [UIMenu menuWithTitle:NCLRT(@"ui.category") children:categories], refresh,
    ]];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:NCLRT(@"ui.filter") menu:menu];
}

- (void)refreshRegistry {
    if (self.updating) return;
    self.updating = YES;
    self.status = NCLRT(@"ui.verifying.the.registry.center");
    [self loadPage:0];
    [self.service refresh:^(NSDictionary *unused, NSString *error) {
        self.updating = NO;
        [self.refreshControl endRefreshing];
        self.status = error;
        [self loadPage:0];
        [self openPendingRoute];
    }];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)controller { [self loadPage:0]; }

- (void)loadPage:(NSUInteger)page {
    NSUInteger serial = ++self.querySerial;
    [self.service send:@{
        @"op": @"view", @"query": self.navigationItem.searchController.searchBar.text ?: @"",
        @"category": self.category ?: (id)NSNull.null, @"compatibleOnly": @NO, @"page": @(page),
    } completion:^(NSDictionary *value, NSString *error) {
        if (serial != self.querySerial) return;
        self.catalog = value;
        if (error && !self.updating) self.status = error;
        NSArray *results = value[@"projects"] ?: @[];
        self.items = page ? [self.items arrayByAddingObjectsFromArray:results] : results;
        self.page = page;
        [self updateFilterMenu];
        [self.tableView reloadData];
    }];
}

- (void)openPendingRoute {
    if (!self.route || self.updating) return;
    NSDictionary *route = self.route;
    self.route = nil;
    [self openProject:route[@"id"] version:CommunityString(route[@"version"])];
}

- (void)openProject:(NSString *)projectID version:(NSString *)version {
    [self.service send:@{@"op": @"project", @"id": projectID} completion:^(NSDictionary *project, NSString *error) {
        if (!self.view.window) return;
        if (error) {
            self.status = error;
            [self.tableView reloadData];
            return;
        }
        NCLRCommunityProject *detail = [[NCLRCommunityProject alloc] initWithStyle:UITableViewStyleInsetGrouped];
        detail.service = self.service;
        detail.project = project;
        detail.requestedVersion = version;
        detail.onChange = self.onChange;
        self.navigationItem.searchController.active = NO;
        [self.navigationController pushViewController:detail animated:!UIAccessibilityIsReduceMotionEnabled()];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : self.items.count + ([self.catalog[@"hasMore"] boolValue] ? 1 : 0);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)row {
    if (row.section == 0) {
        NSNumber *revision = self.catalog[@"revision"];
        NSArray *warnings = self.catalog[@"warnings"];
        NSMutableArray *lines = [NSMutableArray array];
        if (self.status.length) [lines addObject:self.status];
        if (revision) [lines addObject:[NSString stringWithFormat:NCLRT(@"ui.verified.revision.minecraft.api"),
            revision, self.catalog[@"game"], self.catalog[@"api"]]];
        if (warnings.count) [lines addObject:[NSString stringWithFormat:NCLRT(@"ui.lu.local.mod.versions.have"), (unsigned long)warnings.count]];
        if (!self.items.count && !self.updating && revision) [lines addObject:NCLRT(@"ui.no.items.meet.the.criteria")];
        return CommunityCell(@"NCLR Mods", [lines componentsJoinedByString:@"\n"], NO);
    }
    if (row.row == (NSInteger)self.items.count) return CommunityCell(NCLRT(@"ui.load.more"), nil, YES);
    NSDictionary *project = self.items[row.row];
    NSString *installed = CommunityString(project[@"installed"]);
    NSString *update = CommunityString(project[@"update"]);
    NSString *details = project[@"summary"];
    if (installed) details = [details stringByAppendingFormat:NCLRT(@"ui.n.installed"), installed,
        update ? [NSString stringWithFormat:NCLRT(@"ui.updated.to"), update] : @""];
    return CommunityCell(project[@"name"], details, YES);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)row {
    [tableView deselectRowAtIndexPath:row animated:YES];
    if (row.section != 1) return;
    if (row.row == (NSInteger)self.items.count) [self loadPage:self.page + 1];
    else [self openProject:self.items[row.row][@"id"] version:nil];
}
@end

@interface NCLRCommunityNavigationController : UINavigationController
@end

@implementation NCLRCommunityNavigationController
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeBottom; }
@end

BOOL NCLRShowModCommunity(UIViewController *presenter, NSString *home, NSDictionary *route, dispatch_block_t onChange) {
    UIViewController *presented = presenter.presentedViewController;
    if ([presented isKindOfClass:UINavigationController.class]) {
        UINavigationController *navigation = (id)presented;
        UIViewController *root = navigation.viewControllers.firstObject;
        if ([root isKindOfClass:NCLRCommunityBrowser.class] && route && !navigation.modalInPresentation) {
            if (navigation.topViewController.presentedViewController) return NO;
            NCLRCommunityBrowser *browser = (id)root;
            [navigation popToRootViewControllerAnimated:NO];
            browser.route = route;
            [browser openPendingRoute];
            return YES;
        }
    }
    if (presented || presenter.view.window.hidden || !presenter.view.window) return NO;
    NCLRCommunityBrowser *browser = [[NCLRCommunityBrowser alloc] initWithStyle:UITableViewStyleInsetGrouped];
    browser.service = [NCLRCommunityService forHome:home];
    browser.onChange = onChange;
    browser.route = route;
    UINavigationController *navigation = [[NCLRCommunityNavigationController alloc] initWithRootViewController:browser];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:navigation animated:!UIAccessibilityIsReduceMotionEnabled() completion:nil];
    return YES;
}
