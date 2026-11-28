//
//  JaySplash.dylib
//  1) 启动时随机显示一张全屏背景图，右上角“跳过”，2 秒自动淡出
//  2) 记住 JIE 悬浮面板里开关的状态（关闭后下次启动保持关闭）
//
//  图片来自 App 主 bundle 根目录的 splash1.jpg ... splash4.jpg
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <string.h>
#import <stdlib.h>

#pragma mark - 启动图

static UIWindow *gSplashWindow = nil;
static UIWindow *gPreviousKeyWindow = nil;
static BOOL gSplashShown = NO;

@interface JaySplashViewController : UIViewController
@property (nonatomic, strong) NSTimer *autoTimer;
@property (nonatomic, assign) BOOL closing;
@end

@implementation JaySplashViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    UIImageView *bg = [[UIImageView alloc] initWithFrame:self.view.bounds];
    bg.contentMode = UIViewContentModeScaleAspectFill;
    bg.clipsToBounds = YES;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    int idx = (int)(arc4random_uniform(4) + 1);
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *name = [NSString stringWithFormat:@"splash%d", idx];
    NSString *path = [bundle pathForResource:name ofType:@"jpg"];
    if (!path) path = [bundle pathForResource:name ofType:@"png"];
    if (path) {
        bg.image = [UIImage imageWithContentsOfFile:path];
    }
    [self.view addSubview:bg];

    UIButton *skip = [UIButton buttonWithType:UIButtonTypeCustom];
    skip.tag = 19110;
    skip.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [skip setTitle:@"跳过" forState:UIControlStateNormal];
    [skip setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    skip.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.38];
    skip.layer.cornerRadius = 16.0;
    skip.layer.masksToBounds = YES;
    skip.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
    [skip addTarget:self action:@selector(jaySkip) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:skip];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIButton *skip = [self.view viewWithTag:19110];
    if (!skip) return;
    CGFloat top = self.view.safeAreaInsets.top;
    if (top < 20.0) top = 20.0;
    skip.frame = CGRectMake(self.view.bounds.size.width - 16.0 - 64.0, top + 12.0, 64.0, 32.0);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.autoTimer) return;
    self.autoTimer = [NSTimer scheduledTimerWithTimeInterval:2.0
                                                      target:self
                                                    selector:@selector(jaySkip)
                                                    userInfo:nil
                                                     repeats:NO];
}

- (void)jaySkip {
    [self jayDismiss];
}

- (void)jayDismiss {
    if (self.closing) return;
    self.closing = YES;
    [self.autoTimer invalidate];
    self.autoTimer = nil;

    UIWindow *w = gSplashWindow;
    if (!w) return;
    [UIView animateWithDuration:0.25
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseInOut
                     animations:^{
                         w.alpha = 0.0;
                     }
                     completion:^(BOOL finished) {
                         w.hidden = YES;
                         [w resignKeyWindow];
                         gSplashWindow = nil;
                         if (gPreviousKeyWindow) {
                             [gPreviousKeyWindow makeKeyWindow];
                             gPreviousKeyWindow = nil;
                         }
                     }];
}

@end

static void jay_showSplash(void) {
    if (gSplashShown) return;
    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return;
    gSplashShown = YES;

    for (UIWindow *w in app.windows) {
        if (w.isKeyWindow) { gPreviousKeyWindow = w; break; }
    }

    UIWindow *window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    window.windowLevel = UIWindowLevelAlert + 1;
    window.backgroundColor = [UIColor blackColor];
    window.rootViewController = [[JaySplashViewController alloc] init];
    gSplashWindow = window;
    [window makeKeyAndVisible];
}

static void jay_launchObserver(CFNotificationCenterRef center,
                               void *observer,
                               CFNotificationName name,
                               const void *object,
                               CFDictionaryRef userInfo) {
    jay_showSplash();
}

#pragma mark - 面板开关记忆

static NSMutableDictionary<NSString *, NSValue *> *gOrigIMPs = nil;
static BOOL gRestoring = NO;
static NSString *const kJayKeyPrefix = @"jay.toggle.";

static NSString *jay_defaultsKey(NSString *key) {
    return [kJayKeyPrefix stringByAppendingString:key];
}

static BOOL jay_savedState(NSString *key) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:jay_defaultsKey(key)];
    return v ? [v boolValue] : YES;  // 默认视为“开”，和面板初始状态一致
}

static void jay_storeState(NSString *key, BOOL on) {
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:jay_defaultsKey(key)];
}

static void jay_callOriginal(id self, SEL _cmd, NSString *key) {
    NSValue *v = gOrigIMPs[key];
    if (v) {
        IMP orig = (IMP)[v pointerValue];
        ((void (*)(id, SEL))orig)(self, _cmd);
    }
    if (!gRestoring) {
        jay_storeState(key, !jay_savedState(key));
    }
}

static void jay_doToggle(id self, SEL _cmd)     { jay_callOriginal(self, _cmd, @"doToggle"); }
static void jay_doSnowToggle(id self, SEL _cmd) { jay_callOriginal(self, _cmd, @"doSnowToggle"); }
static void jay_doFloatToggle(id self, SEL _cmd){ jay_callOriginal(self, _cmd, @"doFloatToggle"); }

static void jay_installHooks(void) {
    if (!gOrigIMPs) gOrigIMPs = [NSMutableDictionary dictionary];
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return;
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return;
    objc_getClassList(classes, count);

    struct { const char *sel; IMP imp; } table[3] = {
        {"doToggle",      (IMP)jay_doToggle},
        {"doSnowToggle",  (IMP)jay_doSnowToggle},
        {"doFloatToggle", (IMP)jay_doFloatToggle},
    };

    for (int i = 0; i < count; i++) {
        Class c = classes[i];
        const char *cname = class_getName(c);
        if (!cname || strncmp(cname, "Jie", 3) != 0) continue;
        for (int j = 0; j < 3; j++) {
            NSString *key = [NSString stringWithUTF8String:table[j].sel];
            if (gOrigIMPs[key]) continue;
            SEL sel = sel_registerName(table[j].sel);
            Method m = class_getInstanceMethod(c, sel);
            if (!m) continue;
            IMP old = method_setImplementation(m, table[j].imp);
            if (old) gOrigIMPs[key] = [NSValue valueWithPointer:old];
        }
    }
    free(classes);
}

static void jay_walkViews(UIView *view, void (^block)(UIView *)) {
    block(view);
    for (UIView *sub in view.subviews) {
        jay_walkViews(sub, block);
    }
}

static void jay_restoreOnce(void) {
    // 浮球显示（doFloatToggle）不自动还原，避免把入口藏起来后没法再打开
    NSArray<NSString *> *keys = @[@"doToggle", @"doSnowToggle"];
    NSMutableSet<NSString *> *pending = [NSMutableSet set];
    for (NSString *k in keys) {
        if (!jay_savedState(k)) [pending addObject:k];
    }
    if (pending.count == 0) return;

    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return;

    NSMutableArray<UIControl *> *targets = [NSMutableArray array];
    NSMutableArray<NSString *> *targetKeys = [NSMutableArray array];

    gRestoring = YES;
    for (UIWindow *w in app.windows) {
        if (w == gSplashWindow) continue;
        jay_walkViews(w, ^(UIView *v) {
            if (![v isKindOfClass:[UIControl class]]) return;
            UIControl *control = (UIControl *)v;
            for (id target in control.allTargets) {
                for (NSString *k in keys) {
                    if (![pending containsObject:k]) continue;
                    NSArray *acts = [control actionsForTarget:target
                                            forControlEvent:UIControlEventTouchUpInside];
                    if ([acts containsObject:k]) {
                        [targets addObject:control];
                        [targetKeys addObject:k];
                    }
                }
            }
        });
    }
    for (NSUInteger i = 0; i < targets.count; i++) {
        [targets[i] sendActionsForControlEvents:UIControlEventTouchUpInside];
    }
    gRestoring = NO;
}

#pragma mark - 入口

__attribute__((constructor))
static void jay_init(void) {
    CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(),
                                    NULL,
                                    jay_launchObserver,
                                    (__bridge CFStringRef)UIApplicationDidFinishLaunchingNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    // 启动图兜底：万一没收到通知
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        jay_showSplash();
    });

    // 面板由 L20.dylib 在类里动态创建，多试几次保证 hook 到
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ jay_installHooks(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.00 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ jay_installHooks(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.50 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       jay_installHooks();
                       jay_restoreOnce();
                   });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.00 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       jay_installHooks();
                       jay_restoreOnce();
                   });
}
