/// The Fraktal logo: the six-square mark and the FRAKTAL wordmark, painted from
/// the brand's own vector artwork (the website's brand package, logo.svg) so it
/// stays sharp at every panel scale and needs neither an image asset nor an SVG
/// package.
///
/// The mark keeps the brand's lit teal on every theme. The wordmark takes the
/// ambient text colour, which is what the brand's two variants do (white on a
/// dark bar, ink on a light one), so it reads wherever a title would. Its height
/// follows the ambient font size, so it grows with the control-size presets as
/// the text title it replaces did.
library;

import 'package:flutter/material.dart';

class FraktalLogo extends StatelessWidget {
  /// Read by screen readers and found by tests in place of the drawn letters.
  final String? semanticLabel;

  const FraktalLogo({super.key, this.semanticLabel});

  /// The artwork's box, in the SVG's own units.
  static const artworkSize = Size(204, 32);

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final height = (style.fontSize ?? 22) * 1.1;
    final color = style.color ?? Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: semanticLabel,
      image: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: height * artworkSize.width / artworkSize.height,
          height: height,
          child: CustomPaint(painter: FraktalLogoPainter(wordmark: color)),
        ),
      ),
    );
  }
}

class FraktalLogoPainter extends CustomPainter {
  final Color wordmark;

  const FraktalLogoPainter({required this.wordmark});

  static const _markLight = Color(0xFF7EEBDF);
  static const _markDeep = Color(0xFF4DBDB3);

  /// The mark: a three-two-one staircase of 8-unit squares on a 12-unit pitch.
  static const _cells = [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (0, 2)];

  /// The wordmark's outline, verbatim from logo.svg.
  static const _wordmarkData =
      'M57.78 28L52 28L52 4L68.38 4L68.38 8.72L57.78 8.72L57.78 14.73L67.33 14.73L67.33 19.33L57.78 19.33L57.78 28'
      'M76.8 28L71.02 28L71.02 4L80.91 4Q83.62 4 85.58 4.97Q87.55 5.95 88.62 7.74Q89.69 9.54 89.69 11.99L89.69 11.99'
      'Q89.69 14.49 88.61 16.23L88.61 16.23Q87.52 17.95 85.52 18.87L85.52 18.87L90.51 28L84.17 28L79.78 19.79L76.8 19.79L76.8 28'
      'M76.8 8.69L76.8 15.21L79.67 15.21Q80.98 15.21 81.87 14.87Q82.76 14.53 83.22 13.82Q83.68 13.1 83.68 11.99'
      'Q83.68 10.88 83.22 10.14Q82.76 9.41 81.87 9.05Q80.98 8.69 79.66 8.69L79.66 8.69L76.8 8.69'
      'M99.35 22.96L97.78 28L91.54 28L99.66 4L107.36 4L115.46 28L109.24 28L107.67 22.96L99.35 22.96'
      'M100.74 18.54L106.28 18.54L103.61 10.04L103.41 10.04L100.74 18.54'
      'M123.56 28L117.78 28L117.78 4L123.56 4L123.56 14.15L123.89 14.15L131.81 4L138.66 4L130.15 14.73L138.8 28L131.86 28'
      'L125.9 18.58L123.56 21.49L123.56 28'
      'M147.19 8.72L139.91 8.72L139.91 4L160.17 4L160.17 8.72L152.89 8.72L152.89 28L147.19 28L147.19 8.72'
      'M169.52 22.96L167.94 28L161.7 28L169.82 4L177.52 4L185.62 28L179.41 28L177.83 22.96L169.52 22.96'
      'M170.9 18.54L176.44 18.54L173.77 10.04L173.58 10.04L170.9 18.54'
      'M203.73 28L187.94 28L187.94 4L193.72 4L193.72 23.28L203.73 23.28L203.73 28';

  static final Path wordmarkPath = parseSvgPath(_wordmarkData);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.height / FraktalLogo.artworkSize.height);
    final mark = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_markLight, _markDeep],
      ).createShader(const Rect.fromLTWH(0, 0, 32, 32));
    for (final (column, row) in _cells) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(column * 12.0, row * 12.0, 8, 8),
              const Radius.circular(1.25)),
          mark);
    }
    canvas.drawPath(wordmarkPath, Paint()..color = wordmark);
    canvas.restore();
  }

  @override
  bool shouldRepaint(FraktalLogoPainter oldDelegate) =>
      oldDelegate.wordmark != wordmark;
}

/// Absolute M, L, Q and Z: the commands the brand artwork uses. Anything else
/// fails loudly rather than drawing a silently different logo.
Path parseSvgPath(String data) {
  final path = Path();
  final tokens = RegExp(r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)')
      .allMatches(data)
      .map((match) => match.group(0)!)
      .toList();
  var index = 0;
  String? command;
  double next() => double.parse(tokens[index++]);
  while (index < tokens.length) {
    if (RegExp(r'^[A-Za-z]$').hasMatch(tokens[index])) {
      command = tokens[index++];
    }
    switch (command) {
      case 'M':
        path.moveTo(next(), next());
        command = 'L'; // further pairs after a moveto are linetos
      case 'L':
        path.lineTo(next(), next());
      case 'Q':
        path.quadraticBezierTo(next(), next(), next(), next());
      case 'Z':
        path.close();
        command = null;
      default:
        throw FormatException('Unsupported SVG path command: $command');
    }
  }
  return path;
}
