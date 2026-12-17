import '../../widgets/report_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/track.dart';
import '../../models/track_source.dart';
import '../../models/track_visuals.dart';
import '../../providers/player_provider.dart';
import '../../providers/import_provider.dart';
import '../../providers/favourites_provider.dart';
import '../../providers/notice_provider.dart';
import '../../providers/sources_provider.dart';
import '../../services/external_track_service.dart';
import '../../services/track_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/tappable.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/track_actions.dart' show kBandcampTeal, kAudiomackOrange, kMixcloudBlue;
import '../../widgets/track_cover.dart';
import '../../widgets/notice_banner.dart';
import '../../widgets/mini_player.dart';
import '../profile/profile_screen.dart';
import '../profile/artist_tracks_screen.dart';

/// Page détaillée d'une track (single zik). On y arrive en cliquant le titre.
class TrackPage extends ConsumerStatefulWidget {
  final Track track;
  const TrackPage({super.key, required this.track});

  static Future<void> open(BuildContext context, Track track) {
    return Navigator.of(context).push(MaterialPageRoute(builder: (_) => TrackPage(track: track)));
  }

  @override
  ConsumerState<TrackPage> createState() => _TrackPageState();
}

class _TrackPageState extends ConsumerState<TrackPage> {
  late bool _liked = widget.track.isFavoris;
  late int _likes = widget.track.likesCount;

  Track get track => widget.track;

  Future<void> _toggleLike() async {
    setState(() {
      _liked = !_liked;
      _likes += _liked ? 1 : -1;
    });

    late final ({bool ok, bool isLiked, int likes}) res;
    if (track.needsStream) {
      final key = track.externalLikeKey;
      if (key == null) {
        setState(() { _liked = !_liked; _likes += _liked ? 1 : -1; });
        return;
      }
      res = await ExternalTrackService.toggleLike(
        platform: key.platform,
        externalId: key.externalId,
        title: track.title,
        artist: track.artist,
        thumbnailUrl: track.coverUrl.isNotEmpty ? track.coverUrl : null,
      );
    } else {
      if (track.apiId == null) {
        setState(() { _liked = !_liked; _likes += _liked ? 1 : -1; });
        return;
      }
      res = await TrackService.toggleLike(track.apiId!);
    }

    if (!mounted) return;
    if (!res.ok) {
      setState(() { _liked = !_liked; _likes += _liked ? 1 : -1; });
      return;
    }
    setState(() { _liked = res.isLiked; _likes = res.likes; });
    if (!track.needsStream) ref.invalidate(favouritesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final colors = track.gradientColors;
    final accent = colors.first;
    final accentLight = _lighten(accent, 0.18);
    final hasTrack = ref.watch(playerProvider.select((s) => s.currentTrack != null));

    return Scaffold(
      backgroundColor: kBg,
      // Bannières (import + confirmations) visibles même sur cette page poussée
      bottomNavigationBar: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [const BottomBanners(), if (hasTrack) const MiniPlayer()],
        ),
      ),
      body: Stack(
        children: [
          // Fond dégradé + glow dérivés de la track
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_darken(accent, 0.30), kBg],
                  stops: const [0.0, 0.6],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.8),
                  radius: 1.0,
                  colors: [accent.withValues(alpha: 0.35), Colors.transparent],
                  stops: const [0.0, 0.6],
                ),
              ),
            ),
          ),
          // Halos de couleur qui dérivent lentement (ambiance façon Spotify)
          Positioned.fill(child: AmbientBackground(colors: colors, opacity: 0.28)),

          SafeArea(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  // Barre retour
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 28),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Grande cover
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 40, spreadRadius: 2)],
                    ),
                    child: TrackCover(track: track, size: 230, radius: 20),
                  ),
                  const SizedBox(height: 26),

                  // Titre (dégradé)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: ShaderMask(
                      shaderCallback: (b) => LinearGradient(colors: [accentLight, Colors.white, accentLight]).createShader(b),
                      child: Text(
                        track.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.1),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Artiste cliquable
                  Tappable(
                    onTap: track.artist.isEmpty
                        ? null
                        : track.artistUrl.isNotEmpty
                            ? () => ArtistTracksScreen.open(context, artistUrl: track.artistUrl, artistName: track.artist)
                            : track.isExternal
                                ? null
                                : () => ProfileScreen.open(context, track.artist),
                    child: Text(track.artist,
                        style: TextStyle(color: accentLight, fontSize: 15, fontWeight: FontWeight.w600)),
                  ),

                  const SizedBox(height: 14),

                  // Badges plateformes
                  _PlatformBadges(track: track),

                  const SizedBox(height: 18),
                  // Stats : durée / écoutes / likes
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _StatPill(icon: Icons.schedule, label: track.durationFormatted),
                      if (track.listen > 0) _StatPill(icon: Icons.play_arrow, label: formatCount(track.listen)),
                      _StatPill(icon: Icons.favorite, label: formatCount(_likes)),
                    ],
                  ),

                  const SizedBox(height: 28),
                  // Bouton Écouter
                  Tappable(
                    onTap: () => ref.read(playerProvider.notifier).playTrack(track, queue: [track]),
                    child: Container(
                      width: 200, height: 54,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [accentLight, accent]),
                        borderRadius: BorderRadius.circular(40),
                        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 20, spreadRadius: 1)],
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.play_arrow, color: Colors.white, size: 26),
                          SizedBox(width: 8),
                          Text('Écouter', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),
                  // Actions secondaires
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Like indisponible pour un externe non importé (pas sur Mkzik)
                      if (!track.isExternal)
                        _ActionCircle(
                          icon: _liked ? Icons.favorite : Icons.favorite_border,
                          color: _liked ? accent : Colors.white,
                          label: 'J\'aime',
                          onTap: _toggleLike,
                        ),
                      _ActionCircle(
                        icon: Icons.playlist_add,
                        label: 'File',
                        onTap: () {
                          ref.read(playerProvider.notifier).addToList(track);
                          ref.read(noticeProvider.notifier).show('Ajouté à la file', icon: NoticeIcon.queue);
                        },
                      ),
                      // Partage indisponible pour un externe non importé
                      if (!track.isExternal)
                        _ActionCircle(
                          icon: Icons.ios_share,
                          label: 'Partager',
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: track.pageUrl.isNotEmpty ? track.pageUrl : track.title));
                            ref.read(noticeProvider.notifier).show('Lien copié', icon: NoticeIcon.share);
                          },
                        ),
                      if (track.isExternal)
                        _ActionCircle(
                          icon: Icons.cloud_upload,
                          label: 'Importer',
                          color: accent,
                          onTap: () => ref.read(importProvider.notifier).startAndWait(track),
                        ),
                      if (canReportTrack(track))
                        _ActionCircle(
                          icon: Icons.flag_outlined,
                          label: 'Signaler',
                          onTap: () => showReportSheet(context, track),
                        ),
                    ],
                  ),

                  // Section "Sources" (Mini-Pex) désactivée : la classification
                  // backend n'est pas fiable pour le moment. À réactiver quand
                  // la feature sera refaite :
                  // if (track.pexSubtype != null && track.apiId != null)
                  //   _SourcesSection(trackId: track.apiId!),

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Section "Sources" d'un dérivé (originaux qui le composent) ────────────────
// Désactivée tant que la classification Mini-Pex backend n'est pas fiable
// (cf. commentaire dans build) — gardée pour réactivation.
// ignore: unused_element
class _SourcesSection extends ConsumerWidget {
  final int trackId;
  const _SourcesSection({required this.trackId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(trackSourcesProvider(trackId));
    final sources = async.valueOrNull ?? const <TrackSource>[];
    // Rien à afficher : chargement, erreur, ou original (aucune source).
    if (sources.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 34),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    const Icon(Icons.account_tree_outlined, color: kTextSecondary, size: 18),
                    const SizedBox(width: 8),
                    Text('Sources (${sources.length})',
                        style: const TextStyle(
                            color: kTextPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              ...sources.map((s) => _SourceRow(source: s)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceRow extends StatelessWidget {
  final TrackSource source;
  const _SourceRow({required this.source});

  @override
  Widget build(BuildContext context) {
    final t = source.track;
    return InkWell(
      onTap: () => TrackPage.open(context, t),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            TrackCover(track: t, size: 48, radius: 8),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: kTextPrimary, fontSize: 14.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(t.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: kTextSecondary, fontSize: 12.5)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Part de reprise + flèche
            Text(source.coverageLabel,
                style: TextStyle(color: kAccentLight, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, color: kTextSecondary, size: 20),
          ],
        ),
      ),
    );
  }
}

// Badges YouTube / SoundCloud
class _PlatformBadges extends StatelessWidget {
  final Track track;
  const _PlatformBadges({required this.track});

  @override
  Widget build(BuildContext context) {
    final tags = <Widget>[];
    final p = track.platforms.map((e) => e.toLowerCase()).join(' ');
    final s = track.source.toLowerCase();
    final isYt = p.contains('youtube') || s == 'ytm';
    final isSc = p.contains('soundcloud') || s == 'sc';
    final isBandcamp = p.contains('bandcamp') || s == 'bandcamp';
    final isAudiomack = p.contains('audiomack') || s == 'audiomack';
    final isMixcloud = p.contains('mixcloud') || s == 'mixcloud';

    if (isYt) tags.add(_badge('YouTube', const Color(0xFFFF0000), Icons.smart_display));
    if (isSc) tags.add(_badge('SoundCloud', const Color(0xFFFF7700), Icons.cloud));
    if (isBandcamp) tags.add(_badge('Bandcamp', kBandcampTeal, Icons.album));
    if (isAudiomack) tags.add(_badge('Audiomack', kAudiomackOrange, Icons.graphic_eq_rounded));
    if (isMixcloud) tags.add(_badge('Mixcloud', kMixcloudBlue, Icons.radio_rounded));
    if (tags.isEmpty) return const SizedBox.shrink();

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: tags,
    );
  }

  Widget _badge(String label, Color color, IconData icon) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _StatPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 15),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ActionCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionCircle({required this.icon, required this.label, required this.onTap, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Tappable(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52, height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: kTextSecondary, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

Color _lighten(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}

Color _darken(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
}
