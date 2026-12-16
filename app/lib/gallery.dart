import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whole-app state: permission, albums, every photo/video, favourites, settings.
class Gallery extends ChangeNotifier {
  PermissionState? permission;
  bool loading = true;
  List<AssetPathEntity> albums = [];
  final Map<String, int> albumCounts = {};
  List<AssetEntity> all = [];
  Set<String> favs = {};
  ThemeMode themeMode = ThemeMode.dark;
  int columns = 4;

  SharedPreferences? _prefs;
  Timer? _reloadDebounce;
  bool _watching = false;

  bool get hasAccess =>
      permission == PermissionState.authorized ||
      permission == PermissionState.limited;
  bool get isLimited => permission == PermissionState.limited;

  List<AssetEntity> get favourites =>
      all.where((a) => favs.contains(a.id)).toList();

  static final FilterOptionGroup _newestFirst = FilterOptionGroup(
    orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)],
  );

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    favs = (_prefs!.getStringList('favs') ?? []).toSet();
    columns = (_prefs!.getInt('cols') ?? 4).clamp(2, 6);
    final t = _prefs!.getInt('theme') ?? ThemeMode.dark.index;
    themeMode = ThemeMode.values[t.clamp(0, ThemeMode.values.length - 1)];
    notifyListeners();
    await requestPermission();
  }

  Future<void> requestPermission() async {
    permission = await PhotoManager.requestPermissionExtend();
    if (!hasAccess) {
      loading = false;
      notifyListeners();
      return;
    }
    if (!_watching) {
      _watching = true;
      PhotoManager.addChangeCallback(_onLibraryChanged);
      PhotoManager.startChangeNotify();
    }
    await load();
  }

  void _onLibraryChanged(MethodCall call) {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 700), load);
  }

  Future<void> load() async {
    loading = all.isEmpty;
    notifyListeners();
    final paths = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      filterOption: _newestFirst,
    );
    final counts = <String, int>{};
    for (final p in paths) {
      counts[p.id] = await p.assetCountAsync;
    }
    final allPath = paths.where((p) => p.isAll).toList();
    albums = paths.where((p) => !p.isAll && (counts[p.id] ?? 0) > 0).toList()
      ..sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
    albumCounts
      ..clear()
      ..addAll(counts);

    if (allPath.isEmpty) {
      all = [];
    } else {
      all = await loadPath(allPath.first, onPage: (soFar) {
        all = soFar;
        loading = false;
        notifyListeners();
      });
    }
    loading = false;
    notifyListeners();
  }

  /// Loads every asset of [path], reporting progress after each page.
  static Future<List<AssetEntity>> loadPath(
    AssetPathEntity path, {
    void Function(List<AssetEntity> soFar)? onPage,
  }) async {
    const size = 400;
    final out = <AssetEntity>[];
    for (var page = 0;; page++) {
      final chunk = await path.getAssetListPaged(page: page, size: size);
      out.addAll(chunk);
      if (page == 0 || chunk.length < size) onPage?.call(List.of(out));
      if (chunk.length < size) break;
    }
    return out;
  }

  bool isFav(AssetEntity a) => favs.contains(a.id);

  void toggleFav(Iterable<AssetEntity> items, {bool? value}) {
    final list = items.toList();
    final make = value ?? !list.every(isFav);
    for (final a in list) {
      make ? favs.add(a.id) : favs.remove(a.id);
    }
    _prefs?.setStringList('favs', favs.toList());
    notifyListeners();
  }

  /// Asks Android to delete; returns the ids that were really removed.
  Future<Set<String>> delete(Iterable<AssetEntity> items) async {
    final ids = items.map((e) => e.id).toList();
    if (ids.isEmpty) return {};
    final done = (await PhotoManager.editor.deleteWithIds(ids)).toSet();
    if (done.isNotEmpty) {
      all = all.where((a) => !done.contains(a.id)).toList();
      favs.removeAll(done);
      _prefs?.setStringList('favs', favs.toList());
      notifyListeners();
    }
    return done;
  }

  void setColumns(int c) {
    columns = c.clamp(2, 6);
    _prefs?.setInt('cols', columns);
    notifyListeners();
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    _prefs?.setInt('theme', m.index);
    notifyListeners();
  }

  Future<void> pickMoreLimited() async {
    await PhotoManager.presentLimited();
    await load();
  }
}

final gallery = Gallery();
