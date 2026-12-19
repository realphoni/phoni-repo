# PhoniGlass

a little Liquid Glass-inspired look for my iPhone 6 :)

This recreates some of the look using iOS 12's blur, layered highlights, and wallpaper-based edge refraction. It isn't Apple's iOS 26 renderer, and doesn't reproduce its fluid merging or the whole iOS 26 layout.

## beta 2: refraction

The dock, folder tiles, opened folders, and clock panel can now bend the wallpaper near their edges. This is actual pixel displacement of the wallpaper image, with rounded-corner normals and bilinear sampling. The middle stays transparent over the native blur. Refraction strength and edge width are adjustable in Settings.

This uses the wallpaper image and its native view geometry, not a screen recording. It is cached and updated on layout/settings/wallpaper changes. It doesn't warp live app content, and isn't a frame-by-frame lens over moving scenes. Parallax, animated wallpapers, unusual wallpaper cropping, and other wallpaper tweaks still need testing. Missing image sources fall back to the original glass highlights.

Control Center and notification cards keep their beta 1 appearance: their backgrounds can contain app content, which this wallpaper renderer can't reproduce correctly. Refraction pauses in Low Power Mode and follows Reduce Transparency.

Rendering runs on one background operation queue. Pending work is cancelled when a view leaves its window or gets a newer request. Source images and edge images have bounded caches that clear on memory warnings. No wallpaper pixels are saved or sent anywhere.

## what it changes

- **Dock:** a floating glass panel behind the icons. The inset is adjustable.
- **Folders:** bright glass edges on the folder tiles and opened folder backgrounds.
- **Control Center:** glass highlights on native module backgrounds. Buttons, selected colors, sliders, and layout stay native.
- **Notifications:** glass edges on standard short-look cards, including banners and lock-screen cards.
- **Lock screen:** a glass panel behind the existing clock and date.

There are individual switches for all of these. Folder icons and open folders have separate switches.

## trying it

Install **PhoniGlass** from my Sileo repo, then open **Settings > PhoniGlass**. It starts disabled. Look at the preview, enable it, and try the areas one at a time.

Changes apply live. Open and close a folder or Control Center, or lock and wake the phone if something hasn't refreshed. Turning the tweak off removes its panels and restores the native dock backgrounds it hid. Uninstalling and respringing also removes it.

The material selector and extra blur switch affect the new dock and clock panels. Other areas keep their native backgrounds so labels and selected controls stay readable. Automatic material uses a light dock and a dark clock panel; Clear, Frosted, and Dark let you choose explicitly. Glass strength controls the sheen, not the native blur radius.

Reduce Transparency disables the SpringBoard effects and restores native backgrounds. The preview remains a simple decoration in that mode. There are no motion sensors, screen captures, display links, or continuously running animation timers. Existing blur is reused for folders, notifications, and Control Center; only the dock and clock add new blur views when extra blur is enabled. Performance on the iPhone 6 still needs measuring. The Settings preview uses a generated grid so you can see the edge distortion.

## PhoniLock and other tweaks

PhoniGlass doesn't replace clock/date labels, fonts, or custom text. PhoniLock can still control those while PhoniGlass supplies the panel behind them. That combination hasn't been tested on a phone yet. Turn off PhoniGlass's lock-screen clock switch if another tweak already supplies a background or changes the clock's bounds.

Xen HTML widgets and other tweaks can still overlap the native clock area. This doesn't fix the existing Xen HTML / PhoniLock overlap. Dock, folder, notification, and Control Center replacements may conflict with these effects; disable the matching PhoniGlass switch if they do.

No app navigation bars, keyboard, passcode screen, notification privacy, or unlock behavior are changed. This beta is for rootful iOS 12 packages on arm64, including the iPhone 6 on 12.5.8.

## testing

Compiled and package-checked, still needs testing on a physical iPhone. The optics tests check actual source-pixel movement, corner/center masks, symmetry, premultiplied alpha, zero-strength behavior, image-boundary clamps, and malformed inputs under address/undefined-behavior sanitizers.

Check light and dark wallpapers, folder opening/closing, Control Center's expanded modules, notification taps/swipes, locking/waking, PhoniLock, changing wallpaper, Low Power Mode, and disabling each area. If the Home Screen feels slow, try turning off refraction, extra blur, or individual areas.

It hooks specific iOS 12 views and resolves private background fields defensively. Missing classes/views keep the native appearance. Lazy-loaded frameworks are handled when they appear. Effects are visual-only and don't handle touches.

## building

Use the repo's existing pinned Theos / iOS 12.4 SDK setup:

```sh
make -C tweaks/PhoniGlass package FINALPACKAGE=1
python scripts/check_phoniglass.py tweaks/PhoniGlass/packages/com.phoni.phoniglass_0.1.0~beta2_iphoneos-arm.deb
```

Source references: Apple's [Liquid Glass overview](https://developer.apple.com/documentation/TechnologyOverviews/liquid-glass), and the iOS 12.4 [SpringBoard](https://github.com/xybp888/iOS-Header/tree/master/12.4/SpringBoard), [ControlCenterUI](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/ControlCenterUI.framework), [UserNotificationsUIKit](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/UserNotificationsUIKit.framework), and [SpringBoardFoundation](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/SpringBoardFoundation.framework) view declarations.

Wallpaper lookup uses the declared iOS 12 `SBWallpaperController` and `SBFWallpaperView` image/view accessors. `PGOptics.c` is the renderer and can be tested independently of UIKit.
