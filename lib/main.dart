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
  await library.load();
  player = PlayerController(api, library);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: MuzyColors.bg,
  ));
  runApp(const MuzyApp());
}

class MuzyApp extends StatelessWidget {
  const MuzyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MUZY',
        debugShowCheckedModeBanner: false,
        theme: muzyTheme(),
        home: const Splash(),
      );
}
