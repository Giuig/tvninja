// Store screenshots: stages realistic content and walks through four screens.
//
// Run by ninja_material's shared capture script (shim store_screenshots.yml) in a
// PROFILE build, on an emulator in SystemUI demo mode. Profile, not debug: no
// debug banner, no layout-overflow stripes, and no debug seed playlist.
//
// The test cannot capture the system bars itself (a Flutter-side screenshot
// holds only the app), so at each screen it prints one marker line,
//
//   E2E_METRIC store_shot=<name>
//
// and holds the screen still; the runner sees the line in logcat and takes the
// picture with `adb exec-out screencap -p`, which includes the demo-mode
// status bar. The hold is a fixed time, not a handshake.
//
// State is staged through SharedPreferences before `app.main()`, the keys the
// app's AppStatsNotifier reads on start, as if an earlier session had saved it.
// Nothing here comes from a real device. Tabs are found by icon, never by label
// (the labels are localised). The Settings tab is never tapped.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tvninja/config/config.dart';
import 'package:tvninja/main.dart' as app;
import 'package:tvninja/pages/player_page.dart';

import 'support/boot.dart';

const _playlistId = 'store_shots_playlist';
const _playlistName = 'Italia TV';

/// The channel the player picture plays: a live iptv-org stream (it.m3u).
/// UNVERIFIED in the player until the first run; a dead stream fails the run.
const _playerChannelName = '70-80 TV';

Channel _ch(String name, String url, String? logo, String group) => Channel(
      name: name,
      url: url,
      logo: logo,
      group: group,
      playlistId: _playlistId,
    );

/// Real channels and real logo URLs from iptv-org's Italy list.
final List<Channel> _channels = [
  _ch(
      '7 Gold',
      'https://streamcdnr6-dddfac816632463dac50b21109dc1bb3.msvdn.net/live/S58803518/OOZape6Nxp4H/playlist.m3u8',
      'https://upload.wikimedia.org/wikipedia/commons/thumb/7/7a/7gold.jpg/960px-7gold.jpg',
      'Entertainment'),
  _ch(
      _playerChannelName,
      'https://585b674743bbb.streamlock.net/9050/9050/playlist.m3u8',
      'https://i.imgur.com/y4kNV3Q.png',
      'Music'),
  _ch('12 TV Parma', 'https://5929b138b139d.streamlock.net/12TVParma/livestream/playlist.m3u8',
      'https://i.imgur.com/mBYxWOg.png', 'General'),
  _ch('50 Canale', 'https://load-balancer.azotosolutions.com/cdnedge37/canale50/playlist.m3u8',
      'https://i.imgur.com/D3OTRzf.png', 'General'),
  _ch('111 TV', 'https://5db313b643fd8.streamlock.net/111/111/playlist.m3u8',
      'https://i.imgur.com/kVREx1Q.png', 'General'),
  _ch('A2i TV', 'https://stream.sen-gt.com/A2itv/myStream/playlist.m3u8',
      'https://i.imgur.com/YlDFir7.jpg', 'General'),
  _ch(
      'ACI Sport TV',
      'https://webstream.multistream.it/memfs/e2cb3629-c1a2-495b-b43a-9eb386f04ed8.m3u8',
      'https://i.imgur.com/U8cHMOt.png',
      'Sports'),
  _ch('Adnkronos', 'https://5e73cf528f404.streamlock.net/GR_sport/livestream/playlist.m3u8',
      'https://i.imgur.com/mEoDAf1.png', 'News'),
  _ch('Alma TV', 'http://151.0.207.99:1935/AlmaTv/AlmaTv/playlist.m3u8',
      'https://i.imgur.com/MfFOnJp.png', 'Lifestyle'),
  _ch('AltoAdige TV', 'https://5f204aff97bee.streamlock.net/AltoAdigeTV/livestream/playlist.m3u8',
      'https://i.imgur.com/yt7JJrn.png', 'General'),
  _ch('Antenna 2 TV', 'https://58f12ffd2447a.streamlock.net/Antenna2/livestream/playlist.m3u8',
      'https://i.imgur.com/kNrzk3X.png', 'General'),
  _ch(
      'Antenna Sicilia',
      'https://antennasicilialive.cdn.netrw.it/antennasicilialive/hls/ccr/antennasicilia/master.m3u8',
      'https://upload.wikimedia.org/wikipedia/commons/f/fc/Antennasicilia.png',
      'General'),
  _ch('Antenna Sud', 'https://live.antennasudwebtv.it:9443/hls/vod.m3u8',
      'https://i.imgur.com/Sf0bA4P.png', 'General'),
];

/// Pumps frames for [duration] of real time. `pumpAndSettle` is avoided: the
/// app has endless animations, so it may never settle.
Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  final sw = Stopwatch()..start();
  while (sw.elapsed < duration) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// True when [done] held before [timeout].
Future<bool> _pumpUntilOrTimeout(
  WidgetTester tester,
  bool Function() done, {
  required Duration timeout,
}) async {
  final sw = Stopwatch()..start();
  while (!done()) {
    if (sw.elapsed > timeout) return false;
    await tester.pump(const Duration(milliseconds: 100));
  }
  return true;
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  required Duration timeout,
  required String what,
}) async {
  if (!await _pumpUntilOrTimeout(tester, done, timeout: timeout)) {
    fail('Timed out after ${timeout.inSeconds} s waiting for: $what');
  }
}

/// Settles, announces the screen to the runner, and holds it still while the
/// runner takes the picture.
Future<void> _shot(
  WidgetTester tester,
  String name, {
  Duration settle = const Duration(milliseconds: 1500),
  Duration hold = const Duration(seconds: 6),
}) async {
  await _pumpFor(tester, settle);
  metric('store_shot', name);
  await _pumpFor(tester, hold);
}

Future<void> _stage() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();

  // Dark theme with the app's own seed (not the emulator's wallpaper colours).
  // No customAccentColor, so the seed is what colours the app.
  await prefs.setString('themeMode', 'dark');
  await prefs.setBool('useMaterialYou', false);

  final playlist = Playlist(
    id: _playlistId,
    name: _playlistName,
    url: 'https://iptv-org.github.io/iptv/countries/it.m3u',
    channels: _channels,
  );
  await prefs.setStringList('playlists', [jsonEncode(playlist.toJson())]);

  String id(String name) => _channels.firstWhere((c) => c.name == name).uniqueId;
  await prefs.setStringList('favorites', [
    for (final n in [
      _playerChannelName,
      '7 Gold',
      'ACI Sport TV',
      'Adnkronos',
      '111 TV',
      'AltoAdige TV',
      'Antenna 2 TV',
    ])
      id(n),
  ]);
  await prefs.setStringList('recentlyWatched', [
    id('Adnkronos'),
    id('7 Gold'),
    id('111 TV'),
  ]);
}

/// A tab of the bottom navigation bar, found by its icon.
Finder _tab(IconData icon) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.byIcon(icon),
    );

Future<void> _shots(WidgetTester tester) async {
  await _stage();

  // Cold launch, as a user would see it.
  app.main();
  await _pumpUntil(
      tester, () => find.byType(NavigationBar).evaluate().isNotEmpty,
      timeout: const Duration(seconds: 60), what: 'the navigation bar');

  // Enforcement 2 of 3: the app's own palette, not the wallpaper's. The seed is
  // a call argument inside lib/main.dart and cannot be imported, so it is
  // repeated here; the shim's seed-assert fails the job if the app's moves. The
  // resolved primary is also printed, so the first run measures the colour that
  // the shim's theme-probe is filled in from.
  final context = tester.element(find.byType(Scaffold).first);
  final primary = Theme.of(context).colorScheme.primary;
  final expected = ColorScheme.fromSeed(
    seedColor: Colors.indigo.shade400,
    brightness: Brightness.dark,
  ).primary;
  metric('theme_primary', primary.toARGB32().toRadixString(16).padLeft(8, '0'));
  expect(primary, expected,
      reason: 'the app is not showing its own seed palette');

  // A profile build never seeds a playlist, so an empty Home would mean the
  // staging did not take; fail loudly rather than ship an empty-state picture.
  await _pumpUntil(
      tester, () => find.text(_playerChannelName).evaluate().isNotEmpty,
      timeout: const Duration(seconds: 30),
      what: 'the staged favourite "$_playerChannelName" on Home');
  expect(find.byIcon(Icons.favorite_border), findsNothing);

  // 1. Home: stats and the favourites grid. Logos come from the network.
  await _shot(tester, '01_home', settle: const Duration(seconds: 5));

  // 2. Playlists.
  await tester.tap(_tab(Icons.playlist_play_outlined));
  await _pumpUntil(tester, () => find.text(_playlistName).evaluate().isNotEmpty,
      timeout: const Duration(seconds: 15),
      what: 'the staged playlist "$_playlistName"');
  await _shot(tester, '02_playlists');

  // 3. The playlist's channel list.
  await tester.tap(find.text(_playlistName).first);
  await _pumpUntil(
      tester, () => find.text(_playerChannelName).evaluate().isNotEmpty,
      timeout: const Duration(seconds: 15),
      what: 'the channel list with "$_playerChannelName"');
  await _shot(tester, '03_channels', settle: const Duration(seconds: 5));

  // 4. The player on a live stream.
  await tester.tap(find.text(_playerChannelName).first);
  await _pumpUntil(tester, () => find.byType(PlayerPage).evaluate().isNotEmpty,
      timeout: const Duration(seconds: 15), what: 'the player page');
  // Let the stream connect and show frames, then require that the page did not
  // land on its error view (the retry button is only shown there).
  await _pumpFor(tester, const Duration(seconds: 15));
  expect(find.byIcon(Icons.refresh), findsNothing,
      reason: 'the live stream "$_playerChannelName" did not play');
  await _shot(tester, '04_player',
      settle: const Duration(seconds: 2), hold: const Duration(seconds: 6));
}

void main() {
  initE2eBinding();

  testWidgets('store screenshots', timeout: const Timeout(Duration(minutes: 5)),
      (tester) async {
    await _shots(tester);
  });
}
