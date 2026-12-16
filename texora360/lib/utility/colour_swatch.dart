import 'package:flutter/painting.dart';

/// The swatch shown next to a colour name in the PO breakdown tables (order
/// details, cost sheet Order Breakdown).
///
/// Buyer PO sheets name colours freely ("LAVENDER", "Lt Pink", "NAVY BLUE",
/// "Dk. Grey Melange", "#FFC0CB"), so the name is matched in steps:
///  1. a hex code (#RGB / #RRGGBB);
///  2. the whole name against [_namedColours] (case, spaces, dashes and
///     punctuation ignored, so "Off-White" = "OFF WHITE" = "offwhite");
///  3. the longest known colour inside the name ("Navy Blue Stripe" ->
///     navy blue), then lightened/darkened for words like "Light", "Lt",
///     "Pale", "Dark", "Dk", "Deep".
/// A name with no known colour in it ("MULTI", "AOP") gets [unknownSwatch].
Color colourSwatchFor(String name) {
  final hex = _hexColour(name.trim());
  if (hex != null) return hex;

  final words = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .split(' ')
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return unknownSwatch;

  final exact = _namedColours[words.join()];
  if (exact != null) return exact;

  // Longest run of words that names a known colour, e.g. "navy blue" in
  // "lt navy blue stripe" beats "blue".
  Color? base;
  var baseLength = 0;
  for (var start = 0; start < words.length; start++) {
    for (var end = words.length; end > start; end--) {
      final length = end - start;
      if (length <= baseLength) break;
      final match = _namedColours[words.sublist(start, end).join()];
      if (match != null) {
        base = match;
        baseLength = length;
        break;
      }
    }
  }
  if (base == null) return unknownSwatch;

  if (words.any(_lightWords.contains)) return _mix(base, const Color(0xFFFFFFFF), 0.45);
  if (words.any(_darkWords.contains)) return _mix(base, const Color(0xFF000000), 0.35);
  return base;
}

/// The swatch for a colour name nothing could be matched to.
const Color unknownSwatch = Color(0xFFBDBDBD);

const _lightWords = {'light', 'lt', 'lite', 'pale', 'pastel', 'soft', 'baby'};
const _darkWords = {'dark', 'dk', 'deep', 'dp', 'dusty'};

Color? _hexColour(String value) {
  final match = RegExp(r'^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{3})$').firstMatch(value);
  // A bare 3/6-digit number ("700") is not a hex code; require '#' or a letter.
  if (match == null || (!value.startsWith('#') && !RegExp('[a-fA-F]').hasMatch(value))) {
    return null;
  }
  var hex = match.group(1)!;
  if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
  return Color(int.parse('FF$hex', radix: 16));
}

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// Common garment/apparel colour names, keyed with spaces and punctuation
/// removed (so "Off White" is "offwhite").
const Map<String, Color> _namedColours = {
  // Neutrals
  'black': Color(0xFF000000),
  'jetblack': Color(0xFF0A0A0A),
  'white': Color(0xFFFFFFFF),
  'offwhite': Color(0xFFF8F4E9),
  'optic': Color(0xFFFFFFFF),
  'opticwhite': Color(0xFFFFFFFF),
  'ivory': Color(0xFFFFFFF0),
  'cream': Color(0xFFFFFDD0),
  'ecru': Color(0xFFE8DFC8),
  'natural': Color(0xFFEDE3D0),
  'beige': Color(0xFFE8D9B5),
  'sand': Color(0xFFD8C39A),
  'stone': Color(0xFFBDB4A4),
  'taupe': Color(0xFF8B7E74),
  'khaki': Color(0xFFC3B091),
  'camel': Color(0xFFC19A6B),
  'tan': Color(0xFFD2B48C),
  'grey': Color(0xFF9E9E9E),
  'gray': Color(0xFF9E9E9E),
  'greymelange': Color(0xFFA8A8A8),
  'greymel': Color(0xFFA8A8A8),
  'melange': Color(0xFFB0B0B0),
  'heather': Color(0xFFA9A9B0),
  'heathergrey': Color(0xFFA9A9B0),
  'charcoal': Color(0xFF36454F),
  'anthracite': Color(0xFF383E42),
  'silver': Color(0xFFC0C0C0),
  'ash': Color(0xFFB2BEB5),
  'smoke': Color(0xFF848884),
  'slate': Color(0xFF708090),
  // Browns
  'brown': Color(0xFF795548),
  'chocolate': Color(0xFF5D3A1A),
  'coffee': Color(0xFF6F4E37),
  'mocha': Color(0xFF7B5B48),
  'rust': Color(0xFFB7410E),
  'copper': Color(0xFFB87333),
  'bronze': Color(0xFFCD7F32),
  'chestnut': Color(0xFF954535),
  'cognac': Color(0xFF9A463D),
  // Reds / pinks
  'red': Color(0xFFE53935),
  'scarlet': Color(0xFFFF2400),
  'crimson': Color(0xFFDC143C),
  'cherry': Color(0xFFDE3163),
  'maroon': Color(0xFF800000),
  'burgundy': Color(0xFF800020),
  'wine': Color(0xFF722F37),
  'oxblood': Color(0xFF4A0000),
  'brick': Color(0xFFB22222),
  'pink': Color(0xFFF48FB1),
  'hotpink': Color(0xFFFF69B4),
  'babypink': Color(0xFFF4C2C2),
  'blush': Color(0xFFDE5D83),
  'rose': Color(0xFFFF007F),
  'dustyrose': Color(0xFFDCAE96),
  'fuchsia': Color(0xFFFF00FF),
  'fuschia': Color(0xFFFF00FF),
  'magenta': Color(0xFFFF00FF),
  'raspberry': Color(0xFFE30B5C),
  'salmon': Color(0xFFFA8072),
  'coral': Color(0xFFFF7F50),
  'peach': Color(0xFFFFCBA4),
  'apricot': Color(0xFFFBCEB1),
  'nude': Color(0xFFE3BC9A),
  // Purples
  'purple': Color(0xFF8E24AA),
  'violet': Color(0xFF8F00FF),
  'lavender': Color(0xFFB57EDC),
  'lavendar': Color(0xFFB57EDC),
  'lilac': Color(0xFFC8A2C8),
  'mauve': Color(0xFFE0B0FF),
  'plum': Color(0xFF8E4585),
  'orchid': Color(0xFFDA70D6),
  'grape': Color(0xFF6F2DA8),
  'aubergine': Color(0xFF3D0734),
  'eggplant': Color(0xFF614051),
  'amethyst': Color(0xFF9966CC),
  'indigo': Color(0xFF3F51B5),
  // Blues
  'blue': Color(0xFF2196F3),
  'navy': Color(0xFF000080),
  'navyblue': Color(0xFF000080),
  'darknavy': Color(0xFF0B1340),
  'royal': Color(0xFF4169E1),
  'royalblue': Color(0xFF4169E1),
  'skyblue': Color(0xFF87CEEB),
  'sky': Color(0xFF87CEEB),
  'babyblue': Color(0xFF89CFF0),
  'powderblue': Color(0xFFB0E0E6),
  'cobalt': Color(0xFF0047AB),
  'denim': Color(0xFF1560BD),
  'indigoblue': Color(0xFF3F51B5),
  'midnight': Color(0xFF191970),
  'midnightblue': Color(0xFF191970),
  'steel': Color(0xFF4682B4),
  'steelblue': Color(0xFF4682B4),
  'chambray': Color(0xFF6A8EAE),
  'cornflower': Color(0xFF6495ED),
  'azure': Color(0xFF007FFF),
  'turquoise': Color(0xFF40E0D0),
  'teal': Color(0xFF008080),
  'aqua': Color(0xFF00FFFF),
  'cyan': Color(0xFF00BCD4),
  'petrol': Color(0xFF005F6A),
  'ocean': Color(0xFF006994),
  'ice': Color(0xFFD6EFFF),
  'iceblue': Color(0xFFD6EFFF),
  // Greens
  'green': Color(0xFF4CAF50),
  'olive': Color(0xFF808000),
  'army': Color(0xFF4B5320),
  'armygreen': Color(0xFF4B5320),
  'military': Color(0xFF4B5320),
  'khakigreen': Color(0xFF8A865D),
  'forest': Color(0xFF228B22),
  'forestgreen': Color(0xFF228B22),
  'bottlegreen': Color(0xFF006A4E),
  'emerald': Color(0xFF50C878),
  'mint': Color(0xFF98FF98),
  'sage': Color(0xFFB2AC88),
  'lime': Color(0xFFCDDC39),
  'neon': Color(0xFF39FF14),
  'jade': Color(0xFF00A86B),
  'pine': Color(0xFF01796F),
  'moss': Color(0xFF8A9A5B),
  'pistachio': Color(0xFF93C572),
  'seafoam': Color(0xFF93E9BE),
  'hunter': Color(0xFF355E3B),
  'huntergreen': Color(0xFF355E3B),
  // Yellows / oranges
  'yellow': Color(0xFFFFEB3B),
  'lemon': Color(0xFFFFF44F),
  'mustard': Color(0xFFE1AD01),
  'gold': Color(0xFFFFD700),
  'golden': Color(0xFFFFD700),
  'ochre': Color(0xFFCC7722),
  'amber': Color(0xFFFFBF00),
  'butter': Color(0xFFFFF1A6),
  'orange': Color(0xFFFF9800),
  'tangerine': Color(0xFFF28500),
  'rustorange': Color(0xFFB7410E),
  'terracotta': Color(0xFFE2725B),
  'pumpkin': Color(0xFFFF7518),
  'burntorange': Color(0xFFCC5500),
};
