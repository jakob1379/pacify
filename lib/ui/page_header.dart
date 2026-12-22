import 'package:flutter/material.dart';
import 'package:pacify/ui/pacify_theme.dart';

class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
          constraints: const BoxConstraints.tightFor(width: 56, height: 56),
          icon: Icon(Icons.arrow_back_rounded, size: 28, color: palette.ink),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Semantics(
            header: true,
            namesRoute: true,
            child: Text(
              title,
              style: gabarito(24, weight: 800, color: palette.ink),
            ),
          ),
        ),
      ],
    );
  }
}
