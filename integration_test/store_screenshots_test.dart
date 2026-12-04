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

const _playlistId = 'store_shots_usa';
const _playlistName = 'USA Live TV';
const _newsPlaylistId = 'store_shots_news';
const _moviesPlaylistId = 'store_shots_movies';

/// The channel the player picture plays: ABC News Live's own Akamai CMAF manifest,
/// taken from iptv-org's us.m3u. The only channel here that has to stream, and the
/// one the test fails on if it does not. Checked on 2026-12-04: its variant playlist
/// was rolling a media sequence, so the stream was live off-device that day. Whether it
/// reaches the emulator and paints a frame is what this test's own assertion settles.
const _playerChannelName = 'ABC News Live';

Channel _ch(String name, String url, String? logo, String group,
        {String playlistId = _playlistId}) =>
    Channel(
      name: name,
      url: url,
      logo: logo,
      group: group,
      playlistId: playlistId,
    );

/// Real American channels, real logo URLs, from iptv-org's US list. Display names
/// drop that list's "(1080p)" / "[Geo-blocked]" suffixes, which would read as noise
/// in a store picture; the stream and logo URLs are untouched.
///
/// Order is deliberate: the channel page lists them as given, so the most
/// recognisable names are the ones in the visible rows of 03_channels, and the
/// groups spread wide enough to fill its filter-chip row.
final List<Channel> _channels = [
  _ch(
      'ABC News Live',
      'https://abcnews-livestreams.akamaized.net/out/v1/42a9b78d0a1f4b6599bbdfb1ae512bc4/abcn-live-01-cmaf-manifest/abcn-live-01-index.m3u8',
      'https://upload.wikimedia.org/wikipedia/commons/thumb/6/63/ABC_News_Live_logo_2021.svg/960px-ABC_News_Live_logo_2021.svg.png',
      'News'),
  _ch(
      'CBS News 24/7',
      'https://jmp2.uk/plu-6350fdd266e9ea0007bedec5.m3u8',
      'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b0/CBS_News_247_logo.svg/960px-CBS_News_247_logo.svg.png',
      'News'),
  _ch(
      'NBC News Now',
      'https://d1si3n1st4nkgb.cloudfront.net/10502/88896001/hls/master.m3u8?ads.xumo_channelId=88896001',
      'https://i.imgur.com/JZt2qh5.png',
      'News'),
  _ch(
      'Fox Weather',
      'https://aka-live1050.delivery.roku.com/2ff50939-341e-4fa8-becf-718769322f14/t2-origin/out/v1/live.m3u8',
      'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b9/Fox_Weather_logo.svg/960px-Fox_Weather_logo.svg.png',
      'Weather'),
  _ch(
      'Bloomberg Originals',
      'https://bloomberg.com/media-manifest/streams/qt.m3u8',
      'https://jiotvimages.cdn.jio.com/dare_images/images/Bloomberg_Originals.png',
      'Business'),
  _ch(
      'Court TV',
      'https://cdn-uw2-prod.tsv2.amagi.tv/linear/amg01438-ewscrippscompan-courttv-tablo/playlist.m3u8',
      'https://i.imgur.com/jOKA735.png',
      'Documentary'),
  _ch(
      'Stadium',
      'https://wurl120sports.global.transmit.live/hls/6865b0ce3b41686108809e5a/v1/stadium_gracenote/vizio_us/latest/main/hls/playlist.m3u8',
      'https://i.imgur.com/SnZOiER.png',
      'Sports'),
  _ch(
      'Tastemade',
      'https://rakutenaa-tm-intl-aus-rakuten-eu-n1gtg.amagi.tv/playlist/rakutenAA-tm-intl-aus-rakuten-eu/playlist.m3u8',
      'https://i.imgur.com/xP7Ehn8.png',
      'Cooking'),
  _ch('MST3K', 'https://mst3k-roku.amagi.tv/playlist.m3u8',
      'https://i.imgur.com/2LSdcga.png', 'Series'),
  _ch(
      'PBS Kids',
      'https://livestream.pbskids.org/out/v1/14507d931bbe48a69287e4850e53443c/est.m3u8',
      'https://i.imgur.com/fg8c9WK.png',
      'Kids'),
  _ch(
      'Cheddar News',
      'https://hls.livecdn.io/cheddar.com/cheddar/playlist.m3u8',
      'https://i.imgur.com/tuP9GW8.png',
      'News'),
  _ch(
      'AccuWeather Now',
      'https://cdn-ue1-prod.tsv2.amagi.tv/linear/amg00684-accuweather-accuweather-plex/playlist.m3u8',
      'https://i.imgur.com/M8wbVYK.png',
      'Weather'),
  _ch(
      'Law & Crime',
      'https://a-cdn.klowdtv.com/live3/law_720p/playlist.m3u8',
      'https://yt3.googleusercontent.com/CRP3YudPa55QypbDnIvuh3erLZTsn2HK8ESR-2fJFFiLJVf7US2CKQELCKK_UowmHA3wCjAdxg=s512-c-k-c0x00ffffff-no-rj',
      'Documentary'),
  _ch(
      'Scripps News',
      'https://aka-live1050.delivery.roku.com/a48b72c9-5755-4ede-9dac-9e51e4ca5cc8/t2-origin/out/v1/live.m3u8',
      'https://i.imgur.com/W0Jvi5o.png',
      'News'),
  _ch(
      'Reuters TV',
      'https://amg00453-reuters-amg00453c1-rakuten-uk-2110.playouts.now.amagi.tv/playlist/amg00453-reuters-reuters-rakutenuk/playlist.m3u8',
      'https://i.imgur.com/6eQ2nCJ.png',
      'News'),
  _ch(
      'RiffTrax',
      'https://wurlrifftrax.global.transmit.live/hls/68222b9cbe836edbe6f39e74/playlist.m3u8',
      'https://i.imgur.com/hM4yKMn.png',
      'Comedy'),
  _ch(
      'Baby Shark TV',
      'https://newidco-babysharktv-1-us.roku.wurl.tv/playlist.m3u8',
      'https://i.imgur.com/SbBKr8L.png',
      'Kids'),
  _ch('Classic Movies', 'https://jmp2.uk/plu-561c5b0dada51f8004c4d855.m3u8',
      'https://i.imgur.com/pQJxov2.png', 'Movies'),
];

/// The other two playlists exist so Home's counts and the playlist rows look like a
/// real install - 02_playlists was one thin row before. Neither is ever opened, so no
/// logo of theirs is drawn and no stream of theirs is played.
final List<Channel> _newsChannels = [
  _ch(
      'CBS News New York',
      'https://cbsn-ny.cbsnstream.cbsnews.com/out/v1/ec3897d58a9b45129a77d67aa247d136/master.m3u8',
      'https://i.imgur.com/bpc4v0u.png',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'CBS News Los Angeles',
      'https://cbsn-la.cbsnstream.cbsnews.com/out/v1/57b6c4534a164accb6b1872b501e0028/master.m3u8',
      'https://i.imgur.com/klULxMV.png',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'CBS News Chicago',
      'https://cbsn-chi.cbsnstream.cbsnews.com/out/v1/b2fc0d5715d54908adf07f97d2616646/master.m3u8',
      'https://i.imgur.com/qGbVQir.png',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'CBS News Boston',
      'https://cbsn-bos.cbsnstream.cbsnews.com/out/v1/589d66ec6eb8434c96c28de0370d1326/master.m3u8',
      'https://i.imgur.com/9un7R3N.png',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'CBS News Miami',
      'https://cbsn-mia.cbsnstream.cbsnews.com/out/v1/ac174b7938264d24ae27e56f6584bca0/master.m3u8',
      'https://i.imgur.com/DExbVa9.png',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'CBS News Bay Area',
      'https://cbsn-sf.cbsnstream.cbsnews.com/out/v1/dac63c1abb3f4a2dac9f508f44bb072a/master.m3u8',
      'https://static.wikia.nocookie.net/logopedia/images/1/1a/Logo-cbsn-bayarea-1920x1080.jpg/revision/latest/scale-to-width-down/512',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'CBS News Philly',
      'https://cbsn-phi.cbsnstream.cbsnews.com/out/v1/5c9ad3e215984b0e9ad845b335216b72/master.m3u8',
      'https://i.imgur.com/FmtTbNY.png',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'CBS News Detroit',
      'https://cbsn-det.cbsnstream.cbsnews.com/out/v1/169f5c001bc74fa7a179b19c20fea069/master.m3u8',
      'https://i.imgur.com/cMels2Y.png',
      'News',
      playlistId: _newsPlaylistId),
  _ch(
      'Fox Weather KTVU',
      'https://amg00488-foxdigital-fox2sanfranciscoktvu-vizious-cshim.amagi.tv/playlist/amg00488-foxdigital-fox2sanfranciscoktvu-vizious/playlist.m3u8',
      'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b9/Fox_Weather_logo.svg/960px-Fox_Weather_logo.svg.png',
      'Weather',
      playlistId: _newsPlaylistId),
  _ch(
      'Fox Weather WOFL',
      'https://amg00488-foxdigital-fox35orlandowofl-vizious-i7zzw.amagi.tv/playlist/amg00488-foxdigital-fox35orlandowofl-vizious/playlist.m3u8',
      'https://i.imgur.com/9zu00TZ.png',
      'Weather',
      playlistId: _newsPlaylistId),
  _ch(
      'Newsy',
      'https://547f72e6652371c3.mediapackage.us-east-1.amazonaws.com/out/v1/e3e6e29095844c4ba7d887f01e44a5ef/index.m3u8',
      'https://upload.wikimedia.org/wikipedia/commons/thumb/6/69/Newsy_2021.svg/960px-Newsy_2021.svg.png',
      'News',
      playlistId: _newsPlaylistId),
];

final List<Channel> _moviesChannels = [
  _ch(
      'Classic Movie Westerns',
      'https://jmp2.uk/plu-61f33318210549000806a530.m3u8',
      'https://images.pluto.tv/channels/61f33318210549000806a530/colorLogoPNG.png',
      'Movies',
      playlistId: _moviesPlaylistId),
  _ch('Classic TV Comedy', 'https://jmp2.uk/plu-5f15e32b297f96000768f928.m3u8',
      'https://i.imgur.com/wg5I5Fb.png', 'Comedy',
      playlistId: _moviesPlaylistId),
  _ch('Classic TV Drama', 'https://jmp2.uk/plu-5f15e3cccf49290007053c67.m3u8',
      'https://i.imgur.com/XHQxv0x.png', 'Classic',
      playlistId: _moviesPlaylistId),
  _ch(
      'Classic TV Crime Drama',
      'https://jmp2.uk/plu-61325c4f982acd000723287e.m3u8',
      'https://images.pluto.tv/channels/61325c4f982acd000723287e/colorLogoPNG.png',
      'Classic',
      playlistId: _moviesPlaylistId),
  _ch(
      'Classic TV Families',
      'https://jmp2.uk/plu-61325d18f5166c00081b84e0.m3u8',
      'https://images.pluto.tv/channels/62e91af00c43540007f2bb43/colorLogoPNG.png',
      'Classic',
      playlistId: _moviesPlaylistId),
  _ch(
      'ARTFLIX Movie Classics',
      'https://amogonetworx-artflix-1-nl.samsung.wurl.tv/playlist.m3u8',
      'https://i.imgur.com/5pOZQB4.png',
      'Movies',
      playlistId: _moviesPlaylistId),
  _ch(
      'Cinemax Classics',
      'http://23.237.104.106:8080/USA_5STARMAX/index.m3u8',
      'https://upload.wikimedia.org/wikipedia/en/thumb/6/66/Cinemax_Classics_Logo.png/960px-Cinemax_Classics_Logo.png',
      'Movies',
      playlistId: _moviesPlaylistId),
  _ch(
      'TVS Classic Movies',
      'https://rpn.bozztv.com/gusa/gusa-tvsclassicmovies/index.m3u8',
      'https://i.imgur.com/st1xMsw.png',
      'Movies',
      playlistId: _moviesPlaylistId),
  _ch(
      'Doctor Who Classic',
      'https://bbc-classicdrwho-1-us.roku.wurl.tv/playlist.m3u8',
      'https://i.imgur.com/JIqJQQM.png',
      'Series',
      playlistId: _moviesPlaylistId),
  _ch(
      'BET Classics',
      'https://jmp2.uk/plu-60f85644a9493e0007a1f035.m3u8',
      'https://images.pluto.tv/channels/60f85644a9493e0007a1f035/colorLogoPNG_1759339662769.png',
      'Entertainment',
      playlistId: _moviesPlaylistId),
  _ch('Classica', 'https://jmp2.uk/plu-5f779951372da90007fd45e8.m3u8',
      'https://i.imgur.com/bLjmQTU.png', 'Music',
      playlistId: _moviesPlaylistId),
  _ch('PBS Nature', 'https://d3mr43kyql7wgk.cloudfront.net/PBS_Nature.m3u8',
      'https://i.imgur.com/Brry7cZ.png', 'Documentary',
      playlistId: _moviesPlaylistId),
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

  final playlists = [
    Playlist(
      id: _playlistId,
      name: _playlistName,
      url: 'https://iptv-org.github.io/iptv/countries/us.m3u',
      channels: _channels,
    ),
    Playlist(
      id: _newsPlaylistId,
      name: 'News & Weather',
      url: 'https://iptv-org.github.io/iptv/categories/news.m3u',
      channels: _newsChannels,
    ),
    Playlist(
      id: _moviesPlaylistId,
      name: 'Movies & Classics',
      url: 'https://iptv-org.github.io/iptv/categories/classic.m3u',
      channels: _moviesChannels,
    ),
  ];
  await prefs.setStringList(
      'playlists', [for (final p in playlists) jsonEncode(p.toJson())]);

  String id(String name) =>
      _channels.firstWhere((c) => c.name == name).uniqueId;
  await prefs.setStringList('favorites', [
    for (final n in [
      'ABC News Live',
      'Fox Weather',
      'Court TV',
      'Stadium',
      'Tastemade',
      'MST3K',
      'PBS Kids',
      'Bloomberg Originals',
    ])
      id(n)
  ]);
  await prefs.setStringList('recentlyWatched', [
    for (final n in [
      'ABC News Live',
      'Cheddar News',
      'Stadium',
    ])
      id(n)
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
  // 3 s, not the default 1.5. Run 47290521024's picture of this page showed a faint
  // second copy of the navigation icons, which is what a shot taken part-way through
  // the page transition looks like. Read off that picture, not measured.
  await _shot(tester, '02_playlists', settle: const Duration(seconds: 3));

  // 3. The playlist's channel list.
  await tester.tap(find.text(_playlistName).first);
  await _pumpUntil(
      tester, () => find.text(_playerChannelName).evaluate().isNotEmpty,
      timeout: const Duration(seconds: 15),
      what: 'the channel list with "$_playerChannelName"');
  // 8 s, up from 5. This playlist holds 18 channels where it held 13, so more logos
  // have to arrive from the network before the shot; how many the list actually builds
  // is not measured. Raise it again if a run comes back with grey placeholders.
  await _shot(tester, '03_channels', settle: const Duration(seconds: 8));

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
