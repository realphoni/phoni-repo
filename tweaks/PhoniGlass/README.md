# PhoniGlass

a little Liquid Glass-inspired look for my iPhone 6 :)

Glass for the dock, folder tiles, opened folders, Control Center, notifications, and the lock-screen clock on iOS 12. It uses native blur, highlights, and a lens effect. Apple's iOS 26 renderer and fluid merging aren't included.

## beta 4

**Live refraction** follows the background while Control Center and notifications are open. It uses iOS 12's compositor with separate center and edge magnification, rather than repeatedly taking screen images. Changing content underneath can update without dismissing the panel. This is a two-zone lens approximation; it doesn't reproduce the curved per-pixel distortion of the older sampled mode exactly.

**Match clock to dock** gives the clock panel the dock's material, full-face reflection, reflection opacity, and continuous rim. Both switches default to on. The dock reflection controls also affect the matching clock panel, including the center of the glass.

There's also a PhoniLock adapter. The panel fits around its visible time, date, and custom text, including alignment and vertical offsets. It follows the labels' fades and disappears when all their text is hidden. PhoniLock still handles its own text, fonts, and colors. This is built against the current PhoniLock beta; the combination still needs checking on a phone.

## trying it

Update in Sileo and respring. Open **Settings > PhoniGlass**, enable the tweak, and leave **Live refraction** and **Match clock to dock** on. A fresh install starts with the main tweak disabled.

The preview has Dock and Clock modes. Changes apply live; lock and wake the phone if a clock layout hasn't refreshed. Each area has its own switch. Disabling PhoniGlass removes its panels and restores the native dock backgrounds it hid.

The material selector and extra blur switch affect the dock and clock panels. Automatic material now gives both the same light material when clock matching is on. Turn matching off to restore the older dark automatic clock panel. Other areas retain their native materials, selected colors, buttons, and sliders.

Low Power Mode pauses refraction. Reduce Transparency restores the native appearance. There are no motion sensors, display links, or repeating screen-capture timers. The live lens uses private `CABackdropLayer` zoom and blur, so its appearance and cost on the iPhone 6 need physical testing. Try switching off extra blur or individual areas if it feels slow.

## sampled mode

Turn **Live refraction** off to use the previous pixel-warp renderer. This is also the fallback when the native live-layer API isn't available. Dock, folders, and clock sample the wallpaper; their rounded edges use corner normals and bilinear pixel sampling. Full dock reflection also warps the center.

Control Center and standard notification cards share one in-memory screen sample taken just before presentation while unlocked. That sample stays still until the presentation is reopened. Locked presentations use the lock-screen wallpaper. Sampling may fall back to native material if the private screen-image function is unavailable, the image is blank, or its orientation is wrong.

App samples are cleared on locking, last dismissal, disabling the relevant effect, or memory warnings. Pending jobs are cancelled and stale results rejected. Samples aren't saved to Photos/files or uploaded. The Settings preview generates its own grid and never captures the screen. The sampled renderer uses one background operation queue and bounded image caches.

## other tweaks

PhoniGlass leaves time/date labels, touch handling, passcode views, notification privacy, and unlocking to the existing system and tweaks. Xen HTML can still overlap PhoniLock; this update doesn't change that existing conflict. Other dock, notification, folder, and Control Center replacements may conflict with their corresponding effects.

This is a rootful `iphoneos-arm` package with arm64 binaries, for iOS 12, including the iPhone 6 on 12.5.8.

## testing

The arm64 tweak and Settings bundle compile against the pinned iOS 12.4 SDK. Package checks verify signing, deployment target, dependencies, SpringBoard scope, preferences, and the compatibility adapter. C tests exercise pixel optics, full-face coverage, live-lens bounds, and PhoniLock panel geometry, including alignment, hidden labels, and malformed inputs, under address/undefined-behavior sanitizers. Snapshot-policy tests reject captures after lock/unlock, dismissal, and generation rollover.

Live rendering and the combined PhoniLock layout still need a physical iPhone test. Check moving content behind Control Center and notifications, light/dark wallpapers, PhoniLock's font sizes/alignment/custom text/hide switches, lock/wake fades, expanded modules, notification taps/swipes, Low Power Mode, and enabling/disabling each effect. Wallpaper tweaks and animated wallpaper may behave differently.

## building

Use the repo's pinned Theos / iOS 12.4 SDK setup:

```sh
make -C tweaks/PhoniGlass package FINALPACKAGE=1
python scripts/check_phoniglass.py tweaks/PhoniGlass/packages/com.phoni.phoniglass_0.1.0~beta4_iphoneos-arm.deb
```

Source references: Apple's [Liquid Glass overview](https://developer.apple.com/documentation/TechnologyOverviews/liquid-glass), the iOS 12.4 [QuartzCore](https://github.com/xybp888/iOS-Header/tree/master/12.4/Frameworks/QuartzCore.framework), [SpringBoard](https://github.com/xybp888/iOS-Header/tree/master/12.4/SpringBoard), [ControlCenterUI](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/ControlCenterUI.framework), [UserNotificationsUIKit](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/UserNotificationsUIKit.framework), and [SpringBoardFoundation](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/SpringBoardFoundation.framework) runtime declarations.
