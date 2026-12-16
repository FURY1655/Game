import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

import 'actions.dart';
import 'main.dart' show gold;

class MediaThumb extends StatelessWidget {
  const MediaThumb({
    super.key,
    required this.asset,
    required this.onTap,
    this.onLongPress,
    this.fav = false,
    this.selecting = false,
    this.selected = false,
  });

  final AssetEntity asset;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool fav, selecting, selected;

  @override
  Widget build(BuildContext context) {
    final isVideo = asset.type == AssetType.video;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedPadding(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.all(selected ? 8 : 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(selected ? 10 : 0),
              child: Hero(
                tag: 'a-${asset.id}',
                child: Image(
                  image: AssetEntityImageProvider(
                    asset,
                    isOriginal: false,
                    thumbnailSize: const ThumbnailSize.square(300),
                  ),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => Container(
                    color: Colors.black12,
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                  frameBuilder: (context, child, frame, sync) => sync
                      ? child
                      : AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: const Duration(milliseconds: 220),
                          child: child,
                        ),
                ),
              ),
            ),
          ),
          if (isVideo || fav)
            Positioned(
              left: 4,
              right: 4,
              bottom: 4,
              child: Row(
                children: [
                  if (isVideo) ...[
                    const Icon(Icons.play_circle_fill_rounded,
                        size: 16, color: Colors.white, shadows: _shadow),
                    const SizedBox(width: 3),
                    Text(
                      formatDuration(asset.videoDuration),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        shadows: _shadow,
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (fav)
                    const Icon(Icons.favorite_rounded,
                        size: 15, color: Colors.white, shadows: _shadow),
                ],
              ),
            ),
          if (selecting)
            Positioned(
              top: 6,
              right: 6,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? gold : Colors.black26,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: selected
                    ? const Icon(Icons.check, size: 14, color: Colors.black)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

const _shadow = [Shadow(blurRadius: 4, color: Colors.black54)];
