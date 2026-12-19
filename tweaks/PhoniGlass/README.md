# PhoniGlass

a little Liquid Glass-inspired look for my iPhone 6 :)

This recreates some of the look using iOS 12's blur, layered highlights, and background refraction. It isn't Apple's iOS 26 renderer, and doesn't reproduce its fluid merging or the whole iOS 26 layout.

## beta 5: rollback

Beta 4 broke the appearance on the phone. This update restores the beta 3 renderer and the previous 18 Settings controls. Live compositor lenses, clock-to-dock matching, and the beta 4 PhoniLock hooks have been removed completely. Existing values for the original settings are kept; saved beta 4-only switches are ignored.

The dock is separate again: full reflection, reflection opacity, and dock inset affect only the dock. The clock uses its original panel and automatic dark material. Control Center and notifications return to a still sample that refreshes when reopened.

Refresh Sileo, install beta 5, and respring. No settings reset is required. The native build and package checks can confirm the rollback, but the result still needs checking on the phone.

## the restored renderer

The dock now reflects across the entire face, including the center, with mild magnification and a bright rim around every edge. Turn on **Full dock reflection** and adjust **Dock reflection opacity** in Settings. The preview has Dock and Clock panel modes.

Control Center and standard notification cards can now refract a sampled backdrop. While unlocked, PhoniGlass takes one in-memory screen sample just before the presentation starts. Visible modules/cards share that background sample so they don't recursively sample one another. It refreshes when you dismiss and reopen the presentation; videos and other changing app content don't update every frame.

This path uses iOS 12's private screen-image function. If it is unavailable, returns a blank image, or can't supply a correctly oriented image, those areas keep their native material and highlights. Actual capture timing and appearance still need testing on the phone.

Locked Control Center and notification cards use the lock-screen wallpaper. App samples are invalidated on locking, last dismissal, disabling the relevant effect, or a memory warning. Pending refraction operations are cancelled and image caches are cleared; old asynchronous results can't restore an invalidated image. Samples aren't saved to Photos/files or uploaded. The Settings preview generates its own grid and never captures the screen.

The dock, folder tiles, opened folders, and clock panel use their wallpaper image and native view geometry. Their edges use rounded-corner normals and bilinear pixel sampling. Most panels keep the center transparent over native blur; the dock can sample the whole face. Refraction strength and edge width are adjustable. Parallax, animated wallpapers, unusual cropping, and wallpaper tweaks still need testing.

Rendering runs on one background operation queue with bounded image caches. Low Power Mode pauses refraction, and Reduce Transparency restores the native appearance. This remains an approximation of Liquid Glass, without Apple's fluid merging or continuously updated compositor lensing.

## what it changes

- **Dock:** a floating glass panel with full-face background reflection, a continuous rim, and adjustable inset/opacity.
- **Folders:** bright glass edges on the folder tiles and opened folder backgrounds.
- **Control Center:** sampled-backdrop refraction on native module backgrounds. Buttons, selected colors, sliders, and layout stay native.
- **Notifications:** sampled-backdrop refraction on standard short-look cards and banners, with wallpaper refraction while locked.
- **Lock screen:** a glass panel behind the existing clock and date.

There are individual switches for all of these. Folder icons and open folders have separate switches.

## trying it

Install **PhoniGlass** from my Sileo repo, then open **Settings > PhoniGlass**. It starts disabled. Look at the preview, enable it, and try the areas one at a time.

Changes apply live. Open and close a folder or Control Center, or lock and wake the phone if something hasn't refreshed. Turning the tweak off removes its panels and restores the native dock backgrounds it hid. Uninstalling and respringing also removes it.

The material selector and extra blur switch affect the new dock and clock panels. Other areas keep their native backgrounds so labels and selected controls stay readable. Automatic material uses a light dock and a dark clock panel; Clear, Frosted, and Dark let you choose explicitly. Glass strength controls the sheen, not the native blur radius.

Reduce Transparency disables the SpringBoard effects and restores native backgrounds. The preview remains a simple decoration in that mode. There are no motion sensors, display links, or continuously running animation timers. Optional backdrop refraction uses a single in-memory sample per presentation. Existing blur is reused for folders, notifications, and Control Center; only the dock and clock add new blur views when extra blur is enabled. Performance on the iPhone 6 still needs measuring. The Settings preview uses a generated grid so you can see the edge distortion.

## PhoniLock and other tweaks

PhoniGlass doesn't replace clock/date labels, fonts, or custom text. PhoniLock can still control those while PhoniGlass supplies the panel behind them. That combination hasn't been tested on a phone yet. Turn off PhoniGlass's lock-screen clock switch if another tweak already supplies a background or changes the clock's bounds.

Xen HTML widgets and other tweaks can still overlap the native clock area. This doesn't fix the existing Xen HTML / PhoniLock overlap. Dock, folder, notification, and Control Center replacements may conflict with these effects; disable the matching PhoniGlass switch if they do.

No app navigation bars, keyboard, passcode screen, notification privacy, or unlock behavior are changed. This beta is for rootful iOS 12 packages on arm64, including the iPhone 6 on 12.5.8.

## testing

Compiled and package-checked, still needs testing on a physical iPhone. The optics tests check actual source-pixel movement, corner/center masks, symmetry, premultiplied alpha, zero-strength behavior, image-boundary clamps, full-face dock coverage, and malformed inputs under address/undefined-behavior sanitizers. Snapshot-policy tests reject stale capture tickets after locking, unlocking, dismissal, and generation rollover.

Check light and dark wallpapers, folder opening/closing, Control Center's expanded modules, notification taps/swipes, locking/waking, PhoniLock, changing wallpaper, Low Power Mode, sampled backdrops over different apps, banner dismissal, locking while Control Center is open, and disabling each area. If the Home Screen feels slow, try turning off refraction, extra blur, or individual areas.

It hooks specific iOS 12 views and resolves private background fields defensively. Missing classes/views keep the native appearance. Lazy-loaded frameworks are handled when they appear. Effects are visual-only and don't handle touches.

## building

Use the repo's existing pinned Theos / iOS 12.4 SDK setup:

```sh
make -C tweaks/PhoniGlass package FINALPACKAGE=1
python scripts/check_phoniglass.py tweaks/PhoniGlass/packages/com.phoni.phoniglass_0.1.0~beta5_iphoneos-arm.deb
```

Source references: Apple's [Liquid Glass overview](https://developer.apple.com/documentation/TechnologyOverviews/liquid-glass), and the iOS 12.4 [SpringBoard](https://github.com/xybp888/iOS-Header/tree/master/12.4/SpringBoard), [ControlCenterUI](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/ControlCenterUI.framework), [UserNotificationsUIKit](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/UserNotificationsUIKit.framework), and [SpringBoardFoundation](https://github.com/xybp888/iOS-Header/tree/master/12.4/PrivateFrameworks/SpringBoardFoundation.framework) view declarations.

Wallpaper lookup uses the declared iOS 12 `SBWallpaperController` and `SBFWallpaperView` image/view accessors. `PGOptics.c` is the renderer and can be tested independently of UIKit.

Backdrop sampling is observed at the native Control Center / notification presentation lifecycle. Lock-state observation only clears sample data; native authentication behavior is unchanged.
