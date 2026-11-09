import 'package:flutter/material.dart';
import '../../data/models/child.dart';
import '../../features/parent/screens/chatbot_screen.dart';

class ChildAiPicker extends StatefulWidget {
  final List<ChildModel> children;
  final bool clinical;
  const ChildAiPicker({
    super.key,
    required this.children,
    required this.clinical,
  });
  @override
  State<ChildAiPicker> createState() => ChildAiPickerState();
}

class ChildAiPickerState extends State<ChildAiPicker> {
  ChildModel? _selected;
  @override
  Widget build(BuildContext context) {
    final valid =
        _selected != null && widget.children.any((c) => c.id == _selected!.id);
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Autocomplete<ChildModel>(
            displayStringForOption: (child) => child.name,
            optionsBuilder: (value) {
              final query = value.text.trim().toLowerCase();
              return widget.children
                  .where(
                    (child) =>
                        child.name.toLowerCase().contains(query) ||
                        (child.parentName?.toLowerCase().contains(query) ??
                            false),
                  )
                  .take(30);
            },
            onSelected: (child) => setState(() => _selected = child),
            fieldViewBuilder: (context, controller, focus, submit) =>
                TextFormField(
                  controller: controller,
                  focusNode: focus,
                  decoration: const InputDecoration(
                    labelText: 'Find a child',
                    hintText: 'Search child or parent name',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() => _selected = null),
                  onFieldSubmitted: (_) => submit(),
                ),
            optionsViewBuilder: (context, select, options) {
              final items = options.toList();
              return Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final child = items[index];
                          return ListTile(
                            selected:
                                AutocompleteHighlightedOption.of(context) ==
                                index,
                            title: Text(child.name),
                            subtitle: Text(
                              child.parentName ?? '${child.ageYears} years',
                            ),
                            onTap: () => select(child),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: valid
                ? () {
                    FocusScope.of(context).unfocus();
                    final child = widget.children.firstWhere(
                      (c) => c.id == _selected!.id,
                    );
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChatbotScreen(
                          initialChild: child,
                          clinical: widget.clinical,
                        ),
                      ),
                    );
                  }
                : null,
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Open child AI chat'),
          ),
        ],
      ),
    );
  }
}
