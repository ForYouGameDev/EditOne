import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/picked_media.dart';
import 'app_theme.dart';

/// Gallery picker with separate Videos and Photos sections. Pops with a
/// `List<PickedMedia>` (in the order they were tapped), or null when cancelled.
class MediaPickerScreen extends StatefulWidget {
  const MediaPickerScreen({super.key});

  @override
  State<MediaPickerScreen> createState() => _MediaPickerScreenState();
}

class _MediaPickerScreenState extends State<MediaPickerScreen> {
  bool _checking = true;
  bool _hasAccess = false;
  bool _busy = false;
  final List<AssetEntity> _selected = [];

  @override
  void initState() {
    super.initState();
    _requestAccess();
  }

  Future<void> _requestAccess() async {
    bool ok;
    try {
      final state = await PhotoManager.requestPermissionExtend();
      ok = state == PermissionState.authorized || state == PermissionState.limited;
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _hasAccess = ok;
    });
  }

  void _toggle(AssetEntity asset) {
    setState(() {
      final i = _selected.indexWhere((a) => a.id == asset.id);
      if (i >= 0) {
        _selected.removeAt(i);
      } else {
        _selected.add(asset);
      }
    });
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    final result = <PickedMedia>[];
    for (final asset in _selected) {
      File? file;
      try {
        file = await asset.file ?? await asset.originFile;
      } catch (_) {
        file = null;
      }
      if (file != null) {
        result.add(PickedMedia(path: file.path, isPhoto: asset.type == AssetType.image));
      }
    }
    if (!mounted) return;
    if (result.isEmpty) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the selected files')),
      );
      return;
    }
    Navigator.of(context).pop(result);
  }

  Future<void> _systemPick({required bool photos}) async {
    final picker = ImagePicker();
    final List<XFile> files;
    if (photos) {
      files = await picker.pickMultiImage();
    } else {
      const videoExts = ['.mp4', '.mov', '.mkv', '.webm', '.avi', '.3gp', '.m4v'];
      final all = await picker.pickMultipleMedia();
      files = [
        for (final f in all)
          if (videoExts.any(f.path.toLowerCase().endsWith)) f,
      ];
    }
    if (files.isEmpty || !mounted) return;
    Navigator.of(context).pop([
      for (final f in files) PickedMedia(path: f.path, isPhoto: photos),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.background,
          title: const Text('Add media'),
          bottom: const TabBar(
            indicatorColor: AppColors.accent,
            tabs: [Tab(text: 'Videos'), Tab(text: 'Photos')],
          ),
        ),
        body: _body(),
        bottomNavigationBar: _hasAccess ? _bottomBar() : null,
      ),
    );
  }

  Widget _body() {
    if (_checking) return const Center(child: CircularProgressIndicator());
    if (!_hasAccess) return _noAccess();
    return TabBarView(
      children: [
        _AssetGrid(type: RequestType.video, selected: _selected, onToggle: _toggle),
        _AssetGrid(type: RequestType.image, selected: _selected, onToggle: _toggle),
      ],
    );
  }

  Widget _noAccess() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Allow access to your photos and videos to pick them here.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            // ignore: prefer_const_constructors — onPressed tear-off is not a const value
            FilledButton(
              onPressed: PhotoManager.openSetting,
              child: const Text('Open settings'),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _requestAccess, child: const Text('Try again')),
            const Divider(height: 32),
            const Text('Or use the phone\'s own picker:', style: TextStyle(color: AppColors.textDim)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _systemPick(photos: false),
                  child: const Text('Pick videos'),
                ),
                OutlinedButton(
                  onPressed: () => _systemPick(photos: true),
                  child: const Text('Pick photos'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return SafeArea(
      child: Container(
        color: AppColors.panel,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _selected.isEmpty ? 'Select videos and photos' : '${_selected.length} selected',
                style: const TextStyle(color: AppColors.textDim),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.black,
              ),
              onPressed: _selected.isEmpty || _busy ? null : _confirm,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

/// One section (videos or photos) as a lazily loaded grid.
class _AssetGrid extends StatefulWidget {
  const _AssetGrid({required this.type, required this.selected, required this.onToggle});

  final RequestType type;
  final List<AssetEntity> selected;
  final void Function(AssetEntity asset) onToggle;

  @override
  State<_AssetGrid> createState() => _AssetGridState();
}

class _AssetGridState extends State<_AssetGrid> with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 90;

  final ScrollController _scroll = ScrollController();
  final List<AssetEntity> _assets = [];
  AssetPathEntity? _path;
  int _page = 0;
  bool _loading = false;
  bool _done = false;
  bool _failed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
    _init();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final paths = await PhotoManager.getAssetPathList(type: widget.type, onlyAll: true);
      if (paths.isEmpty) {
        if (mounted) setState(() => _done = true);
        return;
      }
      _path = paths.first;
      await _loadMore();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _loadMore() async {
    final path = _path;
    if (path == null || _loading || _done) return;
    _loading = true;
    try {
      final batch = await path.getAssetListPaged(page: _page, size: _pageSize);
      if (!mounted) return;
      setState(() {
        _assets.addAll(batch);
        _page++;
        if (batch.length < _pageSize) _done = true;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_failed) return const Center(child: Text('Could not load your gallery'));
    if (_assets.isEmpty) {
      return Center(
        child: _done
            ? Text(
                widget.type == RequestType.video ? 'No videos found' : 'No photos found',
                style: const TextStyle(color: AppColors.textDim),
              )
            : const CircularProgressIndicator(),
      );
    }
    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemCount: _assets.length,
      itemBuilder: (context, i) {
        final asset = _assets[i];
        final order = widget.selected.indexWhere((a) => a.id == asset.id);
        return _AssetCell(
          key: ValueKey(asset.id),
          asset: asset,
          order: order < 0 ? null : order + 1,
          onTap: () => widget.onToggle(asset),
        );
      },
    );
  }
}

class _AssetCell extends StatefulWidget {
  const _AssetCell({super.key, required this.asset, required this.order, required this.onTap});

  final AssetEntity asset;

  /// 1-based position in the selection, or null when not selected.
  final int? order;
  final VoidCallback onTap;

  @override
  State<_AssetCell> createState() => _AssetCellState();
}

class _AssetCellState extends State<_AssetCell> {
  late final Future<Uint8List?> _thumb =
      widget.asset.thumbnailDataWithSize(const ThumbnailSize.square(240));

  @override
  Widget build(BuildContext context) {
    final asset = widget.asset;
    final selected = widget.order != null;
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: AppColors.panelHigh,
            child: FutureBuilder<Uint8List?>(
              future: _thumb,
              builder: (context, snap) {
                final bytes = snap.data;
                if (bytes == null) return const SizedBox.shrink();
                return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
              },
            ),
          ),
          if (selected) ColoredBox(color: AppColors.accent.withValues(alpha: 0.25)),
          if (asset.type == AssetType.video)
            Positioned(
              left: 4,
              bottom: 3,
              child: Text(
                _format(asset.duration),
                style: const TextStyle(
                  fontSize: 11,
                  shadows: [Shadow(blurRadius: 3, color: Colors.black)],
                ),
              ),
            ),
          Positioned(
            right: 5,
            top: 5,
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? AppColors.accent : Colors.black38,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: selected
                  ? Text(
                      '${widget.order}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  static String _format(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
