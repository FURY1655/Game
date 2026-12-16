import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

import 'actions.dart';
import 'gallery.dart';
import 'main.dart' show gold;
import 'thumb.dart';
import 'viewer.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: gallery,
      builder: (context, _) => Scaffold(
        body: IndexedStack(
          index: tab,
          children: [
            MediaPage(
              title: 'الصور',
              assets: gallery.all,
              grouped: true,
              loading: gallery.loading,
              emptyText: 'مفيش صور أو فيديوهات على الموبايل',
            ),
            const AlbumsPage(),
            MediaPage(
              title: 'المفضلة',
              assets: gallery.favourites,
              grouped: false,
              emptyText: 'اضغط على القلب في أي صورة عشان تظهر هنا',
              emptyIcon: Icons.favorite_border_rounded,
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.photo_outlined),
                selectedIcon: Icon(Icons.photo_rounded),
                label: 'الصور'),
            NavigationDestination(
                icon: Icon(Icons.photo_album_outlined),
                selectedIcon: Icon(Icons.photo_album_rounded),
                label: 'الألبومات'),
            NavigationDestination(
                icon: Icon(Icons.favorite_border_rounded),
                selectedIcon: Icon(Icons.favorite_rounded),
                label: 'المفضلة'),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- media grid

class MediaPage extends StatefulWidget {
  const MediaPage({
    super.key,
    required this.title,
    required this.assets,
    this.grouped = true,
    this.loading = false,
    this.emptyText = 'مفيش حاجة هنا',
    this.emptyIcon = Icons.photo_library_outlined,
    this.showBack = false,
  });

  final String title;
  final List<AssetEntity> assets;
  final bool grouped, loading, showBack;
  final String emptyText;
  final IconData emptyIcon;

  @override
  State<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends State<MediaPage> {
  final selected = <String>{};
  bool get selecting => selected.isNotEmpty;

  List<AssetEntity> get selectedAssets =>
      widget.assets.where((a) => selected.contains(a.id)).toList();

  @override
  void didUpdateWidget(MediaPage old) {
    super.didUpdateWidget(old);
    final ids = widget.assets.map((a) => a.id).toSet();
    selected.removeWhere((id) => !ids.contains(id));
  }

  void toggle(AssetEntity a) => setState(
      () => selected.contains(a.id) ? selected.remove(a.id) : selected.add(a.id));

  void open(int index) {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (_, __, ___) =>
          Viewer(assets: widget.assets, initialIndex: index),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ));
  }

  PreferredSizeWidget _appBar() {
    if (selecting) {
      final items = selectedAssets;
      final allFav = items.isNotEmpty && items.every(gallery.isFav);
      return AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => setState(selected.clear),
        ),
        title: Text('${selected.length} متحدد'),
        actions: [
          IconButton(
            tooltip: 'تحديد الكل',
            icon: const Icon(Icons.select_all_rounded),
            onPressed: () => setState(
                () => selected.addAll(widget.assets.map((a) => a.id))),
          ),
          IconButton(
            tooltip: 'مشاركة',
            icon: const Icon(Icons.share_rounded),
            onPressed: () => shareAssets(items),
          ),
          IconButton(
            tooltip: 'المفضلة',
            icon: Icon(allFav
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded),
            onPressed: () {
              gallery.toggleFav(items);
              setState(() {});
            },
          ),
          IconButton(
            tooltip: 'مسح',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              final done = await confirmDelete(context, items);
              if (done.isNotEmpty) setState(() => selected.removeAll(done));
            },
          ),
        ],
      );
    }
    return AppBar(
      automaticallyImplyLeading: widget.showBack,
      title: Text(widget.title),
      actions: [
        IconButton(
          tooltip: 'تكبير',
          icon: const Icon(Icons.zoom_in_rounded),
          onPressed: gallery.columns > 2
              ? () => gallery.setColumns(gallery.columns - 1)
              : null,
        ),
        IconButton(
          tooltip: 'تصغير',
          icon: const Icon(Icons.zoom_out_rounded),
          onPressed: gallery.columns < 6
              ? () => gallery.setColumns(gallery.columns + 1)
              : null,
        ),
        if (!widget.showBack)
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showSettings(context),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selecting) setState(selected.clear);
      },
      child: Scaffold(
        appBar: _appBar(),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (widget.loading && widget.assets.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: gold));
    }
    if (widget.assets.isEmpty) {
      return _Empty(text: widget.emptyText, icon: widget.emptyIcon);
    }
    final cols = gallery.columns;
    final slivers = <Widget>[];

    if (gallery.isLimited) {
      slivers.add(SliverToBoxAdapter(child: _LimitedBanner()));
    }

    Widget tile(AssetEntity a, int index) => MediaThumb(
          asset: a,
          fav: gallery.isFav(a),
          selecting: selecting,
          selected: selected.contains(a.id),
          onTap: () => selecting ? toggle(a) : open(index),
          onLongPress: () => toggle(a),
        );

    SliverGrid grid(List<AssetEntity> items, int offset) => SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => tile(items[i], offset + i),
            childCount: items.length,
          ),
        );

    if (widget.grouped) {
      var offset = 0;
      for (final g in groupByDay(widget.assets)) {
        final items = g.items;
        final allSel = items.every((a) => selected.contains(a.id));
        slivers.add(SliverToBoxAdapter(
          child: _DayHeader(
            label: dayLabel(g.day),
            count: items.length,
            selecting: selecting,
            allSelected: allSel,
            onSelectAll: () => setState(() {
              if (allSel) {
                selected.removeAll(items.map((a) => a.id));
              } else {
                selected.addAll(items.map((a) => a.id));
              }
            }),
          ),
        ));
        slivers.add(grid(items, offset));
        offset += items.length;
      }
    } else {
      slivers.add(grid(widget.assets, 0));
    }
    slivers.add(SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            _countText(widget.assets),
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    ));

    return Scrollbar(
      interactive: true,
      thickness: 6,
      radius: const Radius.circular(6),
      child: RefreshIndicator(
        color: gold,
        onRefresh: gallery.load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: slivers,
        ),
      ),
    );
  }
}

String _countText(List<AssetEntity> list) {
  final v = list.where((a) => a.type == AssetType.video).length;
  final p = list.length - v;
  final parts = <String>[
    if (p > 0) '$p صورة',
    if (v > 0) '$v فيديو',
  ];
  return parts.join(' • ');
}

class DayGroup {
  DayGroup(this.day, this.items);
  final DateTime day;
  final List<AssetEntity> items;
}

List<DayGroup> groupByDay(List<AssetEntity> list) {
  final out = <DayGroup>[];
  for (final a in list) {
    final d = a.createDateTime;
    final day = DateTime(d.year, d.month, d.day);
    if (out.isEmpty || out.last.day != day) {
      out.add(DayGroup(day, [a]));
    } else {
      out.last.items.add(a);
    }
  }
  return out;
}

String dayLabel(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'النهارده';
  if (diff == 1) return 'امبارح';
  if (diff < 7) return DateFormat.EEEE('ar').format(day);
  if (day.year == now.year) return DateFormat.MMMMEEEEd('ar').format(day);
  return DateFormat.yMMMMd('ar').format(day);
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.label,
    required this.count,
    required this.selecting,
    required this.allSelected,
    required this.onSelectAll,
  });

  final String label;
  final int count;
  final bool selecting, allSelected;
  final VoidCallback onSelectAll;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 18, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: t.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (selecting)
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onSelectAll,
              icon: Icon(
                allSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: allSelected ? gold : t.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Text('$count',
                style: t.textTheme.bodySmall
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _LimitedBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        color: gold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: gold, size: 20),
          const SizedBox(width: 10),
          const Expanded(child: Text('إنت سامح ببعض الصور بس')),
          TextButton(
            onPressed: gallery.pickMoreLimited,
            child: const Text('اختار أكتر'),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 72, color: c.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: c, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- albums

class AlbumsPage extends StatelessWidget {
  const AlbumsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final albums = gallery.albums;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الألبومات'),
        actions: [
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showSettings(context),
          ),
        ],
      ),
      body: albums.isEmpty
          ? (gallery.loading
              ? const Center(child: CircularProgressIndicator(color: gold))
              : const _Empty(
                  text: 'مفيش ألبومات', icon: Icons.photo_album_outlined))
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 18,
                crossAxisSpacing: 14,
                childAspectRatio: 0.82,
              ),
              itemCount: albums.length,
              itemBuilder: (context, i) => _AlbumTile(album: albums[i]),
            ),
    );
  }
}

class _AlbumTile extends StatefulWidget {
  const _AlbumTile({required this.album});
  final AssetPathEntity album;

  @override
  State<_AlbumTile> createState() => _AlbumTileState();
}

class _AlbumTileState extends State<_AlbumTile> {
  late Future<List<AssetEntity>> cover;

  @override
  void initState() {
    super.initState();
    cover = widget.album.getAssetListRange(start: 0, end: 1);
  }

  @override
  void didUpdateWidget(_AlbumTile old) {
    super.didUpdateWidget(old);
    if (old.album.id != widget.album.id) {
      cover = widget.album.getAssetListRange(start: 0, end: 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final count = gallery.albumCounts[widget.album.id] ?? 0;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AlbumPage(album: widget.album),
      )),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                color: t.colorScheme.surfaceContainerHighest,
                width: double.infinity,
                child: FutureBuilder<List<AssetEntity>>(
                  future: cover,
                  builder: (context, snap) {
                    final list = snap.data;
                    if (list == null || list.isEmpty) return const SizedBox();
                    return Image(
                      image: AssetEntityImageProvider(list.first,
                          isOriginal: false,
                          thumbnailSize: const ThumbnailSize.square(400)),
                      fit: BoxFit.cover,
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text('$count',
              style: t.textTheme.bodySmall
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key, required this.album});
  final AssetPathEntity album;

  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  List<AssetEntity> assets = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    gallery.addListener(_sync);
    _load();
  }

  @override
  void dispose() {
    gallery.removeListener(_sync);
    super.dispose();
  }

  // drop anything deleted elsewhere in the app
  void _sync() {
    if (!mounted) return;
    final ids = gallery.all.map((a) => a.id).toSet();
    setState(() {
      if (ids.isNotEmpty) assets = assets.where((a) => ids.contains(a.id)).toList();
    });
  }

  Future<void> _load() async {
    await Gallery.loadPath(widget.album, onPage: (soFar) {
      if (mounted) {
        setState(() {
          assets = soFar;
          loading = false;
        });
      }
    });
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return MediaPage(
      title: widget.album.name,
      assets: assets,
      grouped: true,
      loading: loading,
      showBack: true,
    );
  }
}

// ---------------------------------------------------------------- settings

void showSettings(BuildContext context) {
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => ListenableBuilder(
      listenable: gallery,
      builder: (ctx, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('الشكل',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_rounded),
                      label: Text('تلقائي')),
                  ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_rounded),
                      label: Text('فاتح')),
                  ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_rounded),
                      label: Text('غامق')),
                ],
                selected: {gallery.themeMode},
                onSelectionChanged: (s) => gallery.setTheme(s.first),
              ),
              const SizedBox(height: 22),
              Text('حجم الشبكة: ${gallery.columns} في الصف',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              Slider(
                value: gallery.columns.toDouble(),
                min: 2,
                max: 6,
                divisions: 4,
                activeColor: gold,
                label: '${gallery.columns}',
                onChanged: (v) => gallery.setColumns(v.round()),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text('ELMANSY Gallery 1.0.0',
                    style: TextStyle(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
