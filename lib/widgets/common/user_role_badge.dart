import 'package:material_ui/material_ui.dart';

import '../../core/enums/user_role.dart';

/// Role badge showing only the display title (never the code).
class UserRoleBadge extends StatelessWidget {
  final UserRole role;
  final double fontSize;
  final double paddingHorizontal;
  final double paddingVertical;

  const UserRoleBadge({
    super.key,
    required this.role,
    this.fontSize = 11,
    this.paddingHorizontal = 8,
    this.paddingVertical = 4,
  });

  @override
  Widget build(BuildContext context) {
    final color = role.color;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: paddingHorizontal,
        vertical: paddingVertical,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        role.displayTitle,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}