import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'app.dart';
import 'screens/splash.dart';
import 'services/player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.muzy.app.audio',
    androidNotificationChannelName: 'MUZY Playback',
    androidNotificationOngoing: true,
  );
  PaintingBinding.instance.imageCache
    ..maximumSize = 600
    ..maximumSizeBytes = 220 << 20;
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp]);
  await library.load();
  player = PlayerController(api, library);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const MuzyApp());
}

class MuzyApp extends StatelessWidget {
  const MuzyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MUZY',
        debugShowCheckedModeBanner: false,
        theme: muzyTheme(),
        scrollBehavior: const MuzyScroll(),
        home: const Splash(),
      );
}
