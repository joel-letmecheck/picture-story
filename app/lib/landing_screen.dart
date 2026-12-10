import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'main.dart';
import 'api.dart';
import 'catalog_screen.dart';

/// Splash: brand wordmark over a dimmed artwork backdrop, single guest CTA.
class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  String? _backdropUrl;

  @override
  void initState() {
    super.initState();
    _loadBackdrop();
  }

  Future<void> _loadBackdrop() async {
    try {
      final page = await Api.paintings();
      if (page.paintings.isNotEmpty && mounted) {
        setState(() => _backdropUrl = page.paintings.first.cardUrl);
      }
    } catch (_) {/* dark fallback is fine */}
  }

  void _enter() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const CatalogScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_backdropUrl != null)
            CachedNetworkImage(
              imageUrl: _backdropUrl!,
              fit: BoxFit.cover,
              color: const Color(0x55000000),
              colorBlendMode: BlendMode.darken,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1.2,
                colors: [Color(0x66000000), Color(0xF2141414)],
                stops: [0.0, 1.0],
              ),
            ),
          ),
          // top bar
          const Positioned(
            top: 0, left: 0, right: 0,
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 32, vertical: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [Wordmark(size: 30), _SignInGhost()],
                ),
              ),
            ),
          ),
          // centered pitch
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Wordmark(size: 84),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Every painting tells a story.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(color: kText, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Pick a painting, choose your language, press play.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(color: kTextDim),
                    ),
                    const SizedBox(height: 40),
                    SizedBox(
                      width: 320,
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: kAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        onPressed: _enter,
                        child: const Text(
                          'Continue as guest',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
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

class _SignInGhost extends StatelessWidget {
  const _SignInGhost();

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign-in arrives in phase 2 — browsing is open to everyone.')),
        );
      },
      child: const Text(
        'Sign in',
        style: TextStyle(color: kText, fontSize: 15, fontWeight: FontWeight.w500),
      ),
    );
  }
}
