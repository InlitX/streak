import 'package:flutter/widgets.dart';

class SliverWidthBuilder extends StatefulWidget {
  const SliverWidthBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, double width) builder;

  @override
  State<SliverWidthBuilder> createState() => _SliverWidthBuilderState();
}

class _SliverWidthBuilderState extends State<SliverWidthBuilder> {
  Widget? _built;
  double? _width;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _built = null;
  }

  @override
  void didUpdateWidget(SliverWidthBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    _built = null;
  }

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (_, box) {
          final built = _built;
          if (built != null && _width == box.crossAxisExtent) return built;
          _width = box.crossAxisExtent;
          return _built = widget.builder(context, box.crossAxisExtent);
        },
      );
}
