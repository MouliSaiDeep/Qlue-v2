import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';

enum AvatarPreset {
  forest('Forest ceramic', 'Felix', Offset(271, 255)),
  cobalt('Cobalt glass', 'Aneka', Offset(766, 255)),
  bronze('Brushed bronze', 'Charlie', Offset(1260, 255)),
  clay('Terracotta clay', 'George', Offset(268, 758)),
  plum('Plum stone', 'Sophie', Offset(765, 758)),
  jade('Jade ceramic', 'Oliver', Offset(1260, 758));

  const AvatarPreset(this.label, this._legacySeed, this._center);

  final String label;
  final String _legacySeed;
  final Offset _center;

  static const _scheme = 'qlue-avatar';
  static const _sheet = AssetImage('assets/images/profile_avatars.png');

  String get profileValue => '$_scheme:$name';

  static AvatarPreset? fromProfileValue(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null) return null;
    if (uri.scheme == _scheme) {
      return values.where((preset) => preset.profileValue == value).firstOrNull;
    }
    if (uri.host == 'api.dicebear.com' && uri.path == '/7.x/avataaars/png') {
      final seed = uri.queryParameters['seed'];
      return values.where((preset) => preset._legacySeed == seed).firstOrNull;
    }
    return null;
  }

  Widget buildImage() => LayoutBuilder(
    builder: (_, constraints) {
      // Crop just inside each original circle. All six crops share one decoded
      // image, and the Avatar clip supplies the final circular edge.
      const crop = 444.0;
      final scale = constraints.maxWidth / crop;
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: (crop / 2 - _center.dx) * scale,
            top: (crop / 2 - _center.dy) * scale,
            width: 1536 * scale,
            height: 1024 * scale,
            child: const Image(
              image: _sheet,
              fit: BoxFit.fill,
              excludeFromSemantics: true,
            ),
          ),
        ],
      );
    },
  );
}

class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    this.imageUrl,
    this.name,
    this.size = 80,
    this.borderRadius = 20,
    this.isCircle = false,
    this.border,
  });

  final String? imageUrl;
  final String? name;
  final double size;
  final double borderRadius;
  final bool isCircle;
  final Border? border;

  static final _nameWord = RegExp(r'^\p{L}', unicode: true);
  static final _whitespace = RegExp(r'\s+');

  String get _initials {
    final words = (name ?? '').split(_whitespace).where(_nameWord.hasMatch);
    if (words.isEmpty) return '';
    return [words.first, if (words.length > 1) words.last]
        .map((word) => word.characters.first.toUpperCase().characters.first)
        .join();
  }

  @override
  Widget build(BuildContext context) {
    final colors =
        context
            .dependOnInheritedWidgetOfExactType<AppThemeColorsProvider>()
            ?.colors ??
        (Theme.of(context).brightness == Brightness.dark
            ? AppThemeColors.dark
            : AppThemeColors.light);
    final foreground = colors.isDark ? colors.text : colors.primaryDark;
    final initials = _initials;
    final placeholder = Center(
      child: initials.isEmpty
          ? Icon(
              Icons.person_outline_rounded,
              size: size * 0.52,
              color: foreground,
            )
          : Text(
              initials,
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: foreground,
                fontSize: size * 0.34,
                fontWeight: FontWeight.w700,
              ),
            ),
    );

    final source = imageUrl?.trim() ?? '';
    final preset = AvatarPreset.fromProfileValue(source);
    final scheme = Uri.tryParse(source)?.scheme;
    final ImageProvider? image = switch (scheme) {
      'http' || 'https' when preset == null => NetworkImage(source),
      'http' || 'https' || AvatarPreset._scheme => null,
      _ when !kIsWeb && source.isNotEmpty => FileImage(File(source)),
      _ => null,
    };
    final circular = isCircle || preset != null;
    final shape = BoxDecoration(
      shape: circular ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circular ? null : BorderRadius.circular(borderRadius),
    );

    return Semantics(
      image: true,
      label: 'Profile picture',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: shape,
        foregroundDecoration: border == null
            ? null
            : shape.copyWith(border: border),
        clipBehavior: Clip.antiAlias,
        child: ColoredBox(
          color: colors.isDark
              ? colors.bgTertiary
              : Color.alphaBlend(colors.primaryMuted, colors.bg),
          child:
              preset?.buildImage() ??
              (image == null
                  ? placeholder
                  : Image(
                      image: image,
                      fit: BoxFit.cover,
                      frameBuilder: (_, child, frame, wasSynchronouslyLoaded) =>
                          frame == null && !wasSynchronouslyLoaded
                          ? placeholder
                          : child,
                      errorBuilder: (_, _, _) => placeholder,
                    )),
        ),
      ),
    );
  }
}
