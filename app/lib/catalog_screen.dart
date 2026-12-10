import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'main.dart';
import 'api.dart';
import 'painting_screen.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _Rail {
  final String title;
  final List<PaintingCardData> items;
  final GlobalKey key = GlobalKey();
  _Rail(this.title, this.items);
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _scroll = ScrollController();
  final Map<String, GlobalKey> _railKeys = {};
  List<Category> _categories = [];
  List<_Rail> _rails = [];
  PaintingCardData? _hero;
  String _heroDescription = '';
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final categories = await Api.categories();
      final all = await Api.paintings();
      final rails = <_Rail>[
        _Rail('All stories', all.paintings),
      ];
      _railKeys.clear();
      // One rail per category that actually contains paintings.
      final byCategory = await Future.wait(
        categories.map((c) => Api.paintings(category: c.id)),
      );
      for (var i = 0; i < categories.length; i++) {
        final items = byCategory[i].paintings;
        if (items.isNotEmpty) {
          final rail = _Rail(categories[i].label('en'), items);
          rails.add(rail);
          _railKeys[categories[i].id] = rail.key;
        }
      }

      PaintingCardData? hero;
      String heroDesc = '';
      if (all.paintings.isNotEmpty) {
        hero = all.paintings.first;
        try {
          final detail = await Api.painting(hero.id);
          heroDesc = detail.text(detail.description, detail.defaultLang);
        } catch (_) {/* hero still works without description */}
      }

      setState(() {
        _categories = categories;
        _rails = rails;
        _hero = hero;
        _heroDescription = heroDesc;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _open(PaintingCardData p) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PaintingScreen(paintingId: p.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 720;
    return Scaffold(
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverAppBar(
            pinned: true,
            titleSpacing: 32,
            title: const Wordmark(size: 26),
            actions: [
              if (wide)
                for (final c in _categories)
                  _NavItem(
                    label: c.label('en'),
                    onTap: () => _scrollToRail(c.id),
                  ),
              const SizedBox(width: 24),
            ],
          ),
          if (_loading)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            SliverFillRemaining(child: _errorView())
          else if (_hero == null)
            const SliverFillRemaining(
              child: Center(
                child: Text('No paintings yet.',
                    style: TextStyle(color: kTextDim, fontSize: 16)),
              ),
            )
          else ...[
            SliverToBoxAdapter(child: _buildHero()),
            for (var i = 0; i < _rails.length; i++)
              SliverToBoxAdapter(
                child: _buildRail(_rails[i], key: i > 0 ? _rails[i].key : null),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 48)),
          ],
        ],
      ),
    );
  }

  Widget _errorView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Could not load the catalog.', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('$_error', style: const TextStyle(color: kTextDim)),
          const SizedBox(height: 16),
          FilledButton(onPressed: _load, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildHero() {
    final p = _hero!;
    final width = MediaQuery.of(context).size.width;
    final height = MediaQuery.of(context).size.height * 0.56;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CachedNetworkImage(
            imageUrl: p.cardUrl,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            errorWidget: (_, __, ___) => Container(color: kCanvasRaised),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x22141414), Color(0x00141414), kCanvas],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),
          Positioned(
            left: 32,
            right: 32,
            bottom: 36,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title['en'] ?? p.title.values.firstOrNull ?? p.id,
                    style: TextStyle(
                      fontSize: width < 420 ? 30 : 44,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.05,
                      shadows: [Shadow(blurRadius: 12, color: Colors.black54)],
                    ),
                  ),
                  if (_heroDescription.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      _heroDescription,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        color: kText,
                        height: 1.4,
                        shadows: [Shadow(blurRadius: 8, color: Colors.black87)],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      _heroButton(
                        icon: Icons.play_arrow,
                        label: 'Play story',
                        filled: true,
                        onTap: () => _open(p),
                      ),
                      const SizedBox(width: 12),
                      _heroButton(
                        icon: Icons.info_outline,
                        label: 'More info',
                        filled: false,
                        onTap: () => _open(p),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroButton({
    required IconData icon,
    required String label,
    required bool filled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: filled ? Colors.white : const Color(0xAA333333),
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
          child: Row(
            children: [
              Icon(icon, color: filled ? Colors.black : Colors.white, size: 24),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: filled ? Colors.black : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scrollToRail(String categoryId) {
    final key = _railKeys[categoryId];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: 0.08,
      );
    }
  }

  Widget _buildRail(_Rail rail, {Key? key}) {
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 32, bottom: 10),
            child: Text(
              rail.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: kText,
              ),
            ),
          ),
          SizedBox(
            height: 170,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 32),
              itemCount: rail.items.length,
              itemBuilder: (_, i) => _Tile(
                painting: rail.items[i],
                onTap: () => _open(rail.items[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _NavItem({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(color: kTextDim, fontSize: 14),
          ),
        ),
      ),
    );
  }
}

/// Netflix tile: landscape thumbnail, enlarges on hover with title scrim.
class _Tile extends StatefulWidget {
  final PaintingCardData painting;
  final VoidCallback onTap;
  const _Tile({required this.painting, required this.onTap});

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.painting;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _hovered ? 1.12 : 1.0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 300,
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              boxShadow: _hovered
                  ? const [
                      BoxShadow(
                        color: Colors.black87,
                        blurRadius: 24,
                        offset: Offset(0, 12),
                      ),
                    ]
                  : null,
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: p.cardUrl,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => Container(
                    color: kCanvasRaised,
                    child: const Icon(Icons.image_not_supported,
                        color: kTextDim),
                  ),
                ),
                if (_hovered)
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0xCC000000)],
                        stops: [0.5, 1.0],
                      ),
                    ),
                  ),
                if (_hovered)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.title['en'] ??
                                p.title.values.firstOrNull ??
                                p.id,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const Icon(Icons.play_circle_outline,
                            color: Colors.white, size: 22),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
