import 'package:flutter/material.dart';

class StringListEditor extends StatefulWidget {
  const StringListEditor({
    super.key,
    required this.title,
    required this.values,
    this.hintText = 'Enter item',
  });

  final String title;
  final List<String> values;
  final String hintText;

  @override
  State<StringListEditor> createState() => StringListEditorState();
}

class StringListEditorState extends State<StringListEditor> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _addItem() {
    final value = _controller.text.trim();

    if (value.isEmpty) {
      return;
    }

    setState(() {
      widget.values.add(value);
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w600)),

        const SizedBox(height: 8),

        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _addItem(),
              ),
            ),

            const SizedBox(width: 8),

            IconButton(
              tooltip: 'Add item',
              onPressed: _addItem,
              icon: const Icon(Icons.add),
            ),
          ],
        ),

        if (widget.values.isNotEmpty) ...[
          const SizedBox(height: 8),

          ...List.generate(
            widget.values.length,
            (index) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(widget.values[index])),

                    InkWell(
                      onTap: () {
                        setState(() {
                          widget.values.removeAt(index);
                        });
                      },
                      child: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.red,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
