"""Menyesuaikan folder android hasil `flutter create` untuk MUZY."""
import pathlib
import re

root = pathlib.Path("android/app/src/main")
manifest = root / "AndroidManifest.xml"
xml = manifest.read_text()

permissions = "".join(
    f'    <uses-permission android:name="android.permission.{p}"/>\n'
    for p in (
        "INTERNET",
        "WAKE_LOCK",
        "FOREGROUND_SERVICE",
        "FOREGROUND_SERVICE_MEDIA_PLAYBACK",
    )
)
xml = xml.replace("    <application", permissions + "    <application", 1)
xml = re.sub(r'android:label="[^"]*"', 'android:label="MUZY"', xml, count=1)
# just_audio memakai proxy lokal http://127.0.0.1
xml = xml.replace("<application", '<application\n        android:usesCleartextTraffic="true"', 1)
xml = xml.replace('android:name=".MainActivity"',
                  'android:name="com.ryanheise.audioservice.AudioServiceActivity"', 1)
service = """
        <service android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService"/>
            </intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON"/>
            </intent-filter>
        </receiver>
    </application>"""
xml = xml.replace("\n    </application>", service, 1)

for needle in ("AudioServiceActivity", "MediaButtonReceiver",
               "usesCleartextTraffic", "permission.INTERNET", 'label="MUZY"'):
    assert needle in xml, f"Gagal menambal manifest: {needle}"
manifest.write_text(xml)

# Ikon adaptif: gelombang suara oranye di latar gelap.
res = root / "res"
(res / "drawable").mkdir(exist_ok=True)
(res / "mipmap-anydpi-v26").mkdir(exist_ok=True)
bars = "".join(
    f'    <path android:strokeColor="#FF5A36" android:strokeWidth="7" '
    f'android:strokeLineCap="round" android:pathData="M{x},{54 - h}L{x},{54 + h}"/>\n'
    for x, h in ((34, 8), (44, 20), (54, 11), (64, 24), (74, 9))
)
(res / "drawable/muzy_fg.xml").write_text(
    '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
    '    android:width="108dp" android:height="108dp"\n'
    '    android:viewportWidth="108" android:viewportHeight="108">\n'
    + bars + "</vector>\n"
)
(res / "values/muzy_colors.xml").write_text(
    '<resources><color name="muzy_bg">#0E0D0B</color></resources>\n'
)
(res / "mipmap-anydpi-v26/ic_launcher.xml").write_text(
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@color/muzy_bg"/>\n'
    '    <foreground android:drawable="@drawable/muzy_fg"/>\n'
    '</adaptive-icon>\n'
)
# Layar pembuka gelap, tanpa kedip putih.
plain = (
    '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <item android:drawable="@color/muzy_bg"/>\n'
    '</layer-list>\n'
)
for folder in ("drawable", "drawable-v21"):
    (res / folder).mkdir(exist_ok=True)
    (res / folder / "launch_background.xml").write_text(plain)
for folder in ("values-v31", "values-night-v31"):
    (res / folder).mkdir(exist_ok=True)
    (res / folder / "styles.xml").write_text(
        '<resources>\n'
        '    <style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">\n'
        '        <item name="android:windowSplashScreenBackground">@color/muzy_bg</item>\n'
        '        <item name="android:windowBackground">@drawable/launch_background</item>\n'
        '    </style>\n'
        '</resources>\n'
    )
print("Android siap.")
