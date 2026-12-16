import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:video_player/video_player.dart';

import 'actions.dart';
import 'gallery.dart';
import 'main.dart' show gold;

class Viewer extends StatefulWidget {
  const Viewer({super.key, required this.assets, required this.initialIndex});
  final List<AssetEntity> assets;
  final int initialIndex;

  @override
  State<Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<Viewer> {
  late List<AssetEntity> items = List.of(widget.assets);
  late int index = widget.initialIndex.clamp(0, items.length - 1);
  late final PageController pager = PageController(initialPage: index);
  bool chrome = true;
  bool zoomed = false;
  double dragY = 0;

  AssetEntity get current => items[index];

  @override
  void initState() {
    super.initState();
    gallery.addListener(_onGallery);
  }

  @override
  void dispose() {
    gallery.removeListener(_onGallery);
    pager.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onGallery() {
    if (mounted) setState(() {});
  }

  void _toggleChrome() {
    setState(() => chrome = !chrome);
    SystemChrome.setEnabledSystemUIMode(
        chrome ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky);
  }

  Future<void> _delete() async {
    final done = await confirmDelete(context, [current]);
    if (done.isEmpty || !mounted) return;
    setState(() {
      items.removeWhere((a) => done.contains(a.id));
      if (items.isEmpty) return;
      index = index.clamp(0, items.length - 1);
    });
    if (items.isEmpty) {
      Navigator.of(context).pop();
    } else {
      pager.jumpToPage(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox();
    final a = current;
    final fav = gallery.isFav(a);
    final opacity = (1 - dragY.abs() / 400).clamp(0.0, 1.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black.withValues(alpha: opacity),
        body: Stack(
          children: [
            // swipe down to close
            GestureDetector(
              onVerticalDragUpdate: zoomed
                  ? null
                  : (d) => setState(() => dragY += d.delta.dy),
              onVerticalDragEnd: zoomed ? null : (d) {
                if (dragY.abs() > 120 ||
                    (d.primaryVelocity ?? 0).abs() > 900) {
                  Navigator.of(context).pop();
                } else {
                  setState(() => dragY = 0);
                }
              },
              child: Transform.translate(
                offset: Offset(0, dragY),
                child: PhotoViewGallery.builder(
                  pageController: pager,
                  itemCount: items.length,
                  backgroundDecoration:
                      const BoxDecoration(color: Colors.transparent),
                  onPageChanged: (i) => setState(() {
                    index = i;
                    zoomed = false;
                  }),
                  scaleStateChangedCallback: (s) => setState(
                      () => zoomed = s != PhotoViewScaleState.initial),
                  loadingBuilder: (_, __) => const Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: gold),
                    ),
                  ),
                  builder: (context, i) {
                    final item = items[i];
                    if (item.type == AssetType.video) {
                      return PhotoViewGalleryPageOptions.customChild(
                        disableGestures: true,
                        child: VideoPage(
                          asset: item,
                          active: i == index,
                          onTap: _toggleChrome,
                        ),
                      );
                    }
                    return PhotoViewGalleryPageOptions(
                      imageProvider:
                          AssetEntityImageProvider(item, isOriginal: true),
                      heroAttributes:
                          PhotoViewHeroAttributes(tag: 'a-${item.id}'),
                      minScale: PhotoViewComputedScale.contained,
                      initialScale: PhotoViewComputedScale.contained,
                      maxScale: PhotoViewComputedScale.covered * 4,
                      filterQuality: FilterQuality.high,
                      onTapUp: (_, __, ___) => _toggleChrome(),
                      errorBuilder: (_, __, ___) => const Center(
                        child: Icon(Icons.broken_image_outlined,
                            color: Colors.white54, size: 64),
                      ),
                    );
                  },
                ),
              ),
            ),
            // top bar
            _Fade(
              visible: chrome && dragY == 0,
              child: Align(
                alignment: Alignment.topCenter,
                child: _Bar(
                  top: true,
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              DateFormat.yMMMMd('ar').format(a.createDateTime),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700),
                            ),
                            Text(
                              DateFormat.jm('ar').format(a.createDateTime),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Text('${index + 1} / ${items.length}',
                          style: const TextStyle(color: Colors.white70)),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
              ),
            ),
            // bottom bar
            _Fade(
              visible: chrome && dragY == 0,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: _Bar(
                  top: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _Action(
                        icon: Icons.share_rounded,
                        label: 'مشاركة',
                        onTap: () => shareAssets([a]),
                      ),
                      _Action(
                        icon: fav
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: fav ? gold : Colors.white,
                        label: 'مفضلة',
                        onTap: () => gallery.toggleFav([a]),
                      ),
                      _Action(
                        icon: Icons.info_outline_rounded,
                        label: 'تفاصيل',
                        onTap: () => showInfo(context, a),
                      ),
                      _Action(
                        icon: Icons.delete_outline_rounded,
                        label: 'مسح',
                        onTap: _delete,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fade extends StatelessWidget {
  const _Fade({required this.visible, required this.child});
  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: child,
        ),
      );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.top, required this.child});
  final bool top;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: top ? Alignment.topCenter : Alignment.bottomCenter,
          end: top ? Alignment.bottomCenter : Alignment.topCenter,
          colors: const [Color(0xCC000000), Color(0x00000000)],
        ),
      ),
      child: SafeArea(
        top: top,
        bottom: !top,
        child: Padding(
          padding: EdgeInsets.fromLTRB(4, top ? 4 : 18, 4, top ? 18 : 6),
          child: child,
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 36,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- video

class VideoPage extends StatefulWidget {
  const VideoPage({
    super.key,
    required this.asset,
    required this.active,
    required this.onTap,
  });
  final AssetEntity asset;
  final bool active;
  final VoidCallback onTap;

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  VideoPlayerController? ctrl;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final File? f = await widget.asset.file;
    if (!mounted) return;
    if (f == null) {
      setState(() => failed = true);
      return;
    }
    final c = VideoPlayerController.file(f);
    try {
      await c.initialize();
    } catch (_) {
      await c.dispose();
      if (mounted) setState(() => failed = true);
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    c.addListener(() {
      if (mounted) setState(() {});
    });
    setState(() => ctrl = c);
    if (widget.active) c.play();
  }

  @override
  void didUpdateWidget(VideoPage old) {
    super.didUpdateWidget(old);
    if (old.active && !widget.active) ctrl?.pause();
  }

  @override
  void dispose() {
    ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ctrl;
    if (failed) {
      return const Center(
        child: Text('الفيديو ده مش بيشتغل',
            style: TextStyle(color: Colors.white70)),
      );
    }
    if (c == null || !c.value.isInitialized) {
      return Center(
        child: Image(
          image: AssetEntityImageProvider(widget.asset,
              isOriginal: false,
              thumbnailSize: const ThumbnailSize.square(600)),
          fit: BoxFit.contain,
        ),
      );
    }
    final v = c.value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(c)),
          AnimatedOpacity(
            opacity: v.isPlaying ? 0 : 1,
            duration: const Duration(milliseconds: 180),
            child: IconButton.filled(
              iconSize: 44,
              style: IconButton.styleFrom(backgroundColor: Colors.black45),
              icon: Icon(v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white),
              onPressed: () => v.isPlaying ? c.pause() : c.play(),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 110,
            child: SafeArea(
              top: false,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Text(formatDuration(v.position),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: VideoProgressIndicator(
                        c,
                        allowScrubbing: true,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        colors: const VideoProgressColors(
                          playedColor: gold,
                          bufferedColor: Colors.white30,
                          backgroundColor: Colors.white12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(formatDuration(v.duration),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- info sheet

Future<void> showInfo(BuildContext context, AssetEntity a) async {
  final title = await a.titleAsync;
  final file = await a.originFile;
  final size = file != null ? await file.length() : null;
  if (!context.mounted) return;
  final rows = <(IconData, String, String)>[
    (Icons.insert_drive_file_outlined, 'الاسم', title),
    (
      Icons.calendar_today_outlined,
      'التاريخ',
      DateFormat.yMMMMEEEEd('ar').add_jm().format(a.createDateTime)
    ),
    (Icons.aspect_ratio_rounded, 'الأبعاد', '${a.width} × ${a.height}'),
    if (size != null) (Icons.sd_storage_outlined, 'الحجم', formatBytes(size)),
    if (a.type == AssetType.video)
      (Icons.timer_outlined, 'المدة', formatDuration(a.videoDuration)),
    if ((a.relativePath ?? '').isNotEmpty)
      (Icons.folder_outlined, 'المكان', a.relativePath!),
  ];
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in rows)
              ListTile(
                leading: Icon(r.$1, color: gold),
                title: Text(r.$2),
                subtitle: Text(r.$3, textDirection: TextDirection.ltr),
              ),
          ],
        ),
      ),
    ),
  );
}
