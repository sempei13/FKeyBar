// Private AppKit API used by every "custom Touch Bar" app (Pock, MTMR, BTT) to
// take over the whole Touch Bar system-wide. Present in AppKit at runtime; we
// just declare it so Swift can call it.
#import <AppKit/AppKit.h>

@interface NSTouchBar (FKeyBarPrivate)
+ (void)presentSystemModalTouchBar:(NSTouchBar *)touchBar
                         placement:(long long)placement
          systemTrayItemIdentifier:(NSTouchBarItemIdentifier)identifier;
+ (void)dismissSystemModalTouchBar:(NSTouchBar *)touchBar;
+ (void)minimizeSystemModalTouchBar:(NSTouchBar *)touchBar;
@end

@interface NSTouchBarItem (FKeyBarPrivate)
+ (void)addSystemTrayItem:(NSTouchBarItem *)item;
+ (void)removeSystemTrayItem:(NSTouchBarItem *)item;
@end
