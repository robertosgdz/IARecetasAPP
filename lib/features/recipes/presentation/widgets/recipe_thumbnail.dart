import 'dart:io';
import 'package:flutter/material.dart';

// "té" y "pan" se buscan como palabras completas: dentro de otras palabras
// darían falsos positivos ("tomate", "lentejas", "panceta"...).
// "te" sin tilde solo cuenta si le sigue algo propio de la infusión.
final _teaRegex = RegExp(
  r'(?<!\p{L})(?:tés?(?!\p{L})|te\s+(?:verde|negro|rojo|blanco|helado|matcha|chai)(?!\p{L}))',
  unicode: true,
);
final _breadRegex = RegExp(r'(?<!\p{L})(?:pan|panes|panecillos?)(?!\p{L})', unicode: true);

String detectFoodEmoji(String? title) {
  if (title == null || title.trim().isEmpty) return '🍽️';
  final lower = title.toLowerCase();

  // 1. Platos y preparaciones específicas
  if (lower.contains('pizza')) return '🍕';
  if (lower.contains('hamburguesa') || lower.contains('burger')) return '🍔';
  if (lower.contains('taco') ||
      lower.contains('burrito') ||
      lower.contains('fajita') ||
      lower.contains('quesadilla') ||
      lower.contains('nacho')) {
    return '🌮';
  }
  if (lower.contains('sandwich') ||
      lower.contains('sándwich') ||
      lower.contains('tostada') ||
      lower.contains('tosta') ||
      lower.contains('bocadillo')) {
    return '🥪';
  }
  if (lower.contains('arroz') || lower.contains('paella') || lower.contains('risotto')) return '🥘';
  if (lower.contains('pasta') ||
      lower.contains('espagueti') ||
      lower.contains('spaghetti') ||
      lower.contains('macarron') ||
      lower.contains('macarrón') ||
      lower.contains('fettuc') ||
      lower.contains('fetuc') ||
      lower.contains('tagliatel') ||
      lower.contains('tallarin') ||
      lower.contains('tallarín') ||
      lower.contains('linguin') ||
      lower.contains('ravioli') ||
      lower.contains('canelon') ||
      lower.contains('canelón') ||
      lower.contains('noodle') ||
      lower.contains('ñoqui') ||
      lower.contains('gnocchi') ||
      lower.contains('carbonara') ||
      lower.contains('lasaña') ||
      lower.contains('lasagna') ||
      lower.contains('boloñesa')) {
    return '🍝';
  }
  if (lower.contains('ensalada') ||
      lower.contains('vegetal') ||
      (lower.contains('verde') && !lower.contains('curry'))) {
    return '🥗';
  }
  if (lower.contains('sopa') || lower.contains('caldo') || lower.contains('crema') || lower.contains('ramen')) return '🥣';
  if (lower.contains('huevo') ||
      lower.contains('tortilla') ||
      lower.contains('revuelto') ||
      lower.contains('desayuno') ||
      lower.contains('omelette')) {
    return '🍳';
  }
  if (lower.contains('postre') ||
      lower.contains('tarta') ||
      lower.contains('pastel') ||
      lower.contains('bizcocho') ||
      lower.contains('galleta') ||
      lower.contains('brownie') ||
      lower.contains('flan') ||
      lower.contains('dulce') ||
      lower.contains('chocolate')) {
    return '🍰';
  }
  if (lower.contains('helado') || lower.contains('batido') || lower.contains('smoothie')) return '🍧';
  if (lower.contains('cafe') || lower.contains('café') || _teaRegex.hasMatch(lower)) return '☕';

  // 2. Proteínas e ingredientes clave
  if (lower.contains('pescado') ||
      lower.contains('salmon') ||
      lower.contains('salmón') ||
      lower.contains('atun') ||
      lower.contains('atún') ||
      lower.contains('merluza') ||
      lower.contains('gamba') ||
      lower.contains('marisco')) {
    return '🐟';
  }
  if (lower.contains('pollo') ||
      lower.contains('carne') ||
      lower.contains('ternera') ||
      lower.contains('cerdo') ||
      lower.contains('solomillo') ||
      lower.contains('albondiga') ||
      lower.contains('costilla') ||
      lower.contains('bife') ||
      lower.contains('estofado') ||
      lower.contains('guiso')) {
    return '🥩';
  }
  if (_breadRegex.hasMatch(lower)) return '🥪';

  return '🍽️';
}

class RecipeThumbnail extends StatelessWidget {
  final String? imageUrl;
  final String? recipeTitle;
  final double width;
  final double height;
  final BorderRadius? borderRadius;
  final Color? fallbackColor;
  final double iconSize;
  final bool isBanner;
  final VoidCallback? onChangePhoto;

  const RecipeThumbnail({
    super.key,
    required this.imageUrl,
    this.recipeTitle,
    this.width = 64,
    this.height = 64,
    this.borderRadius,
    this.fallbackColor,
    this.iconSize = 28,
    this.isBanner = false,
    this.onChangePhoto,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? BorderRadius.circular(14);
    final baseColor = fallbackColor ?? Colors.deepOrange;
    final emoji = detectFoodEmoji(recipeTitle);

    Widget buildStylizedCover() {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: effectiveRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              baseColor.withValues(alpha: 0.85),
              baseColor.withValues(alpha: 0.40),
            ],
          ),
          boxShadow: isBanner
              ? [
                  BoxShadow(
                    color: baseColor.withValues(alpha: 0.20),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: Text(
                emoji,
                style: TextStyle(
                  fontSize: isBanner ? 64 : iconSize,
                ),
              ),
            ),
            if (isBanner)
              Positioned(
                bottom: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.camera_alt, color: Colors.white, size: 14),
                      SizedBox(width: 4),
                      Text(
                        'Añadir foto',
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget content;
    final pathOrUrl = imageUrl?.trim();

    if (pathOrUrl != null && pathOrUrl.isNotEmpty) {
      if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
        content = ClipRRect(
          borderRadius: effectiveRadius,
          child: Image.network(
            pathOrUrl,
            width: width,
            height: height,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => buildStylizedCover(),
          ),
        );
      } else {
        final file = File(pathOrUrl);
        if (file.existsSync()) {
          content = ClipRRect(
            borderRadius: effectiveRadius,
            child: Image.file(
              file,
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => buildStylizedCover(),
            ),
          );
        } else {
          content = buildStylizedCover();
        }
      }
    } else {
      content = buildStylizedCover();
    }

    if (onChangePhoto != null) {
      return GestureDetector(
        onTap: onChangePhoto,
        child: content,
      );
    }

    return content;
  }
}
