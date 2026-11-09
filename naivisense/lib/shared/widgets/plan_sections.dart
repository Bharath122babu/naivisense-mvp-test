import 'package:flutter/material.dart';

/// One page scroll, with shortcuts to sections and stable child state.
class PlanSections extends StatefulWidget {
  final List<String> labels;
  final List<Widget> sections;
  const PlanSections({super.key, required this.labels, required this.sections});
  @override
  State<PlanSections> createState() => _PlanSectionsState();
}

class _PlanSectionsState extends State<PlanSections> {
  final Map<String, GlobalKey> _anchors = {};
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final sections = [
      for (var i = 0; i < widget.sections.length; i++)
        Padding(
          key: _anchors.putIfAbsent(widget.labels[i], () => GlobalKey()),
          padding: const EdgeInsets.only(bottom: 16),
          child: widget.sections[i],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final label in widget.labels)
              ActionChip(
                label: Text(label),
                onPressed: () {
                  final target = _anchors[label]?.currentContext;
                  if (target != null)
                    Scrollable.ensureVisible(
                      target,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                    );
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (!wide)
          ...sections
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    for (var i = 0; i < sections.length; i += 2) sections[i],
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  children: [
                    for (var i = 1; i < sections.length; i += 2) sections[i],
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}
