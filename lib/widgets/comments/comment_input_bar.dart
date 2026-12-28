import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';

/// Comment input bar at bottom of task/report detail screens.
class CommentInputBar extends StatefulWidget {
  final ValueChanged<String> onSubmit;

  const CommentInputBar({super.key, required this.onSubmit});

  @override
  State<CommentInputBar> createState() => _CommentInputBarState();
}

class _CommentInputBarState extends State<CommentInputBar> {
  final _controller = TextEditingController();
  bool _hasText = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppColors.divider, width: 0.5),
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.attach_file_outlined, size: 20),
              onPressed: () {},
              constraints: const BoxConstraints(),
              padding: EdgeInsets.zero,
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                decoration: const InputDecoration(
                  hintText: 'Add a comment...',
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (text) =>
                    setState(() => _hasText = text.isNotEmpty),
                maxLines: 1,
                minLines: 1,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _hasText ? () => widget.onSubmit(_controller.text) : null,
              icon: const Icon(Icons.send, size: 18),
              label: const Text('Send'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}