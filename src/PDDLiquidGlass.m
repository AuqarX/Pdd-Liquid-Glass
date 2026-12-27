#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

static const NSInteger kPDDGlassTag = 0x50444447;

#pragma mark - NSBundle UIDesignRequiresCompatibility Override

static id (*orig_objectForInfoDictionaryKey)(id, SEL, NSString *);
static NSDictionary *(*orig_infoDictionary)(id, SEL);

static id pdd_objectForInfoDictionaryKey(id self, SEL _cmd, NSString *key) {
    if ([key isEqualToString:@"UIDesignRequiresCompatibility"]) {
        return @NO;
    }
    return orig_objectForInfoDictionaryKey(self, _cmd, key);
}

static NSDictionary *pdd_infoDictionary(id self, SEL _cmd) {
    NSDictionary *dict = orig_infoDictionary(self, _cmd);
    if (dict && dict[@"UIDesignRequiresCompatibility"] != nil) {
        NSMutableDictionary *mutable = [dict mutableCopy];
        mutable[@"UIDesignRequiresCompatibility"] = @NO;
        return [mutable copy];
    }
    return dict;
}

static void PDDHookBundle(void) {
    Class cls = [NSBundle class];

    Method m1 = class_getInstanceMethod(cls, @selector(objectForInfoDictionaryKey:));
    if (m1) {
        orig_objectForInfoDictionaryKey = (id (*)(id, SEL, NSString *))method_getImplementation(m1);
        method_setImplementation(m1, (IMP)pdd_objectForInfoDictionaryKey);
    }

    Method m2 = class_getInstanceMethod(cls, @selector(infoDictionary));
    if (m2) {
        orig_infoDictionary = (NSDictionary *(*)(id, SEL))method_getImplementation(m2);
        method_setImplementation(m2, (IMP)pdd_infoDictionary);
    }
}

#pragma mark - Safe BOOL Getter Swizzle

static void PDDForceBOOLGetter(const char *className, const char *selName, BOOL value) {
    Class cls = objc_getClass(className);
    if (!cls) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    IMP newIMP = imp_implementationWithBlock(^BOOL(id _self) {
        return value;
    });
    method_setImplementation(m, newIMP);
}

#pragma mark - AMNewTabBar Liquid Glass Fallback

static void (*orig_newTabBarLayoutSubviews)(id, SEL);

static void PDDHideIvarView(id obj, const char *ivarName) {
    Ivar ivar = class_getInstanceVariable([obj class], ivarName);
    if (!ivar) return;
    id val = object_getIvar(obj, ivar);
    if ([val isKindOfClass:[UIView class]]) {
        UIView *v = (UIView *)val;
        v.hidden = YES;
        v.alpha = 0.0;
    }
}

static UIVisualEffect *PDDCreateGlassEffect(void) {
    Class glassCls = NSClassFromString(@"UIGlassEffect");
    if (!glassCls) return nil;

    SEL styleSel = sel_registerName("effectWithStyle:");
    if ([glassCls respondsToSelector:styleSel]) {
        return ((id (*)(id, SEL, NSInteger))objc_msgSend)(glassCls, styleSel, 0);
    }
    return [[glassCls alloc] init];
}

static void pdd_newTabBarLayoutSubviews(UIView *self, SEL _cmd) {
    orig_newTabBarLayoutSubviews(self, _cmd);

    if (self.bounds.size.width <= 0 || self.bounds.size.height <= 0) return;

    PDDHideIvarView(self, "_backgroundImageView");
    PDDHideIvarView(self, "_shadowImageView");
    PDDHideIvarView(self, "_visualEffectView");

    self.backgroundColor = [UIColor clearColor];
    self.opaque = NO;

    UIVisualEffect *glassEffect = PDDCreateGlassEffect();
    if (!glassEffect) return;

    UIVisualEffectView *glassView = [self viewWithTag:kPDDGlassTag];
    if (![glassView isKindOfClass:[UIVisualEffectView class]]) {
        glassView = [[UIVisualEffectView alloc] initWithEffect:glassEffect];
        glassView.tag = kPDDGlassTag;
        glassView.userInteractionEnabled = NO;
        glassView.clipsToBounds = YES;
        [self insertSubview:glassView atIndex:0];
    }

    CGFloat safeBottom = self.safeAreaInsets.bottom;
    CGFloat contentH = MAX(48.0, self.bounds.size.height - safeBottom);
    CGFloat h = MAX(44.0, contentH - 6.0);
    CGRect capsuleFrame = CGRectMake(12.0, 3.0, MAX(0.0, self.bounds.size.width - 24.0), h);
    glassView.frame = capsuleFrame;
    glassView.layer.cornerRadius = h * 0.5;
    glassView.layer.cornerCurve = kCACornerCurveContinuous;
}

static void PDDHookNewTabBar(void) {
    Class cls = objc_getClass("AMNewTabBar");
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, @selector(layoutSubviews));
    if (!m) return;
    orig_newTabBarLayoutSubviews = (void (*)(id, SEL))method_getImplementation(m);
    method_setImplementation(m, (IMP)pdd_newTabBarLayoutSubviews);
}

#pragma mark - Constructor

__attribute__((constructor))
static void PDDLiquidGlassInit(void) {
    @autoreleasepool {
        PDDHookBundle();
        PDDForceBOOLGetter("AMTabBarControllerManager", "duoSystemTabBarEnabled", YES);
        PDDForceBOOLGetter("AMDuoTabBarPageSnapshot", "experimentOn", YES);
        PDDForceBOOLGetter("AMNewTabBarController", "duoCapsuleActive", YES);
        PDDHookNewTabBar();
    }
}
