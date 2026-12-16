import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';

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
    final placeholder = ColoredBox(
      color: colors.isDark ? colors.bgTertiary : colors.primaryMuted,
      child: Center(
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
      ),
    );

    final source = imageUrl?.trim() ?? '';
    final scheme = Uri.tryParse(source)?.scheme;
    final ImageProvider? image = switch (scheme) {
      'http' || 'https' => NetworkImage(source),
      _ when !kIsWeb && source.isNotEmpty => FileImage(File(source)),
      _ => null,
    };

    return Semantics(
      image: true,
      label: 'Profile picture',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircle ? null : BorderRadius.circular(borderRadius),
          border: border,
        ),
        clipBehavior: Clip.antiAlias,
        child: image == null
            ? placeholder
            : Image(
                image: image,
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, wasSynchronouslyLoaded) =>
                    frame == null && !wasSynchronouslyLoaded
                    ? placeholder
                    : child,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
