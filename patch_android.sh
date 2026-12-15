#!/usr/bin/env bash
# يعدّل ملفات أندرويد لتشغيل الصوت بالخلفية (شغّله بعد: flutter create .)
set -e
python3 - <<'PY'
p='android/app/src/main/AndroidManifest.xml'
s=open(p,encoding='utf-8').read()
if 'audioservice' not in s:
    perms=('<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>'
           '<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>'
           '<uses-permission android:name="android.permission.WAKE_LOCK"/>'
           '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>')
    svc=('<service android:name="com.ryanheise.audioservice.AudioService" android:foregroundServiceType="mediaPlayback" android:exported="true">'
         '<intent-filter><action android:name="android.media.browse.MediaBrowserService"/></intent-filter></service>'
         '<receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver" android:exported="true">'
         '<intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter></receiver>')
    s=s.replace('<application',perms+'<application',1).replace('</application>',svc+'</application>')
    open(p,'w',encoding='utf-8').write(s)
PY
find android -name 'MainActivity.*' -exec sed -i \
  -e 's#io.flutter.embedding.android.FlutterActivity#com.ryanheise.audioservice.AudioServiceActivity#' \
  -e 's#FlutterActivity()#AudioServiceActivity()#' {} +
sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 23/; s/minSdkVersion flutter.minSdkVersion/minSdkVersion 23/' android/app/build.gradle* 2>/dev/null || true
echo "Android patched."
