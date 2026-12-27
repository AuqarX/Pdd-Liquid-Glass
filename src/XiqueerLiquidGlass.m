#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

static const NSInteger kXQGlassTag = 0x5851474C;

#pragma mark - NSBundle UIDesignRequiresCompatibility Override

static id (*orig_xq_objectForInfoDictionaryKey)(id, SEL, NSString *);
static NSDictionary *(*orig_xq_infoDictionary)(id, SEL);

static id xq_objectForInfoDictionaryKey(id self, SEL _cmd, NSString *key) {
    if ([key isEqualToString:@"UIDesignRequiresCompatibility"]) {
        return @NO;
    }
    return orig_xq_objectForInfoDictionaryKey(self, _cmd, key);
}

static NSDictionary *xq_infoDictionary(id self, SEL _cmd) {
    NSDictionary *dict = orig_xq_infoDictionary(self, _cmd);
    if (dict && dict[@"UIDesignRequiresCompatibility"] != nil) {
        NSMutableDictionary *mutable = [dict mutableCopy];
        mutable[@"UIDesignRequiresCompatibility"] = @NO;
        return [mutable copy];
    }
    return dict;
}

static void XQHookBundle(void) {
    Class cls = [NSBundle class];

    Method m1 = class_getInstanceMethod(cls, @selector(objectForInfoDictionaryKey:));
    if (m1) {
        orig_xq_objectForInfoDictionaryKey = (id (*)(id, SEL, NSString *))method_getImplementation(m1);
        method_setImplementation(m1, (IMP)xq_objectForInfoDictionaryKey);
    }

    Method m2 = class_getInstanceMethod(cls, @selector(infoDictionary));
    if (m2) {
        orig_xq_infoDictionary = (NSDictionary *(*)(id, SEL))method_getImplementation(m2);
        method_setImplementation(m2, (IMP)xq_infoDictionary);
    }
}

#pragma mark - UIGlassEffect Helper

static UIVisualEffect *XQCreateGlassEffect(void) {
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    if (!glassCls) return nil;

    SEL styleSel = sel_registerName("effectWithStyle:");
    if ([glassCls respondsToSelector:styleSel]) {
        return ((id (*)(id, SEL, NSInteger))objc_msgSend)(glassCls, styleSel, 0);
    }
    return [[glassCls alloc] init];
}

static void XQApplyGlassCapsuleToView(UIView *view) {
    if (view.bounds.size.width <= 0 || view.bounds.size.height <= 0) return;

    view.backgroundColor = [UIColor clearColor];
    view.opaque = NO;

    for (UIView *sub in view.subviews) {
        if (sub.tag == kXQGlassTag) continue;
        if (sub.bounds.size.height <= 1.5 && sub.bounds.size.width > view.bounds.size.width * 0.5) {
            sub.hidden = YES;
            sub.alpha = 0.0;
        } else if (![sub isKindOfClass:[UIControl class]] &&
                   ![sub isKindOfClass:[UILabel class]] &&
                   ![sub isKindOfClass:[UIImageView class]] &&
                   sub.bounds.size.width >= view.bounds.size.width * 0.8 &&
                   sub.bounds.size.height >= 40.0) {
            sub.backgroundColor = [UIColor clearColor];
        }
    }

    UIVisualEffect *glassEffect = XQCreateGlassEffect();
    if (!glassEffect) return;

    UIVisualEffectView *glassView = [view viewWithTag:kXQGlassTag];
    if (![glassView isKindOfClass:[UIVisualEffectView class]]) {
        glassView = [[UIVisualEffectView alloc] initWithEffect:glassEffect];
        glassView.tag = kXQGlassTag;
        glassView.userInteractionEnabled = NO;
        glassView.clipsToBounds = YES;
        [view insertSubview:glassView atIndex:0];
    }

    CGFloat safeBottom = view.safeAreaInsets.bottom;
    CGFloat contentH = MAX(48.0, view.bounds.size.height - safeBottom);
    CGFloat h = MAX(44.0, contentH - 6.0);
    CGRect capsuleFrame = CGRectMake(12.0, 3.0, MAX(0.0, view.bounds.size.width - 24.0), h);
    glassView.frame = capsuleFrame;
    glassView.layer.cornerRadius = h * 0.5;
    glassView.layer.cornerCurve = kCACornerCurveContinuous;
}

#pragma mark - CYTabBar / KGOTabBar Hooks

static void (*orig_cyTabBarLayoutSubviews)(id, SEL);
static void (*orig_uiTabBarLayoutSubviews)(id, SEL);

static BOOL XQWindowHasUITabBar(UIView *view) {
    UIView *root = view.window ?: view.superview;
    if (!root) return NO;
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    while (queue.count > 0) {
        UIView *cur = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([cur isKindOfClass:[UITabBar class]] && !cur.hidden && cur.alpha > 0.01) {
            return YES;
        }
        [queue addObjectsFromArray:cur.subviews];
    }
    return NO;
}

static void xq_cyTabBarLayoutSubviews(UIView *self, SEL _cmd) {
    orig_cyTabBarLayoutSubviews(self, _cmd);
    if (XQWindowHasUITabBar(self)) {
        self.hidden = YES;
        self.alpha = 0.0;
        self.userInteractionEnabled = NO;
    } else {
        XQApplyGlassCapsuleToView(self);
    }
}

static void xq_uiTabBarLayoutSubviews(UIView *self, SEL _cmd) {
    orig_uiTabBarLayoutSubviews(self, _cmd);
    UITabBar *tb = (UITabBar *)self;
    if (@available(iOS 15.0, *)) {
        if (tb.standardAppearance.shadowColor != nil) {
            UITabBarAppearance *app = [tb.standardAppearance copy];
            app.shadowColor = nil;
            app.shadowImage = nil;
            tb.standardAppearance = app;
        }
        if (tb.scrollEdgeAppearance && tb.scrollEdgeAppearance.shadowColor != nil) {
            UITabBarAppearance *app = [tb.scrollEdgeAppearance copy];
            app.shadowColor = nil;
            app.shadowImage = nil;
            tb.scrollEdgeAppearance = app;
        }
    }
    for (UIView *sub in self.subviews) {
        NSString *clsName = NSStringFromClass([sub class]);
        if ([clsName hasPrefix:@"_UI"] ||
            [clsName hasPrefix:@"_Tt"] ||
            [clsName hasPrefix:@"UITabBar"] ||
            [sub isKindOfClass:[UIVisualEffectView class]]) {
            continue;
        }
        if ([sub isKindOfClass:[UIButton class]] ||
            [clsName hasPrefix:@"CY"] ||
            [clsName hasPrefix:@"KGO"] ||
            [clsName hasPrefix:@"SC"]) {
            sub.hidden = YES;
            sub.alpha = 0.0;
            sub.userInteractionEnabled = NO;
        }
    }
}

static void XQHookTabBars(void) {
    Class cyCls = objc_getClass("CYTabBar");
    if (cyCls) {
        Method m = class_getInstanceMethod(cyCls, @selector(layoutSubviews));
        if (m) {
            orig_cyTabBarLayoutSubviews = (void (*)(id, SEL))method_getImplementation(m);
            method_setImplementation(m, (IMP)xq_cyTabBarLayoutSubviews);
        }
    }

    Class uiTabBarCls = [UITabBar class];
    if (uiTabBarCls) {
        Method m = class_getInstanceMethod(uiTabBarCls, @selector(layoutSubviews));
        if (m) {
            orig_uiTabBarLayoutSubviews = (void (*)(id, SEL))method_getImplementation(m);
            method_setImplementation(m, (IMP)xq_uiTabBarLayoutSubviews);
        }
    }

    Class cfgCls = objc_getClass("CYTabBarConfig");
    if (cfgCls) {
        Method m = class_getInstanceMethod(cfgCls, @selector(backgroundColor));
        if (m) {
            IMP clearIMP = imp_implementationWithBlock(^UIColor *(id _self) {
                return [UIColor clearColor];
            });
            method_setImplementation(m, clearIMP);
        }
    }
}

#pragma mark - Constructor

__attribute__((constructor))
static void XiqueerLiquidGlassInit(void) {
    @autoreleasepool {
        XQHookBundle();
        XQHookTabBars();
    }
}
