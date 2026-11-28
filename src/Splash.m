//
//  JaySplash.dylib
//  1) 启动时随机显示一张全屏背景图，右上角“跳过”，2 秒自动淡出
//  2) 记住 JIE 悬浮面板里开关的状态（关闭后下次启动保持关闭）
//  3) 循环播放背景音乐，并在面板里加一个“背景音乐”开关按钮
//
//  资源（放在 App 主 bundle 根目录）：
//    splash1.jpg ... splash4.jpg   启动图
//    bgm.m4a                       背景音乐
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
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

- (void)jaySkip { [self jayDismiss]; }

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
                     animations:^{ w.alpha = 0.0; }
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

#pragma mark - 背景音乐

static AVAudioPlayer *gBgmPlayer = nil;
static NSString *const kJayBgmKey = @"jay.bgm.on";

static BOOL jay_bgmState(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kJayBgmKey];
    return v ? [v boolValue] : YES;   // 默认开
}

static void jay_bgmSetState(BOOL on) {
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:kJayBgmKey];
}

static void jay_bgmStart(void) {
    if (gBgmPlayer) {
        if (!gBgmPlayer.isPlaying) [gBgmPlayer play];
        return;
    }
    NSString *path = [[NSBundle mainBundle] pathForResource:@"bgm" ofType:@"m4a"];
    if (!path) path = [[NSBundle mainBundle] pathForResource:@"bgm" ofType:@"mp3"];
    if (!path) return;

    NSError *err = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryAmbient error:NULL];
    [session setActive:YES error:NULL];

    gBgmPlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:&err];
    if (!gBgmPlayer) return;
    gBgmPlayer.numberOfLoops = -1;
    gBgmPlayer.volume = 0.45;
    [gBgmPlayer prepareToPlay];
    [gBgmPlayer play];
}

static void jay_bgmStop(void) {
    if (gBgmPlayer) [gBgmPlayer pause];
}

static void jay_bgmApply(BOOL on) {
    if (on) jay_bgmStart();
    else jay_bgmStop();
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
    return v ? [v boolValue] : YES;
}

static void jay_storeState(NSString *key, BOOL on) {
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:jay_defaultsKey(key)];
}

static void jay_walkViews(UIView *view, void (^block)(UIView *));

static void jay_updateBgmButton(void);

static void jay_callOriginal(id self, SEL _cmd, NSString *key) {
    NSValue *v = gOrigIMPs[key];
    if (v) {
        IMP orig = (IMP)[v pointerValue];
        ((void (*)(id, SEL))orig)(self, _cmd);
    }
    if (!gRestoring) {
        jay_storeState(key, !jay_savedState(key));
    }
    jay_updateBgmButton();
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
    NSArray<NSString *> *keys = @[@"doToggle", @"doSnowToggle"];
    NSMutableSet<NSString *> *pending = [NSMutableSet set];
    for (NSString *k in keys) {
        if (!jay_savedState(k)) [pending addObject:k];
    }
    if (pending.count == 0) return;

    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return;

    NSMutableArray<UIControl *> *targets = [NSMutableArray array];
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
                    }
                }
            }
        });
    }
    for (UIControl *c in targets) {
        [c sendActionsForControlEvents:UIControlEventTouchUpInside];
    }
    gRestoring = NO;
}

#pragma mark - 面板里的“背景音乐”按钮

@interface JayBgmHandler : NSObject
+ (instancetype)shared;
- (void)tap;
@end

static void jay_toggleBgm(void);

@implementation JayBgmHandler
+ (instancetype)shared {
    static JayBgmHandler *handler = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ handler = [[JayBgmHandler alloc] init]; });
    return handler;
}
- (void)tap { jay_toggleBgm(); }
@end

static void jay_styleBgmButton(UIButton *btn) {
    BOOL on = jay_bgmState();
    [btn setTitle:(on ? @"背景音乐：开" : @"背景音乐：关") forState:UIControlStateNormal];
    btn.alpha = on ? 1.0 : 0.55;
}

static void jay_toggleBgm(void) {
    BOOL on = !jay_bgmState();
    jay_bgmSetState(on);
    jay_bgmApply(on);
    jay_updateBgmButton();
}

static void jay_updateBgmButton(void) {
    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return;
    for (UIWindow *w in app.windows) {
        if (w == gSplashWindow) continue;
        UIButton *btn = (UIButton *)[w viewWithTag:19120];
        if (btn) jay_styleBgmButton(btn);
    }
}

static void jay_installBgmButton(void) {
    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return;

    for (UIWindow *w in app.windows) {
        if (w == gSplashWindow) continue;
        if ([w viewWithTag:19120]) {
            jay_updateBgmButton();
            return;
        }
    }

    __block UIControl *ref = nil;
    __block UIControl *ref2 = nil;

    for (UIWindow *w in app.windows) {
        if (w == gSplashWindow) continue;
        jay_walkViews(w, ^(UIView *v) {
            if (![v isKindOfClass:[UIControl class]]) return;
            UIControl *c = (UIControl *)v;
            for (id t in c.allTargets) {
                NSArray *acts = [c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside];
                if (acts && ([acts containsObject:@"doToggle"] || [acts containsObject:@"doSnowToggle"])) {
                    if (!ref) ref = c;
                    else if (c != ref && !ref2) ref2 = c;
                }
            }
        });
    }
    if (!ref || !ref.superview) return;

    UIView *panel = ref.superview;
    CGRect f1 = [ref convertRect:ref.bounds toView:panel];
    if (CGRectIsEmpty(f1)) f1 = ref.frame;
    CGRect f2 = CGRectNull;
    if (ref2 && ref2.superview == panel) {
        f2 = [ref2 convertRect:ref2.bounds toView:panel];
    } else if (ref2) {
        f2 = [ref2 convertRect:ref2.bounds toView:panel];
    }

    CGFloat bottom = CGRectGetMaxY(f1);
    CGFloat minX = CGRectGetMinX(f1);
    CGFloat width = CGRectGetWidth(f1);
    if (!CGRectIsNull(f2)) {
        bottom = MAX(bottom, CGRectGetMaxY(f2));
        minX = MIN(minX, CGRectGetMinX(f2));
        width = MAX(width, CGRectGetWidth(f2));
    }
    if (width < 90.0) width = 90.0;

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.tag = 19120;
    btn.frame = CGRectMake(minX, bottom + 10.0, width, 36.0);
    btn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    btn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    btn.layer.cornerRadius = 18.0;
    btn.layer.masksToBounds = YES;
    btn.layer.borderWidth = 0.5;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [btn addTarget:[JayBgmHandler shared] action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
    jay_styleBgmButton(btn);
    [panel addSubview:btn];
}

#pragma mark - 入口

static void jay_didBecomeActive(void) {
    if (jay_bgmState()) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ jay_bgmStart(); });
    }
}

__attribute__((constructor))
static void jay_init(void) {
    CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(),
                                    NULL,
                                    jay_launchObserver,
                                    (__bridge CFStringRef)UIApplicationDidFinishLaunchingNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        jay_didBecomeActive();
    }];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        jay_showSplash();
        jay_bgmApply(jay_bgmState());
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ jay_installHooks(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.00 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ jay_installHooks(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.50 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       jay_installHooks();
                       jay_installBgmButton();
                       jay_restoreOnce();
                   });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.00 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       jay_installHooks();
                       jay_installBgmButton();
                       jay_restoreOnce();
                   });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ jay_installBgmButton(); });
}
