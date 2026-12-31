import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/app_text_field.dart';

class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.autofocus = false,
  });

  final String hint;
  final ValueChanged<String>? onChanged;
  final TextEditingController? controller;
  final bool autofocus;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _focus = FocusNode();
  late final _own = widget.controller == null ? TextEditingController() : null;

  TextEditingController get _text => widget.controller ?? _own!;

  @override
  void dispose() {
    _focus.dispose();
    _own?.dispose();
    super.dispose();
  }

  void _clear() {
    _text.clear();
    widget.onChanged?.call('');
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      hint: widget.hint,
      controller: _text,
      focusNode: _focus,
      autofocus: widget.autofocus,
      onChanged: widget.onChanged,
      prefix: Icon(LucideIcons.search, size: 18, color: context.tokens.muted),
      suffix: ValueListenableBuilder(
        valueListenable: _text,
        builder: (context, value, child) {
          final shown = value.text.isNotEmpty;
          return IgnorePointer(
            ignoring: !shown,
            child: ExcludeSemantics(
              excluding: !shown,
              child: AnimatedOpacity(
                opacity: shown ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: AnimatedScale(
                  scale: shown ? 1 : 0.5,
                  duration: const Duration(milliseconds: 240),
                  curve: shown ? Curves.easeOutBack : Curves.easeOut,
                  child: child,
                ),
              ),
            ),
          );
        },
        child: IconButton(
          tooltip: context.l10n.clear,
          onPressed: _clear,
          icon: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.colors.onSurface.withValues(alpha: 0.12),
            ),
            child: Icon(
              LucideIcons.x,
              size: 14,
              color: context.colors.onSurface.withValues(alpha: 0.75),
            ),
          ),
        ),
      ),
    );
  }
}
