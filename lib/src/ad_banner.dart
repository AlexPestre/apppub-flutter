import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core.dart';
import 'types.dart';

/// Signature des callbacks de [AdBanner].
typedef AdBannerCallback = void Function(BannerFill banner);

/// `AdBanner` — affichage d'une bannière AppPub.
///
/// Cycle de vie : chargement → affichage → impression à la visibilité → clic →
/// télémétrie en tâche de fond → rafraîchissement.
///
/// Le clic ouvre `clickUrl`, déjà calculée par le serveur avec le code de
/// parrainage dedans. Aucun aller-retour réseau ne s'intercale entre le doigt de
/// l'utilisateur et l'ouverture du lien.
///
/// ```dart
/// const AdBanner(placement: 'home_bottom')
/// ```
class AdBanner extends StatefulWidget {
  const AdBanner({
    super.key,
    required this.placement,
    this.format,
    this.fallback,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.impressionDelay = const Duration(seconds: 1),
    this.autoRefresh = true,
    this.onLoad,
    this.onNoFill,
    this.onError,
    this.onClick,
    this.sdk,
  });

  /// Clé de l'emplacement, ex. "home_bottom".
  final String placement;

  /// Force un format, sinon celui configuré sur l'emplacement.
  final String? format;

  /// Affiché quand aucune campagne n'est disponible. Défaut : rien (aucun espace réservé).
  final Widget? fallback;

  /// Taille d'affichage. Par défaut, celle renvoyée par le serveur (ex. 320 × 50).
  final double? width;
  final double? height;

  /// Ajustement de l'image dans le cadre.
  final BoxFit fit;

  /// Durée de visibilité requise avant de compter l'impression.
  final Duration impressionDelay;

  /// Rafraîchit la bannière au rythme indiqué par le serveur.
  final bool autoRefresh;

  final AdBannerCallback? onLoad;
  final void Function(String? reason)? onNoFill;
  final void Function(Object error)? onError;
  final AdBannerCallback? onClick;

  /// Instance du SDK à utiliser. Par défaut, l'instance partagée `AppPub.instance`.
  final AppPubCore? sdk;

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> with WidgetsBindingObserver {
  BannerFill? _banner;
  Timer? _impressionTimer;
  Timer? _refreshTimer;
  bool _foreground = true;
  int _generation = 0;

  AppPubCore get _sdk => widget.sdk ?? sharedAppPubCore;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant AdBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placement != widget.placement || oldWidget.format != widget.format || oldWidget.sdk != widget.sdk) {
      _cancelTimers();
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelTimers();
    super.dispose();
  }

  void _cancelTimers() {
    _impressionTimer?.cancel();
    _impressionTimer = null;
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  // --- chargement ----------------------------------------------------------

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final response = await _sdk.fetchBanner(placement: widget.placement, format: widget.format);
      if (!mounted || generation != _generation) return;

      switch (response) {
        case final BannerFill fill:
          setState(() => _banner = fill);
          widget.onLoad?.call(fill);
          _armImpression();
          _scheduleRefresh(fill.refreshSeconds);
        case BannerNoFill(:final reason):
          setState(() => _banner = null);
          widget.onNoFill?.call(reason);
          // Pas de campagne : on retente moins souvent que le rythme nominal.
          _scheduleRefresh(120);
      }
    } catch (err) {
      if (!mounted || generation != _generation) return;
      setState(() => _banner = null);
      widget.onError?.call(err);
      _scheduleRefresh(60);
    }
  }

  void _scheduleRefresh(int seconds) {
    if (!widget.autoRefresh) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(Duration(seconds: math.max(10, seconds)), () {
      if (mounted) unawaited(_load());
    });
  }

  // --- impression ----------------------------------------------------------
  //
  // Une impression n'est comptée que si la bannière est affichée, que l'app est
  // au premier plan, que son écran est celui du dessus, et que ces conditions
  // tiennent `impressionDelay`. Sans ça, on compterait des affichages que
  // personne n'a vus — écran éteint, app en arrière-plan, écran recouvert.

  void _armImpression() {
    _impressionTimer?.cancel();
    final banner = _banner;
    if (banner == null || !_foreground) return;
    _impressionTimer = Timer(widget.impressionDelay, () {
      if (!mounted || !_foreground || _banner?.token != banner.token) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      unawaited(_sdk.trackImpression(banner.token));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _armImpression();
      return;
    }
    _impressionTimer?.cancel();
    if (state != AppLifecycleState.inactive) {
      // L'app passe en arrière-plan : les impressions vues partent maintenant,
      // sans attendre la prochaine bannière qui ne viendra peut-être pas.
      unawaited(_sdk.flushImpressions());
    }
  }

  // --- clic ----------------------------------------------------------------

  Future<void> _handleTap() async {
    final banner = _banner;
    if (banner == null) return;

    widget.onClick?.call(banner);

    // L'ouverture d'abord, la télémétrie ensuite : l'utilisateur n'attend jamais.
    try {
      final opened = await launchUrl(Uri.parse(banner.clickUrl), mode: LaunchMode.externalApplication);
      if (!opened) widget.onError?.call(StateError('Impossible d’ouvrir ${banner.clickUrl}'));
    } catch (err) {
      widget.onError?.call(err);
    }

    unawaited(_sdk.trackClick(banner.token));
  }

  // --- rendu ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    if (banner == null) return widget.fallback ?? const SizedBox.shrink();

    final width = widget.width ?? (banner.width ?? banner.image.width ?? 320).toDouble();
    final height = widget.height ?? (banner.height ?? banner.image.height ?? 50).toDouble();
    final imageUrl = banner.image.url;

    return Semantics(
      button: true,
      label: banner.altText ?? banner.headline ?? 'Publicité',
      hint: banner.ctaLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: SizedBox(
          width: width,
          height: height,
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (imageUrl != null)
                  Image.network(
                    imageUrl,
                    fit: widget.fit,
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stack) => _TextBanner(banner: banner),
                  )
                else
                  _TextBanner(banner: banner),
                // Mention légale : une publicité doit être identifiable comme telle.
                const Positioned(top: 2, left: 2, child: IgnorePointer(child: _AdBadge())),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TextBanner extends StatelessWidget {
  const _TextBanner({required this.banner});

  final BannerFill banner;

  @override
  Widget build(BuildContext context) {
    final headline = banner.headline;
    final body = banner.body;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (headline != null)
            Text(headline, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          if (body != null)
            Opacity(
              opacity: 0.8,
              child: Text(body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _AdBadge extends StatelessWidget {
  const _AdBadge();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0x73000000), // noir à 45 %
        borderRadius: BorderRadius.all(Radius.circular(2)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        child: Text('Pub', style: TextStyle(fontSize: 9, height: 11 / 9, color: Color(0xFFFFFFFF))),
      ),
    );
  }
}
