import 'package:flutter/material.dart';

/// A date picker with a stable controller and normal Form validation.
class DateFormField extends StatefulWidget {
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final InputDecoration decoration;
  final TextStyle? style;
  final DateTime firstDate;
  final DateTime lastDate;
  final DateTime initialDate;
  final String? Function(String?)? validator;

  const DateFormField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.decoration,
    required this.firstDate,
    required this.lastDate,
    required this.initialDate,
    this.style,
    this.validator,
  });

  @override
  State<DateFormField> createState() => _DateFormFieldState();
}

class _DateFormFieldState extends State<DateFormField> {
  final _controller = TextEditingController();

  void _sync() {
    final date = widget.value;
    _controller.text = date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')}/'
              '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant DateFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sync();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    FocusScope.of(context).unfocus();
    var initial = widget.value ?? widget.initialDate;
    if (initial.isBefore(widget.firstDate)) initial = widget.firstDate;
    if (initial.isAfter(widget.lastDate)) initial = widget.lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: widget.firstDate,
      lastDate: widget.lastDate,
    );
    if (!mounted || picked == null) return;
    widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    autovalidateMode: AutovalidateMode.onUserInteraction,
    controller: _controller,
    readOnly: true,
    onTap: _pick,
    style: widget.style,
    decoration: widget.decoration,
    validator: widget.validator,
  );
}
