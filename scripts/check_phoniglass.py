"""Verify compiled PhoniGlass package structure and Mach-O arm64 binaries."""
import io
from pathlib import Path
import plistlib
import struct
import sys
import tarfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_repo import read_control


def check(path):
    fields = read_control(path)
    assert fields['Package'] == 'com.phoni.phoniglass'
    assert fields['Architecture'] == 'iphoneos-arm'
    assert 'firmware (>= 12.0)' in fields['Depends'] and 'firmware (<< 13.0)' in fields['Depends']
    with path.open('rb') as source:
        assert source.read(8) == b'!<arch>\n'
        payload = None
        while header := source.read(60):
            name = header[:16].decode().strip().rstrip('/')
            size = int(header[48:58])
            if name.startswith('data.tar'):
                payload = source.read(size)
                break
            source.seek(size + size % 2, 1)
    assert payload is not None, 'No package payload'
    with tarfile.open(fileobj=io.BytesIO(payload), mode='r:*') as archive:
        files = {member.name.removeprefix('./'): member for member in archive if member.isfile()}
        required = [
            'Library/MobileSubstrate/DynamicLibraries/PhoniGlass.dylib',
            'Library/MobileSubstrate/DynamicLibraries/PhoniGlass.plist',
            'Library/PreferenceBundles/PhoniGlassPrefs.bundle/PhoniGlassPrefs',
            'Library/PreferenceBundles/PhoniGlassPrefs.bundle/Info.plist',
            'Library/PreferenceBundles/PhoniGlassPrefs.bundle/Root.plist',
            'Library/PreferenceLoader/Preferences/PhoniGlass.plist',
        ]
        for name in required:
            assert name in files, 'Missing ' + name
        for name in (required[0], required[2]):
            data = archive.extractfile(files[name]).read()
            magic, cpu, subtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack_from('<8I', data)
            assert magic == 0xfeedfacf and cpu == 0x0100000c, 'Not a thin arm64 Mach-O: ' + name
            assert filetype in (6, 8), 'Not a dylib/bundle: ' + name
            offset, signed, min_version = 32, False, None
            for _ in range(ncmds):
                command, size = struct.unpack_from('<II', data, offset)
                assert size >= 8 and offset + size <= len(data)
                if command == 0x1d:
                    signature_offset, signature_size = struct.unpack_from('<II', data, offset + 8)
                    signed = signature_size > 0 and signature_offset + signature_size <= len(data)
                elif command == 0x25:
                    min_version = struct.unpack_from('<I', data, offset + 8)[0]
                elif command == 0x32:
                    platform, min_version = struct.unpack_from('<II', data, offset + 8)
                    assert platform == 2, 'Binary targets a non-iOS platform'
                offset += size
            assert signed, 'Missing ad-hoc code signature: ' + name
            assert min_version is not None and min_version <= 0x000c0508, 'Deployment target is newer than iOS 12.5.8'
            print('arm64, signed, iOS 12 deployment:', name)
        for name, member in files.items():
            assert not name.startswith('var/jb/'), 'Unexpected rootless file'
            if name.endswith('.plist'):
                plistlib.loads(archive.extractfile(member).read())
        injection = plistlib.loads(archive.extractfile(files[required[1]]).read())
        assert injection == {'Filter': {'Bundles': ['com.apple.springboard']}}
        root = plistlib.loads(archive.extractfile(files[required[4]]).read())
        settings = {item['key']: item for item in root['items'] if 'key' in item}
        expected = {'Enabled', 'Dock', 'FolderIcons', 'OpenFolders', 'ControlCenter', 'Notifications', 'LockClock', 'Strength', 'EdgeBrightness', 'DockInset', 'Material', 'Blur', 'Refraction', 'RefractionAmount', 'RefractionBand', 'BackdropRefraction', 'DockFullReflection', 'DockReflectionOpacity', 'LiveRefraction', 'ClockMatchesDock'}
        assert set(settings) == expected, 'Missing or unexpected Settings controls'
        assert settings['Enabled']['default'] is False, 'First beta must start disabled'
        assert settings['Refraction']['default'] is True
        assert fields['Version'] == '0.1.0~beta4'
        assert settings['LiveRefraction']['default'] is True and settings['ClockMatchesDock']['default'] is True
        assert settings['BackdropRefraction']['default'] is True and settings['DockFullReflection']['default'] is True
        for key in ['Dock', 'FolderIcons', 'OpenFolders', 'ControlCenter', 'Notifications', 'LockClock']:
            assert settings[key]['default'] is True
        for key, specifier in settings.items():
            assert specifier['defaults'] == 'com.phoni.phoniglass'
            assert specifier['PostNotification'] == 'com.phoni.phoniglass/changed'
            if specifier['cell'] == 'PSSliderCell':
                assert specifier['min'] <= specifier['default'] <= specifier['max']
        assert settings['Material']['validValues'] == ['auto', 'clear', 'frosted', 'dark']
        assert len(settings['Material']['validTitles']) == len(settings['Material']['validValues'])
        preferences = plistlib.loads(archive.extractfile(files[required[3]]).read())
        assert preferences['NSPrincipalClass'] == 'PGRootListController'
        loader = plistlib.loads(archive.extractfile(files[required[5]]).read())
        assert loader['entry']['bundle'] == 'PhoniGlassPrefs' and loader['entry']['detail'] == 'PGRootListController'
        assert all(name.startswith(('Library/MobileSubstrate/DynamicLibraries/', 'Library/PreferenceBundles/PhoniGlassPrefs.bundle/', 'Library/PreferenceLoader/Preferences/')) for name in files), 'Unexpected payload outside tweak/preferences'
        tweak = archive.extractfile(files[required[0]]).read()
        for name in ['SBDockView', 'SBFolderIconBackgroundView', 'SBFolderBackgroundView', 'CCUIContentModuleBackgroundView', 'NCNotificationShortLookView', 'SBFLockScreenDateView']:
            assert name.encode() in tweak, 'Missing integration: ' + name
        for name in ['PGRenderRefraction', 'PGRefractionView', 'SBWallpaperController']:
            assert name.encode() in tweak, 'Missing wallpaper refraction renderer: ' + name
        for name in ['PGSceneBegin', 'PGSceneLockChanged', 'PGPurgeRefractionCaches', '_UICreateScreenUIImage', 'SBLockScreenManager']:
            assert name.encode() in tweak, 'Missing scene lifecycle integration: ' + name
        for name in ['PGLiveRefractionView','CABackdropLayer','gaussianBlur','PLClockView','renderPreferences:date:systemSubtitleVisible:','com.phoni.phonilock/changed']:
            assert name.encode() in tweak, 'Missing live/PhoniLock integration: '+name
        prefs = archive.extractfile(files[required[2]]).read()
        assert b'_UICreateScreenUIImage' not in prefs, 'Settings preview must not capture the screen'
    print('Package verified: SpringBoard-only glass effects, signed arm64 binaries, iOS 12, 20 Settings controls, live lens and PhoniLock adapter, disabled by default:', path.name)


if __name__ == '__main__':
    for filename in sys.argv[1:]:
        check(Path(filename))
