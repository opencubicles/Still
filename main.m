#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <stdio.h>
#include <string.h>

static NSString *const AppName = @"Still";

static BOOL IsLocal(NSString *host) {
    host = host.lowercaseString;
    return [host isEqualToString:@"localhost"] || [host isEqualToString:@"127.0.0.1"] ||
           [host isEqualToString:@"::1"] || [host isEqualToString:@"[::1]"];
}

static BOOL IsAllowedURL(NSURL *url) {
    if (!url) return NO;
    NSString *scheme = url.scheme.lowercaseString;
    if ([url.absoluteString isEqualToString:@"about:blank"]) return YES;
    if (url.host.length == 0 || url.user.length || url.password.length) return NO;
    return [scheme isEqualToString:@"https"] || ([scheme isEqualToString:@"http"] && IsLocal(url.host));
}

static NSURL *CleanURL(NSURL *url) {
    if (!url) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:YES];
    if (!parts.percentEncodedQuery.length) return url;
    // Filter individual encoded fields without rewriting the remaining query.
    // Skip recognized signed URLs entirely so signed requests remain intact.
    NSSet *signedNames = [NSSet setWithArray:@[@"signature", @"sig", @"x-amz-signature", @"x-goog-signature",
                                               @"policy", @"key-pair-id", @"x-amz-credential"]];
    NSSet *trackingNames = [NSSet setWithArray:@[@"fbclid", @"gclid", @"dclid", @"gbraid", @"wbraid",
        @"msclkid", @"ttclid", @"twclid", @"igshid", @"mc_eid", @"_ga", @"_gl", @"yclid", @"li_fat_id"]];
    NSMutableArray *kept = [NSMutableArray array];
    BOOL changed = NO;
    for (NSString *field in [parts.percentEncodedQuery componentsSeparatedByString:@"&"]) {
        NSString *rawKey = [field componentsSeparatedByString:@"="].firstObject;
        NSString *key = (rawKey.stringByRemovingPercentEncoding ?: rawKey).lowercaseString;
        if ([signedNames containsObject:key]) return url;
        if ([trackingNames containsObject:key] || [key hasPrefix:@"utm_"]) changed = YES;
        else [kept addObject:field];
    }
    if (!changed) return url;
    parts.percentEncodedQuery = kept.count ? [kept componentsJoinedByString:@"&"] : nil;
    return parts.URL ?: url;
}

static NSURL *URLForInput(NSString *input) {
    NSString *s = [input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!s.length) return nil;
    NSString *lower = s.lowercaseString;
    if ([lower isEqualToString:@"about:blank"]) return [NSURL URLWithString:@"about:blank"];
    if ([s containsString:@"://"]) {
        NSURLComponents *c = [NSURLComponents componentsWithString:s];
        if ([c.scheme.lowercaseString isEqualToString:@"http"] && !IsLocal(c.host)) c.scheme = @"https";
        NSURL *url = c.URL;
        return IsAllowedURL(url) ? CleanURL(url) : nil;
    }
    // Common local development URLs without an explicit scheme.
    BOOL local = [lower isEqualToString:@"localhost"] || [lower hasPrefix:@"localhost:"] ||
                 [lower hasPrefix:@"localhost/"] || [lower isEqualToString:@"127.0.0.1"] ||
                 [lower hasPrefix:@"127.0.0.1:"] || [lower hasPrefix:@"127.0.0.1/"] ||
                 [lower hasPrefix:@"[::1]"];
    if (local && [s rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location == NSNotFound) {
        NSURL *url = [NSURL URLWithString:[@"http://" stringByAppendingString:s]];
        return IsAllowedURL(url) ? CleanURL(url) : nil;
    }
    // Only treat a host-like input as a URL. Everything else is an explicit search.
    if ([s rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location == NSNotFound) {
        NSURLComponents *c = [NSURLComponents componentsWithString:[@"https://" stringByAppendingString:s]];
        if ([c.host containsString:@"."] && IsAllowedURL(c.URL)) return CleanURL(c.URL);
        if ([lower hasPrefix:@"javascript:"] || [lower hasPrefix:@"data:"] || [lower hasPrefix:@"file:"] ||
            [lower hasPrefix:@"mailto:"] || [lower hasPrefix:@"about:"]) return nil;
    }
    NSURLComponents *search = [NSURLComponents componentsWithString:@"https://duckduckgo.com/"];
    search.queryItems = @[[NSURLQueryItem queryItemWithName:@"q" value:s]];
    return search.URL;
}

static void CompileRule(NSString *name, void (^completion)(WKContentRuleList *, NSError *)) {
    NSURL *file = [NSBundle.mainBundle URLForResource:name withExtension:@"json"];
    NSError *error = nil;
    NSString *json = file ? [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:&error] : nil;
    if (!json) {
        completion(nil, error ?: [NSError errorWithDomain:@"Still" code:1
            userInfo:@{NSLocalizedDescriptionKey: @"Bundled privacy rules are missing."}]);
        return;
    }
    [WKContentRuleListStore.defaultStore compileContentRuleListForIdentifier:name
        encodedContentRuleList:json completionHandler:completion];
}

@interface BrowserController : NSWindowController <WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, NSWindowDelegate>
@property(nonatomic,strong) WKContentRuleList *privacyRules;
@property(nonatomic,strong) WKContentRuleList *lockdownRules;
@property(nonatomic,strong) WKWebView *web;
@property(nonatomic,strong) NSTextField *address;
@property(nonatomic,strong) NSTextField *status;
@property(nonatomic,strong) NSButton *backButton;
@property(nonatomic,strong) NSButton *forwardButton;
@property(nonatomic,strong) NSButton *reloadButton;
@property(nonatomic,strong) NSButton *privacyButton;
@property(nonatomic,strong) NSMutableSet<WKDownload *> *downloads;
@property(nonatomic) BOOL lockdown;
@property(nonatomic,strong) NSView *pageContainer;
@property(nonatomic,copy) void (^onClose)(BrowserController *);
- (instancetype)initWithPrivacyRules:(WKContentRuleList *)rules lockdownRules:(WKContentRuleList *)lockdownRules;
- (void)focusAddress:(id)sender;
- (void)goBack:(id)sender;
- (void)goForward:(id)sender;
- (void)reload:(id)sender;
- (void)resetSession:(id)sender;
- (void)toggleLockdown:(id)sender;
@end

@implementation BrowserController

- (NSButton *)button:(NSString *)symbol label:(NSString *)label action:(SEL)action {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:label];
    NSButton *button = [NSButton buttonWithImage:image target:self action:action];
    button.bezelStyle = NSBezelStyleTexturedRounded;
    button.toolTip = label;
    button.accessibilityLabel = label;
    [button.widthAnchor constraintEqualToConstant:36].active = YES;
    [button.heightAnchor constraintEqualToConstant:30].active = YES;
    return button;
}

- (instancetype)initWithPrivacyRules:(WKContentRuleList *)rules lockdownRules:(WKContentRuleList *)lockdownRules {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 710)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    self = [super initWithWindow:window];
    if (!self) return nil;
    self.privacyRules = rules;
    self.lockdownRules = lockdownRules;
    self.downloads = [NSMutableSet set];
    window.title = AppName;
    window.minSize = NSMakeSize(520, 360);
    window.restorable = NO;
    window.tabbingMode = NSWindowTabbingModeDisallowed;
    window.releasedWhenClosed = NO;
    window.delegate = self;
    [window center];

    NSView *root = window.contentView;
    self.backButton = [self button:@"chevron.left" label:@"Back (⌘[)" action:@selector(goBack:)];
    self.forwardButton = [self button:@"chevron.right" label:@"Forward (⌘])" action:@selector(goForward:)];
    self.reloadButton = [self button:@"arrow.clockwise" label:@"Reload (⌘R)" action:@selector(reload:)];
    self.address = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.address.placeholderString = @"Enter address or search";
    self.address.font = [NSFont systemFontOfSize:14];
    self.address.target = self;
    self.address.action = @selector(go:);
    self.address.cell.usesSingleLineMode = YES;
    self.address.cell.scrollable = YES;
    self.address.accessibilityLabel = @"Address or search";
    [self.address.heightAnchor constraintEqualToConstant:30].active = YES;
    [self.address setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.address setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.privacyButton = [NSButton buttonWithTitle:@"Private" image:[NSImage imageWithSystemSymbolName:@"shield.lefthalf.filled"
          accessibilityDescription:nil] target:self action:@selector(showPrivacy:)];
    self.privacyButton.bezelStyle = NSBezelStyleTexturedRounded;
    self.privacyButton.toolTip = @"Privacy controls";
    [self.privacyButton.heightAnchor constraintEqualToConstant:30].active = YES;
    [self.privacyButton setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *bar = [NSStackView stackViewWithViews:@[self.backButton, self.forwardButton,
        self.reloadButton, self.address, self.privacyButton]];
    bar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    bar.alignment = NSLayoutAttributeCenterY;
    bar.spacing = 7;
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:bar];

    NSBox *line = [[NSBox alloc] initWithFrame:NSZeroRect];
    line.boxType = NSBoxSeparator;
    line.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:line];
    self.pageContainer = [[NSView alloc] initWithFrame:NSZeroRect];
    self.pageContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:self.pageContainer];
    self.status = [NSTextField labelWithString:@"Ready · no app telemetry"];
    self.status.font = [NSFont systemFontOfSize:11];
    self.status.textColor = NSColor.secondaryLabelColor;
    self.status.lineBreakMode = NSLineBreakByTruncatingTail;
    self.status.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:self.status];

    [NSLayoutConstraint activateConstraints:@[
      [bar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:10],
      [bar.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-10],
      [bar.topAnchor constraintEqualToAnchor:root.topAnchor constant:9],
      [bar.heightAnchor constraintEqualToConstant:30],
      [line.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:9],
      [line.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
      [line.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
      [line.heightAnchor constraintEqualToConstant:1],
      [self.pageContainer.topAnchor constraintEqualToAnchor:line.bottomAnchor],
      [self.pageContainer.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
      [self.pageContainer.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
      [self.pageContainer.bottomAnchor constraintEqualToAnchor:self.status.topAnchor constant:-5],
      [self.status.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
      [self.status.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],
      [self.status.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-5],
      [self.status.heightAnchor constraintEqualToConstant:15]
    ]];
    [self createFreshWebView];
    return self;
}

- (void)createFreshWebView {
    if (self.web) {
        [self.web stopLoading];
        self.web.navigationDelegate = nil;
        self.web.UIDelegate = nil;
        [self.web removeFromSuperview];
    }
    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    config.preferences.javaScriptCanOpenWindowsAutomatically = NO;
    [config.userContentController addContentRuleList:self.privacyRules];
    if (self.lockdown) [config.userContentController addContentRuleList:self.lockdownRules];
    self.web = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
    self.web.navigationDelegate = self;
    self.web.UIDelegate = self;
    self.web.allowsBackForwardNavigationGestures = YES;
    self.web.translatesAutoresizingMaskIntoConstraints = NO;
    [self.pageContainer addSubview:self.web];
    [NSLayoutConstraint activateConstraints:@[
        [self.web.topAnchor constraintEqualToAnchor:self.pageContainer.topAnchor],
        [self.web.bottomAnchor constraintEqualToAnchor:self.pageContainer.bottomAnchor],
        [self.web.leadingAnchor constraintEqualToAnchor:self.pageContainer.leadingAnchor],
        [self.web.trailingAnchor constraintEqualToAnchor:self.pageContainer.trailingAnchor]
    ]];
    self.address.stringValue = @"";
    self.status.stringValue = self.lockdown ? @"Lockdown · cross-site web requests blocked" : @"Ready · private session";
    [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]]];
    [self updateButtons];
    [self.window makeFirstResponder:self.address];
}

- (void)updateButtons {
    self.backButton.enabled = self.web.canGoBack;
    self.forwardButton.enabled = self.web.canGoForward;
    self.reloadButton.image = [NSImage imageWithSystemSymbolName:(self.web.loading ? @"xmark" : @"arrow.clockwise") accessibilityDescription:nil];
    self.reloadButton.toolTip = self.web.loading ? @"Stop loading" : @"Reload (⌘R)";
}

- (void)go:(id)sender {
    (void)sender;
    NSURL *url = URLForInput(self.address.stringValue);
    if (!url) { self.status.stringValue = @"Blocked or invalid address. Use HTTPS or local HTTP."; return; }
    [self.web loadRequest:[NSURLRequest requestWithURL:url]];
    [self.window makeFirstResponder:self.web];
}

- (void)focusAddress:(id)sender {
    (void)sender; [self.window makeFirstResponder:self.address]; [self.address selectText:nil];
}
- (void)goBack:(id)sender { (void)sender; if (self.web.canGoBack) [self.web goBack]; }
- (void)goForward:(id)sender { (void)sender; if (self.web.canGoForward) [self.web goForward]; }
- (void)reload:(id)sender { (void)sender; if (self.web.loading) { [self.web stopLoading]; self.status.stringValue = @"Stopped"; } else [self.web reload]; [self updateButtons]; }

- (void)resetSession:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Clear this private session?";
    alert.informativeText = @"The current page, in-memory history, cookies and site storage will be discarded. Saved downloads are not deleted.";
    [alert addButtonWithTitle:@"Clear"];
    [alert addButtonWithTitle:@"Cancel"];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response == NSAlertFirstButtonReturn) {
            for (WKDownload *download in self.downloads.allObjects) [download cancel:^(NSData *data) { (void)data; }];
            [self.downloads removeAllObjects];
            [self createFreshWebView];
        }
    }];
}

- (void)toggleLockdown:(id)sender {
    (void)sender;
    [self.web stopLoading];
    self.lockdown = !self.lockdown;
    WKUserContentController *controller = self.web.configuration.userContentController;
    if (self.lockdown) [controller addContentRuleList:self.lockdownRules];
    else [controller removeContentRuleList:self.lockdownRules];
    self.privacyButton.title = self.lockdown ? @"Lockdown" : @"Private";
    if (self.web.URL && IsAllowedURL(self.web.URL)) [self.web reload];
    else self.status.stringValue = self.lockdown ? @"Lockdown enabled" : @"Private mode enabled";
}

- (void)showPrivacy:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = self.lockdown ? @"Lockdown is on" : @"Private browsing is always on";
    alert.informativeText = @"No browser telemetry, accounts or saved history. Third-party cookie headers and known tracker requests are blocked. Each window uses a separate temporary website data store. Websites can still identify you through logins, IP addresses and other methods.\n\nLockdown blocks all cross-site HTTP(S) resource requests and may break websites.";
    [alert addButtonWithTitle:@"Done"];
    [alert addButtonWithTitle:(self.lockdown ? @"Disable lockdown" : @"Enable lockdown")];
    [alert addButtonWithTitle:@"Clear session"];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response == NSAlertSecondButtonReturn) [self toggleLockdown:nil];
        else if (response == NSAlertThirdButtonReturn) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self resetSession:nil]; });
        }
    }];
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action
        decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url = action.request.URL;
    BOOL top = action.targetFrame == nil || action.targetFrame.mainFrame;
    if (top && !IsAllowedURL(url)) {
        decisionHandler(WKNavigationActionPolicyCancel);
        self.status.stringValue = @"Blocked non-HTTPS or unsupported navigation.";
        return;
    }
    if (action.targetFrame == nil) {
        decisionHandler(WKNavigationActionPolicyCancel);
        // Only links that the person clicked may replace the current page.
        if (action.navigationType == WKNavigationTypeLinkActivated) [webView loadRequest:action.request];
        return;
    }
    if (top && [action.request.HTTPMethod.uppercaseString isEqualToString:@"GET"]) {
        NSURL *clean = CleanURL(url);
        if (clean && ![clean.absoluteString isEqualToString:url.absoluteString]) {
            NSMutableURLRequest *request = [action.request mutableCopy];
            request.URL = clean;
            decisionHandler(WKNavigationActionPolicyCancel);
            [webView loadRequest:request];
            return;
        }
    }
    if (action.shouldPerformDownload && top) {
        decisionHandler(WKNavigationActionPolicyDownload); return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationResponse:(WKNavigationResponse *)response
        decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler {
    (void)webView;
    if (response.forMainFrame && !IsAllowedURL(response.response.URL)) {
        decisionHandler(WKNavigationResponsePolicyCancel);
        self.status.stringValue = @"Blocked insecure or unsupported response.";
        return;
    }
    if (!response.canShowMIMEType && response.forMainFrame) {
        decisionHandler(WKNavigationResponsePolicyDownload); return;
    }
    decisionHandler(WKNavigationResponsePolicyAllow);
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    (void)webView; (void)navigation;
    self.status.stringValue = @"Loading…"; [self updateButtons];
}
- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    (void)navigation;
    if (!self.address.currentEditor) self.address.stringValue = [webView.URL.absoluteString isEqualToString:@"about:blank"] ? @"" : (webView.URL.absoluteString ?: @"");
    [self updateButtons];
}
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    (void)navigation;
    NSURL *url = webView.URL;
    if (!self.address.currentEditor) self.address.stringValue = [url.absoluteString isEqualToString:@"about:blank"] ? @"" : (url.absoluteString ?: @"");
    self.status.stringValue = self.lockdown ? @"Lockdown · cross-site web requests blocked" :
        ([url.scheme isEqualToString:@"http"] ? @"Local HTTP · not encrypted" : @"Private · trackers filtered");
    [self updateButtons];
}
- (void)navigationFailed:(NSError *)error {
    if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled) return;
    self.status.stringValue = [NSString stringWithFormat:@"Page could not load: %@", error.localizedDescription];
    [self updateButtons];
}
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    (void)webView; (void)navigation; [self navigationFailed:error];
}
- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    (void)webView; (void)navigation; [self navigationFailed:error];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    (void)webView; self.status.stringValue = @"Web content stopped. Reload to continue."; [self updateButtons];
}

- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
    forNavigationAction:(WKNavigationAction *)action windowFeatures:(WKWindowFeatures *)features {
    (void)webView; (void)configuration; (void)action; (void)features;
    return nil; // No script-created windows.
}
- (void)webView:(WKWebView *)webView requestMediaCapturePermissionForOrigin:(WKSecurityOrigin *)origin
    initiatedByFrame:(WKFrameInfo *)frame type:(WKMediaCaptureType)type decisionHandler:(void (^)(WKPermissionDecision))decisionHandler
    API_AVAILABLE(macos(12.0)) {
    (void)webView; (void)origin; (void)frame; (void)type; decisionHandler(WKPermissionDecisionDeny);
}

- (void)webView:(WKWebView *)webView navigationAction:(WKNavigationAction *)action didBecomeDownload:(WKDownload *)download {
    (void)webView; (void)action; [self.downloads addObject:download]; download.delegate = self;
}
- (void)webView:(WKWebView *)webView navigationResponse:(WKNavigationResponse *)response didBecomeDownload:(WKDownload *)download {
    (void)webView; (void)response; [self.downloads addObject:download]; download.delegate = self;
}
- (void)download:(WKDownload *)download decideDestinationUsingResponse:(NSURLResponse *)response
    suggestedFilename:(NSString *)suggestedFilename completionHandler:(void (^)(NSURL *))completionHandler {
    (void)response;
    NSSavePanel *panel = NSSavePanel.savePanel;
    panel.title = @"Save download";
    panel.nameFieldStringValue = suggestedFilename.lastPathComponent.length ? suggestedFilename.lastPathComponent : @"download";
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK || ![self.downloads containsObject:download]) {
            completionHandler(nil);
            [self.downloads removeObject:download];
            return;
        }
        if ([NSFileManager.defaultManager fileExistsAtPath:panel.URL.path]) {
            self.status.stringValue = @"Download cancelled: select a new filename.";
            completionHandler(nil);
            [self.downloads removeObject:download];
            return;
        }
        self.status.stringValue = @"Downloading…";
        completionHandler(panel.URL);
    }];
}
- (void)download:(WKDownload *)download willPerformHTTPRedirection:(NSHTTPURLResponse *)response
    newRequest:(NSURLRequest *)request decisionHandler:(void (^)(WKDownloadRedirectPolicy))decisionHandler {
    (void)download; (void)response;
    decisionHandler(IsAllowedURL(request.URL) ? WKDownloadRedirectPolicyAllow : WKDownloadRedirectPolicyCancel);
}
- (void)downloadDidFinish:(WKDownload *)download {
    [self.downloads removeObject:download]; self.status.stringValue = @"Download saved.";
}
- (void)download:(WKDownload *)download didFailWithError:(NSError *)error resumeData:(NSData *)resumeData {
    (void)resumeData; [self.downloads removeObject:download];
    self.status.stringValue = [NSString stringWithFormat:@"Download stopped: %@", error.localizedDescription];
}
- (void)windowWillClose:(NSNotification *)notification {
    (void)notification;
    [self.web stopLoading];
    for (WKDownload *download in self.downloads.allObjects) [download cancel:^(NSData *data) { (void)data; }];
    [self.downloads removeAllObjects];
    if (self.onClose) self.onClose(self);
}
@end

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property(nonatomic,strong) NSMutableArray<BrowserController *> *browsers;
@property(nonatomic,strong) WKContentRuleList *rules;
@property(nonatomic,strong) WKContentRuleList *lockdown;
@end

@implementation AppDelegate
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    self.browsers = [NSMutableArray array];
    // Fail closed: never create an online web view unless both local lists compile.
    CompileRule(@"privacy-rules", ^(WKContentRuleList *list, NSError *error) {
        if (!list) { [self fail:error]; return; }
        self.rules = list;
        CompileRule(@"lockdown-rules", ^(WKContentRuleList *lockdown, NSError *error2) {
            if (!lockdown) { [self fail:error2]; return; }
            self.lockdown = lockdown;
            [self newWindow:nil];
            [NSApp activateIgnoringOtherApps:YES];
        });
    });
}
- (void)fail:(NSError *)error {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Privacy protection could not start";
    alert.informativeText = error.localizedDescription ?: @"The blocker could not be compiled.";
    [alert addButtonWithTitle:@"Quit"];
    [alert runModal]; [NSApp terminate:nil];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { (void)sender; return YES; }
- (BOOL)applicationShouldSaveSecureApplicationState:(NSApplication *)app { (void)app; return NO; }
- (BOOL)applicationShouldRestoreSecureApplicationState:(NSApplication *)app { (void)app; return NO; }
- (void)newWindow:(id)sender {
    (void)sender;
    if (!self.rules || !self.lockdown) return;
    BrowserController *browser = [[BrowserController alloc] initWithPrivacyRules:self.rules lockdownRules:self.lockdown];
    __weak AppDelegate *weakSelf = self;
    browser.onClose = ^(BrowserController *closed) { [weakSelf.browsers removeObject:closed]; };
    [self.browsers addObject:browser];
    [browser showWindow:nil];
    [browser.window makeKeyAndOrderFront:nil];
    [browser focusAddress:nil];
}
- (BrowserController *)active {
    for (BrowserController *browser in self.browsers)
        if (browser.window == NSApp.keyWindow || browser.window == NSApp.mainWindow) return browser;
    return nil;
}
- (void)focusAddress:(id)sender { [[self active] focusAddress:sender]; }
- (void)goBack:(id)sender { [[self active] goBack:sender]; }
- (void)goForward:(id)sender { [[self active] goForward:sender]; }
- (void)reload:(id)sender { [[self active] reload:sender]; }
- (void)resetSession:(id)sender { [[self active] resetSession:sender]; }
- (void)toggleLockdown:(id)sender { [[self active] toggleLockdown:sender]; }
@end

static NSMenuItem *AddItem(NSMenu *menu, NSString *title, SEL action, NSString *key, id target, NSEventModifierFlags modifiers) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    item.target = target;
    item.keyEquivalentModifierMask = modifiers;
    [menu addItem:item]; return item;
}
static NSMenu *Submenu(NSMenu *bar, NSString *name) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:name action:nil keyEquivalent:@""];
    NSMenu *submenu = [[NSMenu alloc] initWithTitle:name];
    [bar addItem:item]; item.submenu = submenu; return submenu;
}
static void InstallMenu(AppDelegate *delegate) {
    NSEventModifierFlags cmd = NSEventModifierFlagCommand;
    NSMenu *bar = [[NSMenu alloc] init];
    NSMenu *app = Submenu(bar, AppName);
    AddItem(app, @"Quit Still", @selector(terminate:), @"q", NSApp, cmd);
    NSMenu *file = Submenu(bar, @"File");
    AddItem(file, @"New Private Window", @selector(newWindow:), @"n", delegate, cmd);
    AddItem(file, @"Close Window", @selector(performClose:), @"w", nil, cmd);
    NSMenu *edit = Submenu(bar, @"Edit");
    AddItem(edit, @"Undo", @selector(undo:), @"z", nil, cmd);
    AddItem(edit, @"Redo", @selector(redo:), @"z", nil, cmd | NSEventModifierFlagShift);
    [edit addItem:NSMenuItem.separatorItem];
    AddItem(edit, @"Cut", @selector(cut:), @"x", nil, cmd);
    AddItem(edit, @"Copy", @selector(copy:), @"c", nil, cmd);
    AddItem(edit, @"Paste", @selector(paste:), @"v", nil, cmd);
    AddItem(edit, @"Select All", @selector(selectAll:), @"a", nil, cmd);
    NSMenu *navigate = Submenu(bar, @"Navigate");
    AddItem(navigate, @"Address or Search", @selector(focusAddress:), @"l", delegate, cmd);
    AddItem(navigate, @"Back", @selector(goBack:), @"[", delegate, cmd);
    AddItem(navigate, @"Forward", @selector(goForward:), @"]", delegate, cmd);
    AddItem(navigate, @"Reload / Stop", @selector(reload:), @"r", delegate, cmd);
    NSMenu *privacy = Submenu(bar, @"Privacy");
    AddItem(privacy, @"Toggle Lockdown", @selector(toggleLockdown:), @"k", delegate, cmd | NSEventModifierFlagShift);
    AddItem(privacy, @"Clear Current Session", @selector(resetSession:), @"d", delegate, cmd | NSEventModifierFlagShift);
    NSApp.mainMenu = bar;
}

static int SelfTest(void) {
    NSArray *cases = @[
        @[@"example.org", @"https://example.org"],
        @[@"http://example.org", @"https://example.org"],
        @[@"localhost:8080", @"http://localhost:8080"],
        @[@"https://example.org/?utm_medium=a&token=x%2Fy&fbclid=42", @"https://example.org/?token=x%2Fy"],
        @[@"https://example.org/?utm_medium=a&x-amz-signature=1", @"https://example.org/?utm_medium=a&x-amz-signature=1"],
        @[@"file:///etc/passwd", @""],
        @[@"https://somebody:secret@example.org", @""],
        @[@"javascript:alert(1)", @""]
    ];
    for (NSArray *pair in cases) {
        NSString *actual = URLForInput(pair[0]).absoluteString ?: @"";
        if (![actual isEqualToString:pair[1]]) {
            fprintf(stderr, "URL test failed for %s: %s\n", [pair[0] UTF8String], actual.UTF8String); return 1;
        }
    }
    if (IsAllowedURL([NSURL URLWithString:@"http://example.org"])) return 1;
    if (!IsAllowedURL([NSURL URLWithString:@"http://localhost:81"])) return 1;

    __block BOOL done = NO;
    __block BOOL success = NO;
    CompileRule(@"privacy-rules", ^(WKContentRuleList *list, NSError *error) {
        if (!list) { fprintf(stderr, "Privacy rules: %s\n", error.localizedDescription.UTF8String); done = YES; return; }
        CompileRule(@"lockdown-rules", ^(WKContentRuleList *lockdown, NSError *error2) {
            if (!lockdown) fprintf(stderr, "Lockdown rules: %s\n", error2.localizedDescription.UTF8String);
            success = lockdown != nil;
            done = YES;
        });
    });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:25];
    while (!done && [deadline timeIntervalSinceNow] > 0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    if (!done || !success) { fprintf(stderr, "Privacy rule compilation did not succeed.\n"); return 1; }
    puts("Self-test passed: URL policies and both WebKit content rule lists. No website was contacted.");
    return 0;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (argc > 1 && strcmp(argv[1], "--self-test") == 0) return SelfTest();
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        AppDelegate *delegate = [[AppDelegate alloc] init];
        NSApp.delegate = delegate;
        InstallMenu(delegate);
        [NSApp run];
        return 0;
    }
}
