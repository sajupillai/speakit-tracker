import 'package:flutter/material.dart';

const kBrand = Color(0xFF5B2C83); // deep purple
const kBrand2 = Color(0xFFE8730C); // orange
const kDone = Color(0xFF2E7D32);
const kMissed = Color(0xFFC62828);
const kPartial = Color(0xFFEF6C00);

AppBar brandAppBar(String title, {List<Widget>? actions, PreferredSizeWidget? bottom}) => AppBar(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      foregroundColor: Colors.white,
      backgroundColor: kBrand,
      actions: actions,
      bottom: bottom,
      flexibleSpace: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [kBrand, Color(0xFF8E3FA8)])),
      ),
    );

/// Speech-bubble logo with a tick.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * 0.28),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: Stack(alignment: Alignment.center, children: [
          Icon(Icons.chat_bubble, color: kBrand, size: size * 0.66),
          Padding(
            padding: EdgeInsets.only(bottom: size * 0.08),
            child: Icon(Icons.check, color: kBrand2, size: size * 0.36),
          ),
        ]),
      );
}

/// Soft coloured header with an icon and a line of text, and optional figures.
class Banner2 extends StatelessWidget {
  final IconData icon;
  final String text;
  final List<(String, String, Color)> figures;
  const Banner2({super.key, required this.icon, required this.text, this.figures = const []});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(0, 10, 0, 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(colors: [kBrand.withValues(alpha: 0.12), kBrand2.withValues(alpha: 0.08)]),
          border: Border.all(color: kBrand.withValues(alpha: 0.2)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [kBrand, kBrand2]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
          ]),
          if (figures.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (v, l, c) in figures)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.withValues(alpha: 0.3)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(v, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c)),
                    const SizedBox(width: 6),
                    Text(l, style: const TextStyle(fontSize: 12)),
                  ]),
                ),
            ]),
          ],
        ]),
      );
}

String percentText(double p) => '${p.toStringAsFixed(0)}%';
