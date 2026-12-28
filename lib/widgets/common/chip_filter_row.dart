import 'package:material_ui/material_ui.dart';

/// Horizontal scrollable filter chips row.
class ChipFilterRow extends StatefulWidget {
  final List<String> items;
  final String selected;
  final ValueChanged<String> onSelected;

  const ChipFilterRow({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  @override
  State<ChipFilterRow> createState() => _ChipFilterRowState();
}

class _ChipFilterRowState extends State<ChipFilterRow> {
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.selected;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: widget.items.length,
        itemBuilder: (context, index) {
          final item = widget.items[index];
          final isSelected = _selected == item;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: Text(
                item,
                style: TextStyle(
                  color: isSelected ? Colors.white : null,
                  fontWeight: isSelected ? FontWeight.w600 : null,
                  fontSize: 12,
                ),
              ),
              selected: isSelected,
              onSelected: (selected) {
                setState(() => _selected = item);
                widget.onSelected(item);
              },
              checkmarkColor: Colors.white,
            ),
          );
        },
      ),
    );
  }
}